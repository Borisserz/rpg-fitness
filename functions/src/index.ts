import * as functions from "firebase-functions";
import * as admin from "firebase-admin";
import { randomUUID } from "crypto";
import { onRequest as onRequestV2, onCall as onCallV2, HttpsError as HttpsErrorV2 } from "firebase-functions/v2/https";
import { onDocumentCreated as onDocCreated } from "firebase-functions/v2/firestore";
import { defineSecret } from "firebase-functions/params";
import { getAppCheck } from "firebase-admin/app-check";
import { getAuth } from "firebase-admin/auth";
import { PVE_LOOT_POOL, SHOP_ITEM_COSTS, SHOP_ITEM_SLOTS } from "./shopCatalog";
import {
    WORLD_BOSS_ATTACK_ENERGY,
    WORLD_BOSS_ATTACKS_PER_HOUR,
    WORLD_BOSS_MAX_DAMAGE_PER_CALL,
    ACTIVITY_REWARDS_PER_HOUR,
    PVE_BATTLE_ENERGY,
    allocateStatPointUpdate,
    applyPassiveEnergyRegen,
    applyXpToProgression,
    canResolvePvEWithCooldown,
    capTopAttackersMap,
    clampInt,
    computeClanBuffActivation,
    computeClanBuffMultipliers,
    computeClanTreasuryDeposit,
    computeDailyQuestClaim,
    computeEffectiveCombatPower,
    computePassiveRegen,
    computeTrainEnergyGrant,
    computeWorkoutStreakUpdate,
    consumeEnergyChargeForRefund,
    consumeOrDeductMatchEnergy,
    isInvalidFcmTokenError,
    isItemAllowedForClass,
    isItemCompatibleWithSlot,
    pvpOutcomeForPlayer,
    registerEnergySpend,
    rewardsForPvpOutcome,
    statFieldKeyForClass,
    TRAIN_ENERGY_PER_SESSION,
    utcDayKey,
    validatePvESessionForResolve,
} from "./economyHelpers";
import {
    canReuseMatchmakingBattle,
    canSettlePvPBattle,
    CLAN_WAR_BATTLE_TYPE,
    computeDuplicateLootBonusGold,
    computeServerBotHealth,
    derivePvpWinnerId,
    effectiveClassTrophies,
    isAllowedActivityReason,
    isBattleParticipant,
    isClanWarBattleType,
    isEarlyWinTradeSurrender,
    isValidDocId,
    mergeLeaderboardPlayers,
    normalizePvpBattleType,
    participantUidsFromTeams,
    pickUnownedLootDrop,
    resolveActiveClassLevel,
    resolveBotFallbackBattleTarget,
    resolveLockedPvpWinnerId,
    sanitizeBattlePlayerFromUser,
    sortClassLeaderboard,
    sortGlobalLeaderboard,
    sortPvpLeaderboard,
    stripUserForPublic,
    teamPlayerIds,
} from "./battleHelpers";
import {
    appendCombatLog,
    botTickDamage,
    simulateMissedBotTicks,
} from "./battleStrike";
import {
    computeConstellationBonuses,
    validateConstellationUnlock,
} from "./constellationCatalog";
import {
    canMatchTickets,
    hasOverlappingTeamMembers,
    isMatchmakingPushAllowed,
    mergeTeamGuests,
    requireMyTicketId,
    sanitizeMatchmakingTeamEntries,
} from "./matchmakingHelpers";
import { isFitRPGClass, validateHeroName, validateClanName, validateClanDescription } from "./ugcText";
import {
    anonymizeBattleForDeletedUser,
    buildModerationAlertPayload,
    canAddFriend,
    canDeclineFriendDuelBattle,
    fitrpgCleanupFieldNames,
    hasFitRPGHeroData,
    isFitRpgPlayerReport,
    isSearchableFitRPGPlayer,
    shouldDeleteAuthOnServer,
} from "./accountSafety";
import { removeClanMember } from "./clanGuards";
import {
    handleAddClanReps,
    handleCreateClan,
    handleCreateFitRPGHero,
    handleDisbandClan,
    handleFitRpgReport,
    handleJoinClan,
    handleKickClanMember,
    handleLeaveClan,
    handleLeaveTeamMatchmaking,
    handleRecordBattleRep,
    handleSetClanRole,
    handleSubmitFitRPGReport,
    handleSwitchFitRPGClass,
    handleTickBotCombat,
    handleUpdateClanDescription,
    handleUpdateFitRPGUsername,
    readAuthDeleteSafe,
} from "./p0Handlers";
import {
    activityRewardFromFacts,
    canClaimWorldBossGraceAttack,
    checkAndIncrementDailyClanWarAttacks,
    claimClanBossChest,
    computeWorldBossMaxHP,
    hasDailyClanWarAttacksRemaining,
    isWithinWorldBossGraceWindow,
    nextWorldBossTemplateId,
    pveBossReward,
    readClanBossClaimedCycles,
    readRewardBudget,
    resolveActivityTargetClass,
    WORLD_BOSS_GRACE_WINDOW_MS,
    worldBossDamageFromReps,
} from "./rewardFacts";
import {
    CLAN_WAR_BOT_CLAN_ID,
    buildActiveWarVsBot,
    buildActiveWarVsOpponent,
    buildSearchingWar,
    canReuseActiveClanWarBattle,
    canUpdateOpponentClanWarScore,
    clampClanTrophiesAfterWar,
    clanWarToFirestoreFields,
    computeBotWarScoreIncrement,
    isBotClanId,
    shouldAssignBotAfterSearch,
    shouldSkipBotScoreUpdate,
} from "./clanWarHelpers";

admin.initializeApp();
const db = admin.firestore();

/** FitRPG callables — App Check required. Shared Food/Workout endpoints stay separate (v2/onRequest). */
const fitRpgOnCall = (handler: (data: any, context: functions.https.CallableContext) => any | Promise<any>) =>
    functions.runWith({ enforceAppCheck: true }).https.onCall(handler);

function timestampFromSeconds(seconds: number): admin.firestore.Timestamp {
    return new admin.firestore.Timestamp(seconds, 0);
}

function firestoreWarFromState(war: ReturnType<typeof buildSearchingWar>) {
    return clanWarToFirestoreFields(war, timestampFromSeconds);
}

function resetMembersWarCounters(members: any[] = []) {
    return members.map((m: any) => ({
        ...m,
        warAttacksUsed: 0,
        warScoreContributed: 0
    }));
}

function assertValidDocId(raw: unknown, label: string): string {
    if (!isValidDocId(raw)) {
        throw new functions.https.HttpsError("invalid-argument", `Invalid ${label}.`);
    }
    return raw;
}

function streakFieldsForUser(userData: Record<string, any>, nowMs: number): Record<string, any> {
    const rawLast = userData.lastWorkoutDate;
    const lastMs = rawLast?.toMillis
        ? rawLast.toMillis()
        : (typeof rawLast === "number" ? rawLast : undefined);
    const next = computeWorkoutStreakUpdate(
        {
            currentStreak: userData.currentStreak,
            bestStreak: userData.bestStreak,
            lastWorkoutDateMs: lastMs,
        },
        nowMs
    );
    return {
        currentStreak: next.currentStreak,
        bestStreak: next.bestStreak,
        lastWorkoutDate: admin.firestore.Timestamp.fromMillis(next.lastWorkoutDateMs),
    };
}

async function sanitizeTeamInTransaction(
    transaction: admin.firestore.Transaction,
    team: any[] = [],
    ownerUid?: string,
    teamType?: unknown,
    outUserDocs?: Map<string, Record<string, any>>
): Promise<any[]> {
    const boundedTeam = ownerUid
        ? sanitizeMatchmakingTeamEntries(team, ownerUid, teamType)
        : (Array.isArray(team) ? team.slice(0, 3) : []);
    const out: any[] = [];
    const humanLevels: number[] = [];
    const humanPowers: number[] = [];
    const pendingBots: any[] = [];

    for (const member of boundedTeam) {
        if (!member || typeof member.id !== "string" || member.id.length === 0) continue;
        if (member.id.startsWith("bot_")) {
            pendingBots.push(member);
            continue;
        }
        if (member.id.startsWith("friend_") || !isValidDocId(member.id)) continue;
        const userSnap = await transaction.get(db.collection("users").doc(member.id));
        const userData = userSnap.exists ? (userSnap.data() || null) : null;
        if (userData && outUserDocs) {
            outUserDocs.set(member.id, userData);
        }
        const activeLv = resolveActiveClassLevel(userData);
        humanLevels.push(activeLv);
        humanPowers.push(computeEffectiveCombatPower(userData));
        out.push(sanitizeBattlePlayerFromUser(member.id, userData, member));
    }

    const hostLevel = humanLevels.length > 0 ? Math.max(...humanLevels) : 1;
    const hostPower = humanPowers.length > 0 ? Math.max(...humanPowers) : undefined;
    const serverBotHp = computeServerBotHealth(hostLevel, hostPower);
    for (const bot of pendingBots) {
        const rawClass = String(bot.characterClass || "Swordsman");
        const safeClass = isFitRPGClass(rawClass) ? rawClass : "Swordsman";
        out.push({
            id: String(bot.id).slice(0, 64),
            name: String(bot.name || "Sentinel").trim().slice(0, 32) || "Sentinel",
            characterClass: safeClass,
            avatarName: String(bot.avatarName || "avatar_knight").slice(0, 64),
            health: serverBotHp,
            maxHealth: serverBotHp,
            reps: 0,
            isBot: true,
        });
    }
    return out;
}

// -------------------------------------------------------------------
// Helper: Write Server-Authoritative In-App Notification
// -------------------------------------------------------------------
async function writeInAppNotification(
    targetUid: string,
    payload: {
        title: string;
        message: string;
        type: "DUEL" | "CLAN" | "SYSTEM" | "REWARD";
        actionData?: Record<string, string>;
    }
) {
    if (!isValidDocId(targetUid)) return;
    try {
        const doc: Record<string, any> = {
            userId: targetUid,
            title: payload.title,
            message: payload.message,
            type: payload.type,
            isRead: false,
            createdAt: admin.firestore.FieldValue.serverTimestamp(),
        };
        if (payload.actionData) {
            doc.actionData = payload.actionData;
        }
        await db.collection("users").doc(targetUid).collection("notifications").add(doc);
    } catch (err) {
        console.warn(`Failed to write in-app notification to ${targetUid}:`, err);
    }
}

// -------------------------------------------------------------------
// Helper: Send Push Notification
// -------------------------------------------------------------------
async function sendPushNotification(
    uid: string,
    title: string,
    body: string,
    data?: Record<string, string>
) {
    try {
        const userRef = db.collection("users").doc(uid);
        const userDoc = await userRef.get();
        const userData = userDoc.data();
        if (userData && typeof userData.fcmToken === "string" && userData.fcmToken.length > 0) {
            const stringData: Record<string, string> = {};
            if (data) {
                for (const [k, v] of Object.entries(data)) {
                    if (v != null) stringData[k] = String(v);
                }
            }
            await admin.messaging().send({
                token: userData.fcmToken,
                notification: { title, body },
                apns: {
                    payload: {
                        aps: {
                            sound: "default",
                        },
                    },
                },
                data: stringData,
            });
            console.log(`Push sent to ${uid}: ${title}`);
        }
    } catch (e) {
        if (isInvalidFcmTokenError(e)) {
            try {
                await db.collection("users").doc(uid).update({
                    fcmToken: admin.firestore.FieldValue.delete(),
                });
                console.log(`Cleared stale fcmToken for ${uid}`);
            } catch (cleanupErr) {
                console.warn(`Failed to clear stale fcmToken for ${uid}`, cleanupErr);
            }
        } else {
            console.error(`Failed to send push to ${uid}`, e);
        }
    }
}

async function sendPushBatch(
    items: Array<{ uid: string; title: string; body: string; data?: Record<string, string> }>,
    chunkSize = 20
) {
    for (let i = 0; i < items.length; i += chunkSize) {
        const slice = items.slice(i, i + chunkSize);
        await Promise.allSettled(
            slice.map((item) => sendPushNotification(item.uid, item.title, item.body, item.data))
        );
    }
}

// -------------------------------------------------------------------
// 1. HTTP Callable: Matchmake Clan War
// -------------------------------------------------------------------
export const matchmakeClanWar = fitRpgOnCall(async (data, context) => {
    if (!context.auth) {
        throw new functions.https.HttpsError("unauthenticated", "User must be logged in.");
    }

    const uid = context.auth.uid;
    const acceptBot = data?.acceptBot === true;
    const preferImmediateBot = data?.immediateBot === true;

    const userDoc = await db.collection("users").doc(uid).get();
    const userData = userDoc.data();
    if (!userData || !userData.clanId) {
        throw new functions.https.HttpsError("failed-precondition", "User is not in a clan.");
    }

    const clanId = userData.clanId;
    const clanRef = db.collection("clans").doc(clanId);

    return await db.runTransaction(async (transaction) => {
        const myClanDoc = await transaction.get(clanRef);
        if (!myClanDoc.exists) {
            throw new functions.https.HttpsError("not-found", "Clan not found.");
        }

        const myClanData = myClanDoc.data()!;
        if (myClanData.leaderId !== uid) {
            throw new functions.https.HttpsError("permission-denied", "Only the clan leader can start a war.");
        }

        const now = admin.firestore.Timestamp.now();
        const existingWar = myClanData.activeWar;
        const existingPhase = existingWar?.phase;

        // Claim bot after search timeout (client or cron), or force immediate bot for solo play.
        if (existingPhase === "searching") {
            const endsAt = existingWar?.phaseEndsAt;
            const endsMs = endsAt && typeof endsAt.toMillis === "function" ? endsAt.toMillis() : null;
            const timedOut = shouldAssignBotAfterSearch(
                { phase: "searching", phaseEndsAtMs: endsMs },
                now.toMillis()
            );
            if (!acceptBot && !timedOut && !preferImmediateBot) {
                throw new functions.https.HttpsError("already-exists", "Clan is already searching for a war.");
            }
            const botWar = firestoreWarFromState(buildActiveWarVsBot(now.seconds));
            transaction.update(clanRef, {
                activeWar: botWar,
                members: resetMembersWarCounters(myClanData.members || []),
            });
            return {
                success: true,
                opponentName: botWar.opponentClanName,
                isBot: true,
                searching: false,
                phase: "active",
            };
        }

        if (existingPhase === "preparation" || existingPhase === "active") {
            // Allow leader to force-activate a stuck preparation war without asymmetric desync:
            // bot wars or expired prep transition safely; human wars atomically activate BOTH clans.
            if (existingPhase === "preparation" && (acceptBot || data?.forceActive === true)) {
                const war = existingWar || {};
                const oppId = war.opponentClanId || CLAN_WAR_BOT_CLAN_ID;
                const oppName = war.opponentClanName || "Rival Clan";
                const endsMs = war.phaseEndsAt && typeof war.phaseEndsAt.toMillis === "function"
                    ? war.phaseEndsAt.toMillis()
                    : Number.POSITIVE_INFINITY;
                const prepExpired = endsMs <= now.toMillis();

                if (isBotClanId(oppId)) {
                    const activeWar = firestoreWarFromState(buildActiveWarVsBot(now.seconds));
                    (activeWar as any).myClanScore = war.myClanScore || 0;
                    (activeWar as any).opponentClanScore = war.opponentClanScore || 0;
                    transaction.update(clanRef, { activeWar });
                    return {
                        success: true,
                        opponentName: oppName,
                        isBot: true,
                        searching: false,
                        phase: "active",
                    };
                }

                const oppRef = isValidDocId(oppId) ? db.collection("clans").doc(oppId) : null;
                const oppSnap = oppRef ? await transaction.get(oppRef) : null;
                const oppData = oppSnap?.exists ? (oppSnap.data() || {}) : null;
                const oppWarExisting = oppData?.activeWar;
                const oppMatchesPrep = Boolean(
                    oppRef
                    && oppSnap?.exists
                    && oppWarExisting?.phase === "preparation"
                    && oppWarExisting?.opponentClanId === clanId
                );

                if (!prepExpired && !oppMatchesPrep) {
                    throw new functions.https.HttpsError(
                        "failed-precondition",
                        "Cannot force-activate preparation war while opponent clan is not synchronized."
                    );
                }

                const myActiveWar = firestoreWarFromState(buildActiveWarVsOpponent(now.seconds, oppId, oppName));
                (myActiveWar as any).myClanScore = war.myClanScore || 0;
                (myActiveWar as any).opponentClanScore = war.opponentClanScore || 0;
                transaction.update(clanRef, { activeWar: myActiveWar });

                if (oppRef && oppMatchesPrep) {
                    const oppActiveWar = firestoreWarFromState(
                        buildActiveWarVsOpponent(now.seconds, clanId, myClanData.name || "Clan")
                    );
                    (oppActiveWar as any).myClanScore = oppWarExisting.myClanScore || 0;
                    (oppActiveWar as any).opponentClanScore = oppWarExisting.opponentClanScore || 0;
                    transaction.update(oppRef, { activeWar: oppActiveWar });
                }

                return {
                    success: true,
                    opponentName: oppName,
                    isBot: false,
                    searching: false,
                    phase: "active",
                };
            }
            throw new functions.https.HttpsError("already-exists", "Clan is already in a war.");
        }

        // Immediate bot path (screenshots / solo): skip queue entirely.
        if (preferImmediateBot) {
            const botWar = firestoreWarFromState(buildActiveWarVsBot(now.seconds));
            transaction.update(clanRef, {
                activeWar: botWar,
                members: resetMembersWarCounters(myClanData.members || []),
            });
            return {
                success: true,
                opponentName: botWar.opponentClanName,
                isBot: true,
                searching: false,
                phase: "active",
            };
        }

        // Try to find another clan currently searching.
        const searchingClansSnapshot = await transaction.get(
            db.collection("clans")
                .where("activeWar.phase", "==", "searching")
                .limit(5)
        );

        let opponentId: string | null = null;
        let opponentName: string | null = null;
        let opponentMembers: any[] = [];

        for (const oppDoc of searchingClansSnapshot.docs) {
            if (oppDoc.id !== clanId) {
                opponentId = oppDoc.id;
                opponentName = oppDoc.data().name || "Rival Clan";
                opponentMembers = oppDoc.data().members || [];
                break;
            }
        }

        if (opponentId && opponentName) {
            const oppRef = db.collection("clans").doc(opponentId);
            const myWar = firestoreWarFromState(
                buildActiveWarVsOpponent(now.seconds, opponentId, opponentName)
            );
            const oppWar = firestoreWarFromState(
                buildActiveWarVsOpponent(now.seconds, clanId, myClanData.name || "Clan")
            );

            transaction.update(clanRef, {
                activeWar: myWar,
                members: resetMembersWarCounters(myClanData.members || []),
            });
            transaction.update(oppRef, {
                activeWar: oppWar,
                members: resetMembersWarCounters(opponentMembers),
            });

            return {
                success: true,
                opponentName,
                isBot: false,
                searching: false,
                phase: "active",
            };
        }

        // No human opponent: enter short search queue (bot claim after timeout).
        const searching = buildSearchingWar(now.seconds);
        const myWar = firestoreWarFromState(searching);
        transaction.update(clanRef, { activeWar: myWar });

        return {
            success: true,
            opponentName: null,
            isBot: false,
            searching: true,
            phase: "searching",
            searchSeconds: searching.phaseEndsAtSeconds - now.seconds,
        };
    });
});

// -------------------------------------------------------------------
// 1b. HTTP Callable: Cancel Clan War Search
// -------------------------------------------------------------------
export const cancelClanWarSearch = fitRpgOnCall(async (data, context) => {
    if (!context.auth) {
        throw new functions.https.HttpsError("unauthenticated", "User must be logged in.");
    }

    const uid = context.auth.uid;
    const userDoc = await db.collection("users").doc(uid).get();
    const userData = userDoc.data();
    if (!userData || !userData.clanId) {
        throw new functions.https.HttpsError("failed-precondition", "User is not in a clan.");
    }

    const clanRef = db.collection("clans").doc(userData.clanId);

    await db.runTransaction(async (transaction) => {
        const clanDoc = await transaction.get(clanRef);
        if (!clanDoc.exists) {
            throw new functions.https.HttpsError("not-found", "Clan not found.");
        }
        const clan = clanDoc.data()!;
        if (clan.leaderId !== uid) {
            throw new functions.https.HttpsError("permission-denied", "Only the clan leader can cancel search.");
        }
        if (!clan.activeWar || clan.activeWar.phase !== "searching") {
            throw new functions.https.HttpsError("failed-precondition", "Clan is not searching for a war.");
        }
        transaction.update(clanRef, {
            activeWar: admin.firestore.FieldValue.delete()
        });
    });

    return { success: true };
});



// -------------------------------------------------------------------
// 2. PubSub Cron: Process Clan War Phases
// -------------------------------------------------------------------
// Runs every 5 minutes
export const processClanWarPhases = functions.runWith({ timeoutSeconds: 300, memory: "512MB" }).pubsub.schedule("*/5 * * * *").onRun(async () => {
    const now = admin.firestore.Timestamp.now();
    const clansToNotify: Array<{ members?: any[]; opponentName: string }> = [];

    // 0a. Pair searching clans with each other → active immediately (per-pair transaction prevents overwriting cancellations)
    const allSearching = await db.collection("clans")
        .where("activeWar.phase", "==", "searching")
        .limit(200)
        .get();

    const searchingDocs = allSearching.docs.slice();
    const unpaired: typeof searchingDocs = [];
    let pairedCount = 0;
    while (searchingDocs.length >= 2) {
        const a = searchingDocs.shift()!;
        const b = searchingDocs.shift()!;
        try {
            const pairOutcome = await db.runTransaction(async (tx) => {
                const [aSnap, bSnap] = await Promise.all([tx.get(a.ref), tx.get(b.ref)]);
                const aSearching = aSnap.exists && aSnap.data()?.activeWar?.phase === "searching";
                const bSearching = bSnap.exists && bSnap.data()?.activeWar?.phase === "searching";
                if (!aSearching || !bSearching) {
                    return { paired: false as const, aSearching, bSearching };
                }
                const aData = aSnap.data()!;
                const bData = bSnap.data()!;
                const aName = aData.name || "Clan";
                const bName = bData.name || "Clan";
                tx.update(a.ref, {
                    activeWar: firestoreWarFromState(
                        buildActiveWarVsOpponent(now.seconds, b.id, bName)
                    ),
                    members: resetMembersWarCounters(aData.members || []),
                });
                tx.update(b.ref, {
                    activeWar: firestoreWarFromState(
                        buildActiveWarVsOpponent(now.seconds, a.id, aName)
                    ),
                    members: resetMembersWarCounters(bData.members || []),
                });
                return {
                    paired: true as const,
                    aSearching: false,
                    bSearching: false,
                    aMembers: aData.members || [],
                    bMembers: bData.members || [],
                    aName,
                    bName,
                };
            });
            if (pairOutcome.paired) {
                pairedCount += 2;
                clansToNotify.push({ members: pairOutcome.aMembers, opponentName: pairOutcome.bName });
                clansToNotify.push({ members: pairOutcome.bMembers, opponentName: pairOutcome.aName });
            } else {
                if (pairOutcome.aSearching) unpaired.push(a);
                if (pairOutcome.bSearching) unpaired.push(b);
            }
        } catch (err) {
            console.warn(`Clan war pair transaction failed for ${a.id}/${b.id}:`, err);
        }
    }
    unpaired.push(...searchingDocs);
    if (pairedCount > 0) {
        console.log(`Paired ${pairedCount} clans into active clan wars.`);
    }

    // 0b. Searching timeout → bot opponent, start active (per-clan transaction re-checks phase)
    let botAssignedCount = 0;
    for (const doc of unpaired) {
        try {
            const assigned = await db.runTransaction(async (tx) => {
                const fresh = await tx.get(doc.ref);
                if (!fresh.exists) return null;
                const data = fresh.data()!;
                const war = data.activeWar;
                const endsAt = war?.phaseEndsAt;
                const endsMs = endsAt && typeof endsAt.toMillis === "function" ? endsAt.toMillis() : null;
                if (!shouldAssignBotAfterSearch({ phase: war?.phase, phaseEndsAtMs: endsMs }, now.toMillis())) {
                    return null;
                }
                const botWar = buildActiveWarVsBot(now.seconds);
                tx.update(doc.ref, {
                    activeWar: firestoreWarFromState(botWar),
                    members: resetMembersWarCounters(data.members || []),
                });
                return { members: data.members || [], opponentName: botWar.opponentClanName || "Rival Clan" };
            });
            if (assigned) {
                botAssignedCount += 1;
                clansToNotify.push(assigned);
            }
        } catch (err) {
            console.warn(`Clan war bot assignment failed for ${doc.id}:`, err);
        }
    }
    if (botAssignedCount > 0) {
        console.log(`Assigned bot opponents to ${botAssignedCount} clans after search timeout.`);
    }

    // 1. Legacy preparation → active (per-clan transaction re-checks phase and phaseEndsAt)
    const prepSnapshot = await db.collection("clans")
        .where("activeWar.phase", "==", "preparation")
        .where("activeWar.phaseEndsAt", "<=", now)
        .limit(200)
        .get();

    let prepTransitionedCount = 0;
    for (const doc of prepSnapshot.docs) {
        try {
            const notifiedClan = await db.runTransaction(async (tx) => {
                const fresh = await tx.get(doc.ref);
                if (!fresh.exists) return null;
                const data = fresh.data()!;
                const war = data.activeWar || {};
                const endsMs = war.phaseEndsAt && typeof war.phaseEndsAt.toMillis === "function"
                    ? war.phaseEndsAt.toMillis()
                    : Number.POSITIVE_INFINITY;
                if (war.phase !== "preparation" || endsMs > now.toMillis()) {
                    return null;
                }
                const oppId = war.opponentClanId || CLAN_WAR_BOT_CLAN_ID;
                const oppName = war.opponentClanName || "Rival Clan";
                const activeWar = isBotClanId(oppId)
                    ? firestoreWarFromState(buildActiveWarVsBot(now.seconds))
                    : firestoreWarFromState(buildActiveWarVsOpponent(now.seconds, oppId, oppName));
                // Preserve scores if any
                (activeWar as any).myClanScore = war.myClanScore || 0;
                (activeWar as any).opponentClanScore = war.opponentClanScore || 0;
                tx.update(doc.ref, { activeWar });
                return { members: data.members || [], opponentName: oppName };
            });
            if (notifiedClan) {
                prepTransitionedCount += 1;
                clansToNotify.push(notifiedClan);
            }
        } catch (err) {
            console.warn(`Clan war prep transition failed for ${doc.id}:`, err);
        }
    }
    if (prepTransitionedCount > 0) {
        console.log(`Transitioned ${prepTransitionedCount} clans from preparation to active.`);
    }

    // 2. End active wars past phaseEndsAt (per-clan transaction reads fresh war scores)
    const activeEndingSnapshot = await db.collection("clans")
        .where("activeWar.phase", "==", "active")
        .where("activeWar.phaseEndsAt", "<=", now)
        .limit(200)
        .get();

    const endingIds = new Set(activeEndingSnapshot.docs.map((d) => d.id));
    let completedWarsCount = 0;
    for (const doc of activeEndingSnapshot.docs) {
        try {
            const ended = await db.runTransaction(async (tx) => {
                const fresh = await tx.get(doc.ref);
                if (!fresh.exists) return false;
                const clanData = fresh.data()!;
                const war = clanData.activeWar;
                const endsMs = war?.phaseEndsAt && typeof war.phaseEndsAt.toMillis === "function"
                    ? war.phaseEndsAt.toMillis()
                    : Number.POSITIVE_INFINITY;
                if (!war || war.phase !== "active" || endsMs > now.toMillis()) {
                    return false;
                }
                const myScore = war.myClanScore || 0;
                const oppScore = war.opponentClanScore || 0;
                const won = myScore > oppScore;
                const tied = myScore === oppScore;
                const nextTrophies = clampClanTrophiesAfterWar(Number(clanData.trophies ?? 1000), won, tied);
                tx.update(doc.ref, {
                    trophies: nextTrophies,
                    activeWar: admin.firestore.FieldValue.delete(),
                });
                return true;
            });
            if (ended) completedWarsCount += 1;
        } catch (err) {
            console.warn(`Clan war completion failed for ${doc.id}:`, err);
        }
    }
    if (completedWarsCount > 0) {
        console.log(`Completed ${completedWarsCount} clan wars.`);
    }

    // 3. Bot score simulation — per-clan transaction verifies activeWar.phase === "active" && phaseEndsAt > now
    const activeOngoingSnapshot = await db.collection("clans")
        .where("activeWar.phase", "==", "active")
        .limit(200)
        .get();

    let botUpdatedCount = 0;
    for (const doc of activeOngoingSnapshot.docs) {
        if (shouldSkipBotScoreUpdate(doc.id, endingIds)) continue;
        const snapshotWar = doc.data().activeWar;
        if (!snapshotWar || !isBotClanId(snapshotWar.opponentClanId)) continue;
        try {
            const updated = await db.runTransaction(async (tx) => {
                const fresh = await tx.get(doc.ref);
                if (!fresh.exists) return false;
                const clanData = fresh.data() || {};
                const war = clanData.activeWar;
                if (!war || war.phase !== "active" || !isBotClanId(war.opponentClanId)) {
                    return false;
                }
                const endsMs = war.phaseEndsAt && typeof war.phaseEndsAt.toMillis === "function"
                    ? war.phaseEndsAt.toMillis()
                    : Number.POSITIVE_INFINITY;
                if (endsMs <= now.toMillis()) {
                    return false;
                }
                const memberCount = Array.isArray(clanData.members) ? clanData.members.length : 1;
                const currentBotScore = Number(war.opponentClanScore || 0);
                const delta = computeBotWarScoreIncrement(memberCount, currentBotScore);
                if (delta <= 0) return false;
                tx.update(doc.ref, {
                    "activeWar.opponentClanScore": admin.firestore.FieldValue.increment(delta),
                });
                return true;
            });
            if (updated) botUpdatedCount += 1;
        } catch (err) {
            console.warn(`Clan war bot score transaction failed for ${doc.id}:`, err);
        }
    }
    if (botUpdatedCount > 0) {
        console.log(`Updated bot scores in ${botUpdatedCount} active wars.`);
    }

    if (clansToNotify.length > 0) {
        const pushItems: Array<{ uid: string; title: string; body: string; data: Record<string, string> }> = [];
        for (const clan of clansToNotify) {
            const members = clan.members || [];
            const opponentName = clan.opponentName || "an enemy";
            for (const member of members) {
                if (member?.id) {
                    pushItems.push({
                        uid: String(member.id),
                        title: "Clan War Started!",
                        body: `Your clan is now at war with ${opponentName}! Attack now!`,
                        data: { type: "clanWar" },
                    });
                }
            }
        }
        await sendPushBatch(pushItems);
    }

    if (
        pairedCount === 0 &&
        botAssignedCount === 0 &&
        clansToNotify.length === 0 &&
        completedWarsCount === 0 &&
        botUpdatedCount === 0
    ) {
        console.log("No clan wars to transition.");
    }

    return null;
});

// -------------------------------------------------------------------
// 2b. HTTP Callable: Start Clan War Battle (0 Arena energy, server-stamped)
// -------------------------------------------------------------------
export const startClanWarBattle = fitRpgOnCall(async (_data, context) => {
    if (!context.auth) {
        throw new functions.https.HttpsError("unauthenticated", "User must be logged in.");
    }

    const uid = context.auth.uid;
    const userRef = db.collection("users").doc(uid);

    const battleData = await db.runTransaction(async (transaction) => {
        const userDoc = await transaction.get(userRef);
        const userData = userDoc.data();
        if (!userDoc.exists || !userData || !isValidDocId(userData.clanId)) {
            throw new functions.https.HttpsError("failed-precondition", "User is not in a clan.");
        }
        if (!isFitRPGClass(userData.selectedClass)) {
            throw new functions.https.HttpsError("failed-precondition", "Create a hero first.");
        }

        const clanId = userData.clanId;
        const clanRef = db.collection("clans").doc(clanId);
        const clanDoc = await transaction.get(clanRef);
        if (!clanDoc.exists) {
            throw new functions.https.HttpsError("not-found", "Clan not found.");
        }

        const clanData = clanDoc.data()!;
        const activeWar = clanData.activeWar;
        if (!activeWar || activeWar.phase !== "active") {
            throw new functions.https.HttpsError("failed-precondition", "Clan is not currently in an active war.");
        }
        const nowMs = Date.now();
        const phaseEndsMs = activeWar.phaseEndsAt?.toMillis ? activeWar.phaseEndsAt.toMillis() : null;
        if (phaseEndsMs !== null && nowMs >= phaseEndsMs) {
            throw new functions.https.HttpsError("failed-precondition", "Clan war battle phase has ended.");
        }

        const members = Array.isArray(clanData.members) ? clanData.members : [];
        const me = members.find((m: any) => m?.id === uid);
        if (!me) {
            throw new functions.https.HttpsError("permission-denied", "Not a clan member.");
        }
        const attacksByUid = (activeWar.attacksByUid && typeof activeWar.attacksByUid === "object")
            ? activeWar.attacksByUid as Record<string, number>
            : {};
        const usedInWar = Math.max(Number(me.warAttacksUsed) || 0, Number(attacksByUid[uid]) || 0);
        if (usedInWar >= 3) {
            throw new functions.https.HttpsError("resource-exhausted", "Attack limit reached for this war.");
        }
        if (!hasDailyClanWarAttacksRemaining(userData.fitrpgRewardBudget, utcDayKey(nowMs))) {
            throw new functions.https.HttpsError(
                "failed-precondition",
                "Daily clan war attack limit reached (3/day across all clans)."
            );
        }

        const activeBattleByUid = (activeWar.activeBattleByUid && typeof activeWar.activeBattleByUid === "object")
            ? { ...(activeWar.activeBattleByUid as Record<string, string>) }
            : {};
        const existingBattleId = typeof activeBattleByUid[uid] === "string" ? activeBattleByUid[uid] : "";
        if (isValidDocId(existingBattleId)) {
            const existingSnap = await transaction.get(db.collection("battles").doc(existingBattleId));
            if (existingSnap.exists) {
                const existingData = existingSnap.data() || {};
                const createdMs = existingData.createdAt?.toMillis ? existingData.createdAt.toMillis() : null;
                if (canReuseActiveClanWarBattle(existingData, uid, clanId, createdMs, nowMs)) {
                    return {
                        battleId: existingBattleId,
                        ...existingData,
                        createdAt: createdMs ? new Date(createdMs).toISOString() : new Date(nowMs).toISOString(),
                    };
                }
            }
        }

        const localPlayer = sanitizeBattlePlayerFromUser(uid, userData);
        const activeClassLevel = resolveActiveClassLevel(userData);
        const opponentHp = computeServerBotHealth(activeClassLevel, computeEffectiveCombatPower(userData));
        const oppClanName = String(activeWar.opponentClanName || "Rival Clan").trim().slice(0, 22);
        const oppBot = {
            id: `bot_cwar_${nowMs}`,
            name: `${oppClanName} Guard`,
            characterClass: "Swordsman",
            health: opponentHp,
            maxHealth: opponentHp,
            avatarName: "avatar_knight",
            reps: 0,
            isBot: true,
        };

        const battleId = `cwar_${randomUUID().replace(/-/g, "").slice(0, 20)}`;
        const battleRef = db.collection("battles").doc(battleId);
        const localTeam = [localPlayer];
        const opponentTeam = [oppBot];
        const battleDoc = {
            id: battleId,
            type: CLAN_WAR_BATTLE_TYPE,
            status: "Active Combat",
            localTeam,
            opponentTeam,
            participantUids: participantUidsFromTeams(localTeam, opponentTeam),
            secondsRemaining: 60,
            combatLog: [],
            strikeCounts: {},
            lastStrikeAt: {},
            lastBotTickAt: null,
            createdByServer: true,
            clanId,
            createdAt: admin.firestore.FieldValue.serverTimestamp(),
        };
        activeBattleByUid[uid] = battleId;
        transaction.set(battleRef, battleDoc);
        transaction.update(clanRef, { "activeWar.activeBattleByUid": activeBattleByUid });
        return { battleId, ...battleDoc, createdAt: new Date(nowMs).toISOString() };
    });

    return { success: true, battleId: battleData.battleId, battleData };
});

// -------------------------------------------------------------------
// 3. HTTP Callable: Record Clan War Attack
// -------------------------------------------------------------------
export const recordClanWarAttack = fitRpgOnCall(async (data, context) => {
    if (!context.auth) {
        throw new functions.https.HttpsError("unauthenticated", "User must be logged in.");
    }

    const uid = context.auth.uid;
    const battleId = assertValidDocId(data?.battleId, "battleId");
    const userRef = db.collection("users").doc(uid);

    const result = await db.runTransaction(async (transaction) => {
        const userDoc = await transaction.get(userRef);
        const userData = userDoc.data();
        if (!userDoc.exists || !userData || !userData.clanId || !isValidDocId(userData.clanId)) {
            throw new functions.https.HttpsError("failed-precondition", "User is not in a clan.");
        }
        if (!isFitRPGClass(userData.selectedClass)) {
            throw new functions.https.HttpsError("failed-precondition", "Create a hero first.");
        }

        const clanId = userData.clanId;
        const clanRef = db.collection("clans").doc(clanId);
        const clanDoc = await transaction.get(clanRef);
        if (!clanDoc.exists) {
            throw new functions.https.HttpsError("not-found", "Clan not found.");
        }

        const clanData = clanDoc.data()!;
        if (!clanData.activeWar || clanData.activeWar.phase !== "active") {
            throw new functions.https.HttpsError("failed-precondition", "Clan is not currently in an active war.");
        }
        const phaseEndsAtMs = clanData.activeWar.phaseEndsAt?.toMillis
            ? clanData.activeWar.phaseEndsAt.toMillis()
            : Number(clanData.activeWar.phaseEndsAt || 0);
        if (phaseEndsAtMs > 0 && Date.now() > phaseEndsAtMs) {
            throw new functions.https.HttpsError("failed-precondition", "Clan war battle phase has ended.");
        }

        const members = clanData.members || [];
        const memberIndex = members.findIndex((m: any) => m.id === uid);
        if (memberIndex === -1) {
            throw new functions.https.HttpsError("permission-denied", "Not a clan member.");
        }
        const attacksByUid = (clanData.activeWar.attacksByUid && typeof clanData.activeWar.attacksByUid === "object")
            ? { ...(clanData.activeWar.attacksByUid as Record<string, number>) }
            : {};
        const usedInWar = Math.max(Number(members[memberIndex].warAttacksUsed) || 0, Number(attacksByUid[uid]) || 0);
        if (usedInWar >= 3) {
            throw new functions.https.HttpsError("resource-exhausted", "Attack limit reached for this war.");
        }

        const opponentClanId = clanData.activeWar.opponentClanId || null;
        let oppRef: admin.firestore.DocumentReference | null = null;
        let oppDoc: admin.firestore.DocumentSnapshot | null = null;
        if (opponentClanId && !isBotClanId(opponentClanId)) {
            oppRef = db.collection("clans").doc(opponentClanId);
            oppDoc = await transaction.get(oppRef);
        }

        // If a server-stamped battleId is provided, it MUST be a completed server-stamped Clan War battle
        // belonging to this clan & caller (blocks 1v1 PvP double-claim & unfinished battle RNG fallback).
        const nowMs = Date.now();
        let battleRef: admin.firestore.DocumentReference | null = null;
        let battleClaimedBy: Record<string, boolean> | null = null;
        let battleDerivedWon: boolean | null = null;
        let battleDerivedWinnerId: string | null = null;
        let battleSimulatedPatch: Record<string, any> | null = null;
        if (battleId) {
            battleRef = db.collection("battles").doc(battleId);
            const battleDoc = await transaction.get(battleRef);
            if (!battleDoc.exists) {
                throw new functions.https.HttpsError("not-found", "Clan war battle not found.");
            }
            const battle = battleDoc.data()!;
            if (!isClanWarBattleType(battle.type)) {
                throw new functions.https.HttpsError("failed-precondition", "Battle is not a Clan War battle.");
            }
            if (typeof battle.clanId === "string" && battle.clanId.length > 0 && battle.clanId !== clanId) {
                throw new functions.https.HttpsError("permission-denied", "Battle belongs to another clan.");
            }
            const claimed = (battle.clanWarAttackClaimedBy || {}) as Record<string, boolean>;
            if (claimed[uid]) {
                throw new functions.https.HttpsError("already-exists", "Clan war attack already recorded for this battle.");
            }
            const createdAtMs = battle.createdAt?.toMillis ? battle.createdAt.toMillis() : null;
            if (
                battle.createdByServer !== true
                || !isBattleParticipant(battle, uid)
                || !canSettlePvPBattle(
                    {
                        status: battle.status,
                        localTeam: battle.localTeam,
                        opponentTeam: battle.opponentTeam,
                        surrenderedBy: battle.surrenderedBy,
                        createdAtMs,
                    },
                    nowMs
                )
            ) {
                throw new functions.https.HttpsError("failed-precondition", "Clan war battle is not settled yet.");
            }
            const lastBotTickAtMs = battle.lastBotTickAt?.toMillis
                ? battle.lastBotTickAt.toMillis()
                : Number(battle.lastBotTickAt || 0);
            const sim = simulateMissedBotTicks({
                localTeam: Array.isArray(battle.localTeam) ? battle.localTeam : [],
                opponentTeam: Array.isArray(battle.opponentTeam) ? battle.opponentTeam : [],
                surrenderedBy: battle.surrenderedBy,
                lastBotTickAtMs,
                createdAtMs,
                nowMs,
                damage: botTickDamage(resolveActiveClassLevel(userData)),
                seed: battleId,
            });
            const finalLocalTeam = sim.ticksApplied > 0 ? sim.localTeam : battle.localTeam;
            const finalOpponentTeam = sim.ticksApplied > 0 ? sim.opponentTeam : battle.opponentTeam;
            if (sim.ticksApplied > 0) {
                const tickTs = admin.firestore.Timestamp.fromMillis(sim.lastTickAtMs || nowMs);
                let nextLog = Array.isArray(battle.combatLog) ? battle.combatLog : [];
                for (const ev of sim.events) {
                    nextLog = appendCombatLog(nextLog, { ...ev, timestamp: tickTs });
                }
                battleSimulatedPatch = {
                    localTeam: finalLocalTeam,
                    opponentTeam: finalOpponentTeam,
                    combatLog: nextLog,
                    lastBotTickAt: tickTs,
                };
            }
            const winnerId = derivePvpWinnerId({
                localTeam: finalLocalTeam,
                opponentTeam: finalOpponentTeam,
                surrenderedBy: battle.surrenderedBy,
            });
            const outcome = pvpOutcomeForPlayer(
                winnerId,
                uid,
                teamPlayerIds(finalLocalTeam),
                teamPlayerIds(finalOpponentTeam)
            );
            battleDerivedWon = outcome === "win";
            battleDerivedWinnerId = winnerId;
            battleClaimedBy = { ...claimed, [uid]: true };
        }

        const dailyCap = checkAndIncrementDailyClanWarAttacks(userData.fitrpgRewardBudget, utcDayKey(nowMs));
        if (!dailyCap.ok) {
            throw new functions.https.HttpsError(
                "resource-exhausted",
                "Daily clan war attack limit reached (3/day across all clans)."
            );
        }

        const buffs = computeClanBuffMultipliers(clanData.activeBuffs, nowMs, Number(clanData.level) || 1);
        const won = battleDerivedWon === true;
        const scoreToAdd = won ? 100 : 0;

        members[memberIndex].warAttacksUsed = usedInWar + 1;
        attacksByUid[uid] = usedInWar + 1;
        if (won) {
            members[memberIndex].warScoreContributed = (members[memberIndex].warScoreContributed || 0) + scoreToAdd;
        }

        transaction.update(clanRef, {
            "activeWar.myClanScore": admin.firestore.FieldValue.increment(scoreToAdd),
            "activeWar.attacksByUid": attacksByUid,
            members: members
        });

        if (
            oppRef
            && oppDoc
            && oppDoc.exists
            && canUpdateOpponentClanWarScore(oppDoc.data()?.activeWar, clanId, scoreToAdd)
        ) {
            transaction.update(oppRef, {
                "activeWar.opponentClanScore": admin.firestore.FieldValue.increment(scoreToAdd)
            });
        }

        if (battleRef && battleClaimedBy) {
            const battleFinishUpdate: Record<string, any> = {
                ...(battleSimulatedPatch || {}),
                clanWarAttackClaimedBy: battleClaimedBy,
                status: "Finished",
            };
            if (battleDerivedWinnerId) {
                battleFinishUpdate.winnerId = battleDerivedWinnerId;
            }
            transaction.update(battleRef, battleFinishUpdate);
        }

        // Single reward path: grant war attack rewards server-side (client must not award).
        const selectedClass = userData.selectedClass || "Archer";
        const bonuses = computeConstellationBonuses(selectedClass, userData.unlockedConstellationIds);
        const xpGain = Math.round((won ? 80 : 25) * buffs.xpMultiplier * (1 + bonuses.xpBonus));
        const goldGain = Math.round((won ? 40 : 10) * buffs.goldMultiplier * (1 + bonuses.goldBonus));
        const { updates: progUpdates } = applyXpToProgression(
            userData.progressions || {},
            selectedClass,
            xpGain,
            userData
        );
        const userUpdates: Record<string, any> = {
            ...progUpdates,
            gold: admin.firestore.FieldValue.increment(goldGain),
            fitrpgRewardBudget: dailyCap.budget,
        };
        // Never award ranked PvP trophies for bot-opponent clan wars (closes bot-war trophy farming).
        if (!isBotClanId(opponentClanId)) {
            const cls = selectedClass;
            const trophies = { ...(userData.classTrophies || {}) };
            const deltaT = won ? 20 : -10;
            trophies[cls] = Math.max(0, (trophies[cls] || 0) + deltaT);
            userUpdates.classTrophies = trophies;
            userUpdates.pvpTrophies = trophies[cls] || 0;
        }
        transaction.update(userRef, userUpdates);

        return {
            success: true,
            scoreAdded: scoreToAdd,
            won,
            xp: xpGain,
            gold: goldGain,
            opponentClanId,
            myName: userData.username || userData.name || "A rival",
        };
    });

    if (result.success && result.won && result.opponentClanId && !isBotClanId(result.opponentClanId)) {
        const oppClanDoc = await db.collection("clans").doc(result.opponentClanId).get();
        if (oppClanDoc.exists) {
            const oppClan = oppClanDoc.data() || {};
            if (oppClan && Array.isArray(oppClan.members)) {
                const pushItems = oppClan.members
                    .filter((member: any) => typeof member?.id === "string" && member.id.length > 0)
                    .map((member: any) => ({
                        uid: String(member.id),
                        title: "Clan Under Attack! 🚨",
                        body: `${result.myName} just scored points against your clan!`,
                        data: { type: "clanWar" },
                    }));
                await sendPushBatch(pushItems);
            }
        }
    }

    return {
        success: result.success,
        scoreAdded: result.scoreAdded,
        won: result.won,
        xp: result.xp,
        gold: result.gold,
    };
});

// -------------------------------------------------------------------
// 4. HTTP Callable: Attack World Boss
// -------------------------------------------------------------------
export const attackWorldBoss = fitRpgOnCall(async (data, context) => {
    if (!context.auth) {
        throw new functions.https.HttpsError("unauthenticated", "User must be authenticated.");
    }

    const uid = context.auth.uid;
    const payload = data || {};
    const correctForm = payload.correctForm !== false;

    const bossRef = db.collection("world_bosses").doc("current");
    const attackerRef = bossRef.collection("attackers").doc(uid);
    const userRef = db.collection("users").doc(uid);
    let damage = 0;
    let graceWindowUsed = false;
    let consolationXp = 0;
    let consolationGold = 0;

    await db.runTransaction(async (transaction) => {
        const [bossDoc, userDoc, attackerDoc] = await Promise.all([
            transaction.get(bossRef),
            transaction.get(userRef),
            transaction.get(attackerRef),
        ]);
        if (!bossDoc.exists) {
            throw new functions.https.HttpsError("not-found", "World boss not found.");
        }
        if (!userDoc.exists) {
            throw new functions.https.HttpsError("not-found", "User not found.");
        }

        const bossData = bossDoc.data()!;
        const userData = userDoc.data()!;
        if (!isFitRPGClass(userData.selectedClass)) {
            throw new functions.https.HttpsError("failed-precondition", "Create a hero first.");
        }

        const nowMs = Date.now();
        const bossAlive = Boolean(bossData.isActive) && Number(bossData.currentHealth || 0) > 0;
        const inGraceWindow = !bossAlive && isWithinWorldBossGraceWindow(bossData, nowMs);
        if (!bossAlive && !inGraceWindow) {
            throw new functions.https.HttpsError("failed-precondition", "World boss is dead or inactive.");
        }

        const windowStart = userData.worldBossAttackWindowStart
            ? (userData.worldBossAttackWindowStart.toMillis
                ? userData.worldBossAttackWindowStart.toMillis()
                : Number(userData.worldBossAttackWindowStart))
            : 0;
        let attackCount = userData.worldBossAttackCount || 0;
        if (!windowStart || nowMs - windowStart > 60 * 60 * 1000) {
            attackCount = 0;
        }
        if (attackCount >= WORLD_BOSS_ATTACKS_PER_HOUR) {
            throw new functions.https.HttpsError("resource-exhausted", "World boss attack rate limit reached.");
        }

        const maxEnergy = Math.max(0, Number(userData.maxEnergy) || 100);
        const lastRegenMs = userData.lastEnergyRegenAt?.toMillis
            ? userData.lastEnergyRegenAt.toMillis()
            : Number(userData.lastEnergyRegenAt || 0);
        const regen = computePassiveRegen({
            energy: Number(userData.energy) || 0,
            maxEnergy,
            lastRegenAtMs: lastRegenMs,
            nowMs,
        });
        const energy = regen.energy;
        if (energy < WORLD_BOSS_ATTACK_ENERGY) {
            throw new functions.https.HttpsError("failed-precondition", "Not enough energy.");
        }

        const safeReps = Math.min(80, Math.max(0, Math.floor(Number(payload.reps) || 0)));
        const selectedClass = String(userData.selectedClass);
        const bonuses = computeConstellationBonuses(selectedClass, userData.unlockedConstellationIds);
        const baseDamage = worldBossDamageFromReps(computeEffectiveCombatPower(userData), safeReps, correctForm);
        damage = Math.min(
            WORLD_BOSS_MAX_DAMAGE_PER_CALL,
            Math.round(baseDamage * (1 + bonuses.damageBonus + bonuses.bossDamageBonus))
        );
        if (damage <= 0) {
            throw new functions.https.HttpsError("invalid-argument", "Reps required.");
        }

        const bossStartedAtMs = bossData.startedAt?.toMillis
            ? bossData.startedAt.toMillis()
            : Number(bossData.startedAt || 0);
        const attackerData = attackerDoc.exists ? attackerDoc.data() : null;
        if (inGraceWindow && !canClaimWorldBossGraceAttack(attackerData, bossStartedAtMs)) {
            throw new functions.https.HttpsError(
                "failed-precondition",
                "World boss grace attack already claimed for this cycle."
            );
        }
        const sameBossCycle = attackerData && Number(attackerData.bossStartedAtMs || 0) === bossStartedAtMs;
        const prevAttackerDamage = sameBossCycle
            ? Math.max(0, Math.floor(Number(attackerData?.damage) || 0))
            : Math.max(0, Math.floor(Number(bossData.topAttackers?.[uid]) || 0));
        const nextUserDamage = prevAttackerDamage + damage;
        const rawTopAttackers: Record<string, number> = { ...(bossData.topAttackers || {}) };
        rawTopAttackers[uid] = nextUserDamage;
        const topAttackers = capTopAttackersMap(rawTopAttackers, 50);

        if (bossAlive) {
            const currentHealth = Math.max(0, bossData.currentHealth - damage);
            const bossUpdates: any = {
                currentHealth,
                topAttackers,
            };
            if (currentHealth <= 0) {
                bossUpdates.isActive = false;
                bossUpdates.defeatedAt = admin.firestore.Timestamp.now();
            }
            transaction.update(bossRef, bossUpdates);
        } else {
            // Grace-window consolation raid: boss died mid-set within last 65s (allowed once per cycle)
            graceWindowUsed = true;
            consolationXp = Math.round(Math.min(200, Math.max(20, safeReps * 3)) * (1 + bonuses.xpBonus));
            consolationGold = Math.round(Math.min(60, Math.max(10, Math.floor(safeReps * 0.8))) * (1 + bonuses.goldBonus));
            transaction.update(bossRef, { topAttackers });
        }

        const attackerPayload: Record<string, any> = {
            uid,
            damage: nextUserDamage,
            bossTemplateId: bossData.bossTemplateId || "",
            bossStartedAtMs,
            updatedAt: admin.firestore.FieldValue.serverTimestamp(),
        };
        if (graceWindowUsed) {
            attackerPayload.graceAttackClaimed = true;
        } else if (!sameBossCycle) {
            attackerPayload.graceAttackClaimed = false;
        }
        transaction.set(attackerRef, attackerPayload, { merge: true });

        const nextEnergy = energy - WORLD_BOSS_ATTACK_ENERGY;
        // Reset regen clock when dropping below maxEnergy so stale timestamps cannot refund free energy
        const nextRegenAt = energy >= maxEnergy
            ? admin.firestore.Timestamp.fromMillis(nowMs)
            : admin.firestore.Timestamp.fromMillis(regen.nextRegenAtMs);

        let progressions = { ...(userData.progressions || {}) };
        const userUpdates: Record<string, any> = {
            energy: nextEnergy,
            lastEnergyRegenAt: nextRegenAt,
            lastActive: admin.firestore.FieldValue.serverTimestamp(),
            worldBossAttackCount: attackCount + 1,
            worldBossAttackWindowStart: attackCount === 0
                ? admin.firestore.Timestamp.now()
                : (userData.worldBossAttackWindowStart || admin.firestore.Timestamp.now()),
        };
        if (graceWindowUsed && consolationXp > 0) {
            const { updates: progUpdates } = applyXpToProgression(
                progressions,
                selectedClass,
                consolationXp,
                userData
            );
            Object.assign(userUpdates, progUpdates);
            progressions = progUpdates.progressions || progressions;
        }
        if (graceWindowUsed && consolationGold > 0) {
            userUpdates.gold = admin.firestore.FieldValue.increment(consolationGold);
        }
        const classProg = { ...(progressions[selectedClass] || { level: 1, xp: 0, totalReps: 0, storyStage: 1 }) };
        classProg.totalReps = Math.max(0, Math.floor(Number(classProg.totalReps) || 0)) + safeReps;
        progressions[selectedClass] = classProg;
        userUpdates.progressions = progressions;

        const statKey = statFieldKeyForClass(selectedClass);
        if (statKey && safeReps > 0) {
            userUpdates[statKey] = admin.firestore.FieldValue.increment(safeReps);
        }
        transaction.update(userRef, userUpdates);
    });

    return {
        success: true,
        energySpent: WORLD_BOSS_ATTACK_ENERGY,
        damage,
        graceWindow: graceWindowUsed,
        consolationXp,
        consolationGold,
    };
});

// -------------------------------------------------------------------
// 4b. PubSub Cron: Process World Boss Cycle
// -------------------------------------------------------------------
export const processWorldBossCycle = functions.runWith({ timeoutSeconds: 300, memory: "512MB" }).pubsub.schedule("0 * * * *").onRun(async (_context) => {
    const bossRef = db.collection("world_bosses").doc("current");

    // Crash-safe settlement: DO NOT set rewardsSettled=true before paying attackers!
    const settlement = await db.runTransaction(async (transaction) => {
        const bossDoc = await transaction.get(bossRef);
        if (!bossDoc.exists) {
            const initialHp = computeWorldBossMaxHP(1);
            const defaultBoss = {
                id: "current",
                bossTemplateId: "boss_dragon",
                maxHealth: initialHp,
                currentHealth: initialHp,
                isActive: true,
                startedAt: admin.firestore.Timestamp.now(),
                topAttackers: {},
                rewardsSettled: false,
            };
            transaction.set(bossRef, defaultBoss);
            return { action: "initialized" as const };
        }

        const bossData = bossDoc.data()!;
        const now = admin.firestore.Timestamp.now().toMillis();
        const startedAt = bossData.startedAt ? bossData.startedAt.toMillis() : now;
        const isOld = (now - startedAt) > 7 * 24 * 60 * 60 * 1000;

        if (bossData.isActive && bossData.currentHealth > 0 && !isOld) {
            return { action: "noop" as const };
        }

        if (bossData.currentHealth <= 0 && !bossData.rewardsSettled) {
            const defeatedAtMs = bossData.defeatedAt ? bossData.defeatedAt.toMillis() : 0;
            if (defeatedAtMs > 0 && (now - defeatedAtMs) < WORLD_BOSS_GRACE_WINDOW_MS) {
                return { action: "grace_wait" as const };
            }
            const updates: Record<string, any> = { isActive: false };
            if (!bossData.defeatedAt) {
                updates.defeatedAt = admin.firestore.Timestamp.now();
            }
            transaction.update(bossRef, updates);
            return {
                action: "reward" as const,
                topAttackers: bossData.topAttackers || {},
                bossStartedAtMs: startedAt,
                bossTemplateId: bossData.bossTemplateId as string | undefined,
            };
        }

        // Spawn replacement (defeated+settled, expired, or inactive) with dynamic HP scaling
        const priorAttackers = Object.keys(bossData.topAttackers || {}).length;
        const nextTemplateId = nextWorldBossTemplateId(bossData.bossTemplateId);
        const dynamicHealth = computeWorldBossMaxHP(priorAttackers);
        const spawnedAt = admin.firestore.Timestamp.now();
        transaction.set(bossRef, {
            id: "current",
            bossTemplateId: nextTemplateId,
            maxHealth: dynamicHealth,
            currentHealth: dynamicHealth,
            isActive: true,
            startedAt: spawnedAt,
            topAttackers: {},
            rewardsSettled: false,
        });
        return {
            action: "spawned" as const,
            templateId: nextTemplateId,
            newBossStartedAtMs: spawnedAt.toMillis(),
        };
    });

    const pruneStaleWorldBossAttackers = async (activeBossStartedAtMs: number): Promise<void> => {
        try {
            let totalPruned = 0;
            let lastDoc: FirebaseFirestore.QueryDocumentSnapshot | null = null;
            for (let page = 0; page < 50; page++) {
                let query = bossRef
                    .collection("attackers")
                    .orderBy(admin.firestore.FieldPath.documentId())
                    .limit(400);
                if (lastDoc) {
                    query = query.startAfter(lastDoc);
                }
                const snap = await query.get();
                if (snap.empty) break;
                lastDoc = snap.docs[snap.docs.length - 1];
                const staleRefs = snap.docs
                    .filter((d) => Number(d.data()?.bossStartedAtMs || 0) !== activeBossStartedAtMs)
                    .map((d) => d.ref);
                if (staleRefs.length > 0) {
                    const batch = db.batch();
                    for (const ref of staleRefs) {
                        batch.delete(ref);
                    }
                    await batch.commit();
                    totalPruned += staleRefs.length;
                }
                if (snap.size < 400) break;
            }
            if (totalPruned > 0) {
                console.log(`Pruned ${totalPruned} stale world boss attacker records.`);
            }
        } catch (err) {
            console.warn("Failed to prune stale world boss attackers:", err);
        }
    };

    if (settlement.action === "reward") {
        // Filter by current boss cycle FIRST before slicing top 100 so stale attackers never evict current-cycle top 100!
        let sortedAttackers: Array<[string, number]> = [];
        try {
            const cycleSnap = await bossRef
                .collection("attackers")
                .where("bossStartedAtMs", "==", settlement.bossStartedAtMs)
                .orderBy("damage", "desc")
                .limit(100)
                .get();
            if (!cycleSnap.empty) {
                sortedAttackers = cycleSnap.docs
                    .map((d) => [d.id, Math.floor(Number(d.data()?.damage) || 0)] as [string, number])
                    .filter(([, dmg]) => dmg > 0)
                    .sort((a, b) => b[1] - a[1])
                    .slice(0, 100);
            } else {
                // Fallback: scan & filter before slicing (handles legacy docs without bossStartedAtMs)
                const allSnap = await bossRef.collection("attackers").limit(500).get();
                if (!allSnap.empty) {
                    sortedAttackers = allSnap.docs
                        .filter((d) => {
                            const docCycleMs = Number(d.data()?.bossStartedAtMs || 0);
                            return docCycleMs === 0 || docCycleMs === settlement.bossStartedAtMs;
                        })
                        .map((d) => [d.id, Math.floor(Number(d.data()?.damage) || 0)] as [string, number])
                        .filter(([, dmg]) => dmg > 0)
                        .sort((a, b) => b[1] - a[1])
                        .slice(0, 100);
                }
            }
        } catch (err) {
            console.warn("World boss attackers subcollection read failed, falling back to map:", err);
        }
        if (sortedAttackers.length === 0) {
            const topAttackers = settlement.topAttackers || {};
            sortedAttackers = Object.entries(topAttackers)
                .map(([u, d]) => [u, Math.floor(Number(d) || 0)] as [string, number])
                .sort((a, b) => b[1] - a[1])
                .slice(0, 100);
        }

        let rewardedCount = 0;
        let allPayoutsSucceeded = true;
        for (let index = 0; index < sortedAttackers.length; index++) {
            const [uid] = sortedAttackers[index];
            const userRef = db.collection("users").doc(uid);
            const attackerRef = bossRef.collection("attackers").doc(uid);
            let rewardGold = 100;
            let rewardXP = 500;
            if (index === 0) { rewardGold = 5000; rewardXP = 10000; }
            else if (index < 10) { rewardGold = 2000; rewardXP = 5000; }
            else if (index < 50) { rewardGold = 500; rewardXP = 1500; }

            try {
                const paid = await db.runTransaction(async (tx) => {
                    const [userSnap, attSnap] = await Promise.all([
                        tx.get(userRef),
                        tx.get(attackerRef),
                    ]);
                    const attData = attSnap.exists ? (attSnap.data() || {}) : {};
                    if (
                        attData.rewarded === true
                        && Number(attData.bossStartedAtMs || 0) === settlement.bossStartedAtMs
                    ) {
                        return false;
                    }
                    if (userSnap.exists) {
                        const userData = userSnap.data() || {};
                        // Never pollute sibling-app or deleted user docs that have no FitRPG hero
                        if (isFitRPGClass(userData.selectedClass)) {
                            const selectedClass = String(userData.selectedClass);
                            const legacyPending = Math.min(10_000, Math.max(0, Math.floor(Number(userData.pendingWorldBossXp) || 0)));
                            const totalXp = rewardXP + legacyPending;
                            const { updates: progUpdates } = applyXpToProgression(
                                userData.progressions || {},
                                selectedClass,
                                totalXp,
                                userData
                            );
                            const updates: Record<string, any> = {
                                ...progUpdates,
                                gold: admin.firestore.FieldValue.increment(rewardGold),
                            };
                            if (legacyPending > 0) {
                                updates.pendingWorldBossXp = admin.firestore.FieldValue.delete();
                            }
                            tx.update(userRef, updates);
                        }
                    }
                    tx.set(
                        attackerRef,
                        {
                            uid,
                            bossStartedAtMs: settlement.bossStartedAtMs,
                            rewarded: true,
                            rewardedAt: admin.firestore.FieldValue.serverTimestamp(),
                        },
                        { merge: true }
                    );
                    return true;
                });
                if (paid) rewardedCount += 1;
            } catch (err) {
                allPayoutsSucceeded = false;
                console.warn(`World boss reward failed for ${uid}:`, err);
            }
        }

        if (rewardedCount > 0) {
            console.log(`Distributed gold+XP rewards to ${rewardedCount} players for defeating world boss.`);
        }

        if (!allPayoutsSucceeded) {
            console.warn("One or more world boss payouts failed; deferring rewardsSettled & respawn to next cycle.");
            return null;
        }

        // ONLY mark rewardsSettled & spawn next boss AFTER all attacker payouts succeed!
        // Wrap spawn in a transaction so duplicate Pub/Sub deliveries cannot overwrite a freshly spawned boss.
        const nextTemplateId = nextWorldBossTemplateId(settlement.bossTemplateId);
        const dynamicHealth = computeWorldBossMaxHP(sortedAttackers.length);
        const nextStartedAt = admin.firestore.Timestamp.now();
        const didSpawn = await db.runTransaction(async (tx) => {
            const freshSnap = await tx.get(bossRef);
            if (!freshSnap.exists) return false;
            const freshData = freshSnap.data() || {};
            const freshStartedMs = freshData.startedAt?.toMillis
                ? freshData.startedAt.toMillis()
                : Number(freshData.startedAt || 0);
            if (freshStartedMs !== settlement.bossStartedAtMs || freshData.rewardsSettled === true) {
                return false;
            }
            tx.set(bossRef, {
                id: "current",
                bossTemplateId: nextTemplateId,
                maxHealth: dynamicHealth,
                currentHealth: dynamicHealth,
                isActive: true,
                startedAt: nextStartedAt,
                topAttackers: {},
                rewardsSettled: false,
            });
            return true;
        });
        if (didSpawn) {
            await pruneStaleWorldBossAttackers(nextStartedAt.toMillis());
            console.log(`Spawned new world boss: ${nextTemplateId} (${dynamicHealth} HP)`);
        } else {
            console.log("Skipped duplicate world boss spawn (already settled by concurrent execution).");
        }
    } else if (settlement.action === "spawned") {
        await pruneStaleWorldBossAttackers(settlement.newBossStartedAtMs);
        console.log(`Spawned new world boss: ${settlement.templateId}`);
    } else if (settlement.action === "initialized") {
        console.log("Initialized first world boss.");
    }

    return null;
});

// -------------------------------------------------------------------
// 5. HTTP Callable: Send Friend Request
// -------------------------------------------------------------------
export const sendFriendRequest = fitRpgOnCall(async (data, context) => {
    if (!context.auth) throw new functions.https.HttpsError("unauthenticated", "Auth required.");
    
    const myUid = context.auth.uid;
    const targetUid = assertValidDocId(data?.targetUid, "targetUid");
    
    if (myUid === targetUid) {
        throw new functions.https.HttpsError("invalid-argument", "Invalid target user.");
    }

    const targetRef = db.collection("users").doc(targetUid);
    const myRef = db.collection("users").doc(myUid);
    const targetBlockedMeFitRpgRef = targetRef.collection("fitrpg_blocked").doc(myUid);
    const targetBlockedMeLegacyRef = targetRef.collection("blocked").doc(myUid);
    const iBlockedTargetFitRpgRef = myRef.collection("fitrpg_blocked").doc(targetUid);
    const iBlockedTargetLegacyRef = myRef.collection("blocked").doc(targetUid);
    
    let sentRequest = false;
    await db.runTransaction(async (transaction) => {
        const [
            targetDoc,
            blockedFitRpgSnap,
            blockedLegacySnap,
            iBlockedFitRpgSnap,
            iBlockedLegacySnap,
        ] = await Promise.all([
            transaction.get(targetRef),
            transaction.get(targetBlockedMeFitRpgRef),
            transaction.get(targetBlockedMeLegacyRef),
            transaction.get(iBlockedTargetFitRpgRef),
            transaction.get(iBlockedTargetLegacyRef),
        ]);
        if (!targetDoc.exists) throw new functions.https.HttpsError("not-found", "Target not found.");
        if (
            blockedFitRpgSnap.exists
            || blockedLegacySnap.exists
            || iBlockedFitRpgSnap.exists
            || iBlockedLegacySnap.exists
        ) {
            throw new functions.https.HttpsError("permission-denied", "Cannot send friend request to this user.");
        }
        
        const targetData = targetDoc.data();
        if (!targetData || !isFitRPGClass(targetData.selectedClass)) {
            throw new functions.https.HttpsError("not-found", "Target hero not found.");
        }
        
        const friends = targetData.friends || [];
        const friendRequests = targetData.friendRequests || [];
        
        if (!friends.includes(myUid) && !friendRequests.includes(myUid) && friendRequests.length < 100) {
            friendRequests.push(myUid);
            transaction.update(targetRef, { friendRequests: friendRequests });
            sentRequest = true;
        }
    });

    if (sentRequest) {
        const myDoc = await db.collection("users").doc(myUid).get();
        const myName = myDoc.data()?.username || myDoc.data()?.name || "Someone";
        await Promise.all([
            writeInAppNotification(targetUid, {
                title: "New Friend Request!",
                message: `${myName} wants to be your friend. Check the Friends list to accept.`,
                type: "SYSTEM",
                actionData: { type: "friendRequest", senderUid: myUid },
            }),
            sendPushNotification(
                targetUid,
                "Friend Request",
                `${myName} sent you a friend request!`,
                { type: "friendRequest", senderUid: myUid }
            ),
        ]);
    }
    
    return { success: true };
});


// -------------------------------------------------------------------
// 5b. HTTP Callable: Search Players (by username prefix or UID)
// -------------------------------------------------------------------
export const searchPlayers = fitRpgOnCall(async (data, context) => {
    if (!context.auth) throw new functions.https.HttpsError("unauthenticated", "Auth required.");
    
    const query: string = typeof data?.query === "string" ? data.query.trim() : "";
    if (query.length < 2) return { players: [] };
    
    const myUid = context.auth.uid;
    const results: any[] = [];
    
    // If query looks like a UID (20+ chars), try exact doc lookup
    if (query.length >= 20 && isValidDocId(query)) {
        try {
            const directDoc = await db.collection("users").doc(query).get();
            const directData = directDoc.data();
            if (directDoc.exists && directDoc.id !== myUid && isSearchableFitRPGPlayer(directData)) {
                results.push(stripUserForPublic({ ...directData, id: directDoc.id }, directDoc.id));
                return { players: results };
            }
        } catch (_) { /* ignore */ }
    }
    
    // Username prefix search using usernameLower field
    const lowerQuery = query.toLowerCase();
    const snap = await db.collection("users")
        .where("usernameLower", ">=", lowerQuery)
        .where("usernameLower", "<", lowerQuery + "\uf8ff")
        .limit(20)
        .get();
    
    for (const doc of snap.docs) {
        const docData = doc.data();
        if (doc.id !== myUid && isSearchableFitRPGPlayer(docData)) {
            results.push(stripUserForPublic({ ...docData, id: doc.id }, doc.id));
        }
    }
    
    // Fallback: exact case-insensitive username match
    if (results.length === 0) {
        const exactSnap = await db.collection("users")
            .where("username", "==", query)
            .limit(5)
            .get();
        for (const doc of exactSnap.docs) {
            const docData = doc.data();
            if (doc.id !== myUid && isSearchableFitRPGPlayer(docData)) {
                results.push(stripUserForPublic({ ...docData, id: doc.id }, doc.id));
            }
        }
    }
    
    return { players: results };
});

// -------------------------------------------------------------------
// 5c. HTTP Callable: Invite Friend to 3v3 Team
// -------------------------------------------------------------------
export const inviteToTeam3v3 = fitRpgOnCall(async (data, context) => {
    if (!context.auth) throw new functions.https.HttpsError("unauthenticated", "Auth required.");

    const myUid = context.auth.uid;
    const ticketId = assertValidDocId(data?.ticketId, "ticketId");
    const targetUid = assertValidDocId(data?.targetUid, "targetUid");
    if (myUid === targetUid) {
        throw new functions.https.HttpsError("invalid-argument", "Cannot invite yourself.");
    }

    const ticketRef = db.collection("matchmaking").doc(ticketId);
    const targetBlockedNewRef = db.collection("users").doc(targetUid).collection("fitrpg_blocked").doc(myUid);
    const targetBlockedLegacyRef = db.collection("users").doc(targetUid).collection("blocked").doc(myUid);

    const inviteOutcome = await db.runTransaction(async (transaction) => {
        const [ticketDoc, blockedNew, blockedLegacy] = await Promise.all([
            transaction.get(ticketRef),
            transaction.get(targetBlockedNewRef),
            transaction.get(targetBlockedLegacyRef),
        ]);
        if (!ticketDoc.exists) {
            throw new functions.https.HttpsError("not-found", "Lobby ticket not found.");
        }
        if (blockedNew.exists || blockedLegacy.exists) {
            return { success: false, reason: "blocked", newlyInvited: false };
        }
        const ticketData = ticketDoc.data() || {};
        if (ticketData.uid !== myUid) {
            throw new functions.https.HttpsError("permission-denied", "Only the lobby host can invite.");
        }
        const currentTeam: any[] = Array.isArray(ticketData.team) ? ticketData.team : [];
        const pendingInvites: string[] = Array.isArray(ticketData.pendingInvites) ? [...ticketData.pendingInvites] : [];
        if (currentTeam.some((p: any) => p?.id === targetUid)) {
            return { success: true, reason: "already_in_team", newlyInvited: false };
        }
        if (pendingInvites.includes(targetUid)) {
            return { success: true, reason: "already_invited", newlyInvited: false };
        }
        if (currentTeam.length + pendingInvites.length >= 3) {
            return { success: false, reason: "Team slots full", newlyInvited: false };
        }
        pendingInvites.push(targetUid);
        transaction.update(ticketRef, { pendingInvites });
        return { success: true, newlyInvited: true };
    });

    if (!inviteOutcome.success) {
        return { success: false, reason: inviteOutcome.reason };
    }
    if (inviteOutcome.newlyInvited) {
        const myDoc = await db.collection("users").doc(myUid).get();
        const myName = myDoc.data()?.username || myDoc.data()?.name || "Someone";
        await Promise.all([
            writeInAppNotification(targetUid, {
                title: "3v3 Team Invite! ⚔️",
                message: `${myName} wants you on their 3v3 team! Tap to join.`,
                type: "DUEL",
                actionData: { type: "teamInvite", ticketId, senderUid: myUid },
            }),
            sendPushNotification(
                targetUid,
                "3v3 Team Invite!",
                `${myName} invited you to join their 3v3 team!`,
                { type: "arena", ticketId }
            ),
        ]);
    }
    return { success: true };
});


// -------------------------------------------------------------------
// 6. HTTP Callable: Accept Friend Request
// -------------------------------------------------------------------
export const acceptFriendRequest = fitRpgOnCall(async (data, context) => {
    if (!context.auth) throw new functions.https.HttpsError("unauthenticated", "Auth required.");
    
    const myUid = context.auth.uid;
    const senderUid = assertValidDocId(data?.senderUid, "senderUid");
    
    if (myUid === senderUid) {
        throw new functions.https.HttpsError("invalid-argument", "Invalid sender.");
    }

    const myRef = db.collection("users").doc(myUid);
    const senderRef = db.collection("users").doc(senderUid);
    
    let accepted = false;
    await db.runTransaction(async (transaction) => {
        const [
            myDoc,
            senderDoc,
            myBlockedFitRpg,
            myBlockedLegacy,
            senderBlockedFitRpg,
            senderBlockedLegacy,
        ] = await Promise.all([
            transaction.get(myRef),
            transaction.get(senderRef),
            transaction.get(myRef.collection("fitrpg_blocked").doc(senderUid)),
            transaction.get(myRef.collection("blocked").doc(senderUid)),
            transaction.get(senderRef.collection("fitrpg_blocked").doc(myUid)),
            transaction.get(senderRef.collection("blocked").doc(myUid)),
        ]);
        
        if (!myDoc.exists || !senderDoc.exists) {
            throw new functions.https.HttpsError("not-found", "User not found.");
        }
        if (
            myBlockedFitRpg.exists
            || myBlockedLegacy.exists
            || senderBlockedFitRpg.exists
            || senderBlockedLegacy.exists
        ) {
            throw new functions.https.HttpsError("permission-denied", "Cannot accept friend request from a blocked user.");
        }
        
        const myData = myDoc.data() || {};
        const senderData = senderDoc.data() || {};
        
        const myRequests = [...(myData.friendRequests || [])];
        const myFriends = [...(myData.friends || [])];
        const senderFriends = [...(senderData.friends || [])];
        
        const requestIndex = myRequests.indexOf(senderUid);
        if (requestIndex === -1) {
            throw new functions.https.HttpsError(
                "failed-precondition",
                "No pending friend request from this user."
            );
        }
        const capCheck = canAddFriend(myFriends, senderFriends, myUid, senderUid);
        if (!capCheck.ok) {
            throw new functions.https.HttpsError(
                "resource-exhausted",
                capCheck.reason === "my_list_full"
                    ? "Your friend list is full (max 200 friends)."
                    : "This player's friend list is full (max 200 friends)."
            );
        }
        myRequests.splice(requestIndex, 1);
        
        if (!myFriends.includes(senderUid)) {
            myFriends.push(senderUid);
        }
        if (!senderFriends.includes(myUid)) {
            senderFriends.push(myUid);
        }
        
        transaction.update(myRef, {
            friendRequests: myRequests,
            friends: myFriends
        });
        
        transaction.update(senderRef, {
            friends: senderFriends
        });
        accepted = true;
    });

    if (accepted) {
        const myDoc = await db.collection("users").doc(myUid).get();
        const myName = myDoc.data()?.name || myDoc.data()?.username || "Someone";
        await sendPushNotification(
            senderUid,
            "Friend Request Accepted",
            `${myName} accepted your request!`,
            { type: "friendRequest", senderUid: myUid }
        );
    }
    
    return { success: true };
});


// -------------------------------------------------------------------
// 6b. HTTP Callable: Decline Friend Request
// -------------------------------------------------------------------
export const declineFriendRequest = fitRpgOnCall(async (data, context) => {
    if (!context.auth) throw new functions.https.HttpsError("unauthenticated", "Auth required.");

    const myUid = context.auth.uid;
    const senderUid = assertValidDocId(data?.senderUid, "senderUid");

    if (myUid === senderUid) {
        throw new functions.https.HttpsError("invalid-argument", "Invalid sender.");
    }

    const myRef = db.collection("users").doc(myUid);

    await db.runTransaction(async (transaction) => {
        const myDoc = await transaction.get(myRef);
        if (!myDoc.exists) return;

        const myData = myDoc.data() || {};
        const myRequests: string[] = Array.isArray(myData.friendRequests) ? [...myData.friendRequests] : [];
        const requestIndex = myRequests.indexOf(senderUid);
        if (requestIndex > -1) {
            myRequests.splice(requestIndex, 1);
            transaction.update(myRef, { friendRequests: myRequests });
        }
    });

    return { success: true };
});


// -------------------------------------------------------------------
// 6b2. HTTP Callable: Remove Friend (server-authoritative bidirectional)
// -------------------------------------------------------------------
export const removeFriend = fitRpgOnCall(async (data, context) => {
    if (!context.auth) throw new functions.https.HttpsError("unauthenticated", "Auth required.");

    const myUid = context.auth.uid;
    const targetUid = assertValidDocId(data?.targetUid, "targetUid");
    if (myUid === targetUid) {
        throw new functions.https.HttpsError("invalid-argument", "Invalid targetUid.");
    }

    const myRef = db.collection("users").doc(myUid);
    const targetRef = db.collection("users").doc(targetUid);

    await db.runTransaction(async (transaction) => {
        const myDoc = await transaction.get(myRef);
        const targetDoc = await transaction.get(targetRef);

        if (myDoc.exists) {
            const myFriends: string[] = Array.isArray(myDoc.data()?.friends) ? myDoc.data()!.friends : [];
            transaction.update(myRef, { friends: myFriends.filter((id) => id !== targetUid) });
        }
        if (targetDoc.exists) {
            const targetData = targetDoc.data() || {};
            const targetFriends: string[] = Array.isArray(targetData.friends) ? targetData.friends : [];
            if (isFitRPGClass(targetData.selectedClass) || targetFriends.includes(myUid)) {
                transaction.update(targetRef, { friends: targetFriends.filter((id) => id !== myUid) });
            }
        }
    });

    return { success: true };
});

// -------------------------------------------------------------------
// -------------------------------------------------------------------
// 6c. HTTP Callable: Accept Friend Duel
// -------------------------------------------------------------------
export const acceptFriendDuel = fitRpgOnCall(async (data, context) => {
    if (!context.auth) throw new functions.https.HttpsError("unauthenticated", "Auth required.");

    const uid = context.auth.uid;
    const ticketId = assertValidDocId(data?.ticketId, "ticketId");
    const acceptor = data?.acceptor; // { id, name, characterClass, health, maxHealth, avatarName, reps? }

    if (!acceptor || acceptor.id !== uid) {
        throw new functions.https.HttpsError("invalid-argument", "Invalid duel accept payload.");
    }

    const ticketRef = db.collection("matchmaking").doc(ticketId);

    const result = await db.runTransaction(async (transaction) => {
        const ticketDoc = await transaction.get(ticketRef);
        if (!ticketDoc.exists) {
            throw new functions.https.HttpsError("not-found", "Duel challenge not found.");
        }
        const ticket = ticketDoc.data()!;
        if (ticket.status !== "waitingForFriend") {
            throw new functions.https.HttpsError("failed-precondition", "Challenge is no longer available.");
        }
        if (ticket.targetUid !== uid) {
            throw new functions.https.HttpsError("permission-denied", "Not the challenged player.");
        }
        const battleId = ticket.battleId;
        if (!isValidDocId(battleId)) {
            throw new functions.https.HttpsError("failed-precondition", "Challenge missing valid battle.");
        }

        const battleRef = db.collection("battles").doc(battleId);
        const acceptorUserRef = db.collection("users").doc(uid);
        const challengerUserRef = db.collection("users").doc(ticket.uid);
        const [
            battleDoc,
            acceptorUserDoc,
            challengerUserDoc,
            challengerBlockedSnap,
            challengerBlockedLegacySnap,
            acceptorBlockedSnap,
            acceptorBlockedLegacySnap,
        ] = await Promise.all([
            transaction.get(battleRef),
            transaction.get(acceptorUserRef),
            transaction.get(challengerUserRef),
            transaction.get(challengerUserRef.collection("fitrpg_blocked").doc(uid)),
            transaction.get(challengerUserRef.collection("blocked").doc(uid)),
            transaction.get(acceptorUserRef.collection("fitrpg_blocked").doc(ticket.uid)),
            transaction.get(acceptorUserRef.collection("blocked").doc(ticket.uid)),
        ]);
        if (
            challengerBlockedSnap.exists
            || challengerBlockedLegacySnap.exists
            || acceptorBlockedSnap.exists
            || acceptorBlockedLegacySnap.exists
        ) {
            throw new functions.https.HttpsError("permission-denied", "Cannot duel a blocked user.");
        }
        if (!battleDoc.exists) {
            throw new functions.https.HttpsError("not-found", "Battle not found.");
        }

        const battleData = battleDoc.data() || {};
        if (!isBattleParticipant(battleData, ticket.uid)) {
            throw new functions.https.HttpsError("permission-denied", "Battle belongs to other players.");
        }
        if (battleData.createdByServer === true || battleData.status === "Finished") {
            throw new functions.https.HttpsError("failed-precondition", "Battle already started or finished.");
        }
        const rawChallenger = (battleData.localTeam && battleData.localTeam[0])
            || (ticket.team && ticket.team[0])
            || {
                id: ticket.uid,
                name: ticket.playerName,
                characterClass: ticket.playerClass,
                avatarName: ticket.playerAvatar,
            };
        const challenger = sanitizeBattlePlayerFromUser(
            ticket.uid,
            challengerUserDoc.exists ? challengerUserDoc.data() : null,
            rawChallenger
        );
        const acceptorPlayer = sanitizeBattlePlayerFromUser(
            uid,
            acceptorUserDoc.exists ? acceptorUserDoc.data() : null,
            acceptor
        );
        const nowMs = Date.now();
        const acceptorEnergyCheck = consumeOrDeductMatchEnergy(
            acceptorUserDoc.exists ? acceptorUserDoc.data() : {},
            10,
            nowMs
        );
        if (!acceptorEnergyCheck.ok) {
            throw new functions.https.HttpsError("failed-precondition", "Not enough energy (need 10).");
        }
        const challengerEnergyCheck = consumeOrDeductMatchEnergy(
            challengerUserDoc.exists ? challengerUserDoc.data() : {},
            10,
            nowMs
        );
        if (!challengerEnergyCheck.ok) {
            transaction.set(
                battleRef,
                { status: "Finished", winnerId: "declined" },
                { merge: true }
            );
            transaction.delete(ticketRef);
            return { energyAbort: "challenger_low_energy" as const };
        }

        const localTeam = [challenger];

        if (acceptorUserDoc.exists) {
            transaction.update(acceptorUserRef, acceptorEnergyCheck.updates);
        }
        if (challengerUserDoc.exists) {
            transaction.update(challengerUserRef, challengerEnergyCheck.updates);
        }

        const cleanBattleDoc = {
            id: battleId,
            type: normalizePvpBattleType(false),
            localTeam,
            opponentTeam: [acceptorPlayer],
            // Must match iOS BattleStatus.active rawValue ("Active Combat")
            status: "Active Combat",
            participantUids: participantUidsFromTeams(localTeam, [acceptorPlayer]),
            secondsRemaining: 60,
            combatLog: [],
            strikeCounts: {},
            lastStrikeAt: {},
            lastBotTickAt: null,
            isFriendDuel: true,
            createdByServer: true,
            createdAt: admin.firestore.FieldValue.serverTimestamp(),
        };
        transaction.set(battleRef, cleanBattleDoc);
        transaction.update(ticketRef, {
            status: "matched"
        });

        return { battleId, challenger, acceptor: acceptorPlayer };
    });

    if ("energyAbort" in result) {
        throw new functions.https.HttpsError("failed-precondition", "Challenger does not have enough energy (need 10).");
    }

    return { success: true, ...result };
});

// -------------------------------------------------------------------
// 6d. HTTP Callable: Decline Friend Duel
// -------------------------------------------------------------------
export const declineFriendDuel = fitRpgOnCall(async (data, context) => {
    if (!context.auth) throw new functions.https.HttpsError("unauthenticated", "Auth required.");

    const uid = context.auth.uid;
    const ticketId = assertValidDocId(data?.ticketId, "ticketId");

    const ticketRef = db.collection("matchmaking").doc(ticketId);
    await db.runTransaction(async (transaction) => {
        const ticketDoc = await transaction.get(ticketRef);
        if (!ticketDoc.exists) return;
        const ticket = ticketDoc.data()!;
        if (ticket.targetUid !== uid && ticket.uid !== uid) {
            throw new functions.https.HttpsError("permission-denied", "Not part of this duel.");
        }
        if (isValidDocId(ticket.battleId)) {
            const battleRef = db.collection("battles").doc(ticket.battleId);
            const battleDoc = await transaction.get(battleRef);
            if (battleDoc.exists) {
                const bData = battleDoc.data() || {};
                const canClose = canDeclineFriendDuelBattle(
                    ticket,
                    bData,
                    isBattleParticipant(bData, ticket.uid)
                );
                if (canClose) {
                    transaction.update(battleRef, {
                        status: "Finished",
                        winnerId: "declined"
                    });
                }
            }
        }
        transaction.delete(ticketRef);
    });

    return { success: true };
});

// -------------------------------------------------------------------
// 6e. HTTP Callable: Decline 3v3 Team Invite
// -------------------------------------------------------------------
export const declineTeamInvite = fitRpgOnCall(async (data, context) => {
    if (!context.auth) throw new functions.https.HttpsError("unauthenticated", "Auth required.");

    const uid = context.auth.uid;
    const ticketId = assertValidDocId(data?.ticketId, "ticketId");

    const ticketRef = db.collection("matchmaking").doc(ticketId);
    await db.runTransaction(async (transaction) => {
        const ticketDoc = await transaction.get(ticketRef);
        if (!ticketDoc.exists) return;
        const ticket = ticketDoc.data() || {};
        const pending: string[] = Array.isArray(ticket.pendingInvites) ? ticket.pendingInvites : [];
        if (!pending.includes(uid)) return;
        transaction.update(ticketRef, {
            pendingInvites: admin.firestore.FieldValue.arrayRemove(uid),
        });
    });

    return { success: true };
});


// -------------------------------------------------------------------
// 7. HTTP Callable: Join Team (queue join + 3v3 lobby invite accept)
// -------------------------------------------------------------------
export const joinTeam = fitRpgOnCall(async (data, context) => {
    if (!context.auth) throw new functions.https.HttpsError("unauthenticated", "Auth required.");
    
    const uid = context.auth.uid;
    const ticketId = assertValidDocId(data?.ticketId, "ticketId");
    const guests = data?.guests || [];
    
    if (!Array.isArray(guests) || guests.length === 0) {
        throw new functions.https.HttpsError("invalid-argument", "Invalid parameters.");
    }

    const rawCallerGuest = guests.find((g: any) => g && g.id === uid);
    if (!rawCallerGuest) {
        throw new functions.https.HttpsError("permission-denied", "Caller must be included in guests.");
    }

    const ref = db.collection("matchmaking").doc(ticketId);
    const userRef = db.collection("users").doc(uid);
    
    let success = false;
    let battleId: string | null = null;
    await db.runTransaction(async (transaction) => {
        const [doc, userSnap] = await Promise.all([
            transaction.get(ref),
            transaction.get(userRef),
        ]);
        if (!doc.exists) return;
        
        const ticket = doc.data();
        if (!ticket || ticket.status !== "searchingTeammates") return;

        // Block-list check between joining player and lobby host
        if (typeof ticket.uid === "string" && isValidDocId(ticket.uid) && ticket.uid !== uid) {
            const hostRef = db.collection("users").doc(ticket.uid);
            const [b1, b2, b3, b4] = await Promise.all([
                transaction.get(userRef.collection("fitrpg_blocked").doc(ticket.uid)),
                transaction.get(userRef.collection("blocked").doc(ticket.uid)),
                transaction.get(hostRef.collection("fitrpg_blocked").doc(uid)),
                transaction.get(hostRef.collection("blocked").doc(uid)),
            ]);
            if (b1.exists || b2.exists || b3.exists || b4.exists) {
                return;
            }
        }

        const pending: string[] = ticket.pendingInvites || [];
        const hasValidBattleId = isValidDocId(ticket.battleId);
        const isLobby = hasValidBattleId;
        // Private 3v3 lobby: only pending invitees may join via this CF, and must have >= 10 energy ready.
        if (isLobby && !pending.includes(uid)) {
            return;
        }
        if (isLobby) {
            const energyCheck = consumeOrDeductMatchEnergy(
                userSnap.exists ? userSnap.data() : {},
                10,
                Date.now()
            );
            if (!energyCheck.ok) {
                throw new functions.https.HttpsError("failed-precondition", "Not enough energy (need 10).");
            }
        }

        const sanitizedCaller = sanitizeBattlePlayerFromUser(
            uid,
            userSnap.exists ? userSnap.data() : null,
            rawCallerGuest
        );
        const sanitizedGuests = [sanitizedCaller];
        
        const merged = mergeTeamGuests(ticket.team || [], sanitizedGuests, 3);
        if (!merged.ok) return;

        // Validate lobby battle ownership & state INSIDE transaction before any writes
        let validLobbyBattleRef: admin.firestore.DocumentReference | null = null;
        if (hasValidBattleId) {
            const bRef = db.collection("battles").doc(ticket.battleId);
            const bDoc = await transaction.get(bRef);
            if (bDoc.exists) {
                const bData = bDoc.data() || {};
                if (
                    bData.createdByServer !== true
                    && bData.status === "Searching..."
                    && isBattleParticipant(bData, ticket.uid)
                ) {
                    validLobbyBattleRef = bRef;
                }
            }
        }
        
        const updates: any = { team: merged.team };
        if (pending.includes(uid)) {
            updates.pendingInvites = admin.firestore.FieldValue.arrayRemove(uid);
        }
        // Open queue promotes at 3; lobby stays searchingTeammates until host starts.
        if (!isLobby && merged.team.length === 3) {
            updates.status = "searchingOpponent";
        }
        
        transaction.update(ref, updates);
        if (validLobbyBattleRef) {
            transaction.update(validLobbyBattleRef, {
                localTeam: admin.firestore.FieldValue.arrayUnion(sanitizedCaller),
                participantUids: admin.firestore.FieldValue.arrayUnion(uid),
            });
        }
        battleId = isLobby ? ticket.battleId : null;
        success = true;
    });
    
    return { success: success, battleId };
});

export const leaveTeamMatchmaking = fitRpgOnCall(async (data, context) => {
    if (!context.auth) throw new functions.https.HttpsError("unauthenticated", "Auth required.");
    return handleLeaveTeamMatchmaking(db, context.auth.uid, data?.ticketId);
});

// -------------------------------------------------------------------
// 8. HTTP Callable: Match With Opponent
// -------------------------------------------------------------------

export const matchWithOpponent = fitRpgOnCall(async (data, context) => {
    if (!context.auth) throw new functions.https.HttpsError("unauthenticated", "Auth required.");
    
    const uid = context.auth.uid;
    const ticketCheck = requireMyTicketId(data?.myTicketId, data?.opponentTicketId);
    if (!ticketCheck.ok) {
        throw new functions.https.HttpsError(
            "invalid-argument",
            ticketCheck.reason === "missing_my_ticket"
                ? "myTicketId required — create your ticket before matching."
                : "Invalid opponent."
        );
    }
    const opponentTicketId = assertValidDocId(ticketCheck.opponentTicketId, "opponentTicketId");
    const myTicketId = assertValidDocId(ticketCheck.myTicketId, "myTicketId");

    const opponentRef = db.collection("matchmaking").doc(opponentTicketId);
    const myRef = db.collection("matchmaking").doc(myTicketId);
    
    let success = false;
    let actualOpponentData: any = null;
    let resolvedBattleId = "";
    let energyAbortReason: string | null = null;
    await db.runTransaction(async (transaction) => {
        const [opDoc, myDoc] = await Promise.all([
            transaction.get(opponentRef),
            transaction.get(myRef)
        ]);
        if (!opDoc.exists || !myDoc.exists) return;
        
        const currentOpp = opDoc.data();
        const myTicket = myDoc.data();
        if (!canMatchTickets(myTicket, currentOpp, uid).ok || !currentOpp || !myTicket) return;
        
        actualOpponentData = currentOpp;
        const oppHasBattleId = isValidDocId(currentOpp.battleId);
        const myHasBattleId = !oppHasBattleId && isValidDocId(myTicket.battleId);
        let candidateBattleId = oppHasBattleId
            ? currentOpp.battleId
            : (myHasBattleId ? myTicket.battleId : randomUUID());
        const candidateOwnerUid = oppHasBattleId
            ? String(currentOpp.uid)
            : (myHasBattleId ? String(myTicket.uid) : "");
        let battleRef = db.collection("battles").doc(candidateBattleId);
        const myUserRef = db.collection("users").doc(uid);
        const oppUserRef = db.collection("users").doc(currentOpp.uid);
        const [
            existingBattleDoc,
            myUserDoc,
            oppUserDoc,
            myBlockedOppFitRpg,
            myBlockedOppLegacy,
            oppBlockedMeFitRpg,
            oppBlockedMeLegacy,
        ] = await Promise.all([
            transaction.get(battleRef),
            transaction.get(myUserRef),
            transaction.get(oppUserRef),
            transaction.get(myUserRef.collection("fitrpg_blocked").doc(currentOpp.uid)),
            transaction.get(myUserRef.collection("blocked").doc(currentOpp.uid)),
            transaction.get(oppUserRef.collection("fitrpg_blocked").doc(uid)),
            transaction.get(oppUserRef.collection("blocked").doc(uid)),
        ]);
        if (
            myBlockedOppFitRpg.exists
            || myBlockedOppLegacy.exists
            || oppBlockedMeFitRpg.exists
            || oppBlockedMeLegacy.exists
        ) {
            return;
        }
        if (existingBattleDoc.exists) {
            const existingData = existingBattleDoc.data() || {};
            // Only reuse an unstamped "Searching..." lobby battle belonging to candidateOwnerUid;
            // otherwise allocate a fresh UUID battle ID (blocks pre-stamp poisoning & 3v3 lobby hijack).
            if (!candidateOwnerUid || !canReuseMatchmakingBattle(existingData, candidateOwnerUid)) {
                candidateBattleId = randomUUID();
                battleRef = db.collection("battles").doc(candidateBattleId);
            }
        }
        resolvedBattleId = candidateBattleId;

        const nowMs = Date.now();
        const energyCheck = consumeOrDeductMatchEnergy(
            myUserDoc.exists ? myUserDoc.data() : {},
            10,
            nowMs
        );
        if (!energyCheck.ok) {
            throw new functions.https.HttpsError("failed-precondition", "Not enough energy (need 10).");
        }

        const oppEnergyCheck = consumeOrDeductMatchEnergy(
            oppUserDoc.exists ? oppUserDoc.data() : {},
            10,
            nowMs
        );
        if (!oppEnergyCheck.ok) {
            transaction.delete(opponentRef);
            energyAbortReason = "Opponent does not have enough energy (need 10).";
            return;
        }

        const isTeam3v3 = myTicket.teamType === "3v3 Team Battle" || myTicket.teamType === "team3v3"
            || currentOpp.teamType === "3v3 Team Battle" || currentOpp.teamType === "team3v3";
        const resolvedTeamType = normalizePvpBattleType(isTeam3v3);
        const teammateUserDocs = new Map<string, Record<string, any>>();
        const localTeam = await sanitizeTeamInTransaction(
            transaction,
            myTicket.team || [],
            myTicket.uid,
            resolvedTeamType,
            teammateUserDocs
        );
        const opponentTeam = await sanitizeTeamInTransaction(
            transaction,
            currentOpp.team || [],
            currentOpp.uid,
            resolvedTeamType,
            teammateUserDocs
        );
        if (hasOverlappingTeamMembers(localTeam, opponentTeam)) {
            return;
        }

        // Deduct 10 EN for all human teammates in 3v3 (skipping bots & already-checked captains), deduplicated by UID
        const teammateEnergyUpdates = new Map<string, { ref: admin.firestore.DocumentReference; updates: Record<string, any> }>();
        const captainUids = new Set<string>([uid, String(currentOpp.uid || "")]);
        if (isTeam3v3) {
            for (const member of localTeam) {
                if (!member?.id || member.isBot || member.id.startsWith("bot_") || captainUids.has(member.id) || teammateEnergyUpdates.has(member.id)) continue;
                const mData = teammateUserDocs.get(member.id);
                if (!mData) continue;
                const check = consumeOrDeductMatchEnergy(mData, 10, nowMs);
                if (!check.ok) {
                    throw new functions.https.HttpsError("failed-precondition", "A teammate does not have enough energy (need 10).");
                }
                teammateEnergyUpdates.set(member.id, { ref: db.collection("users").doc(member.id), updates: check.updates });
            }
            for (const member of opponentTeam) {
                if (!member?.id || member.isBot || member.id.startsWith("bot_") || captainUids.has(member.id) || teammateEnergyUpdates.has(member.id)) continue;
                const mData = teammateUserDocs.get(member.id);
                if (!mData) continue;
                const check = consumeOrDeductMatchEnergy(mData, 10, nowMs);
                if (!check.ok) {
                    transaction.delete(opponentRef);
                    energyAbortReason = "An opponent teammate does not have enough energy (need 10).";
                    return;
                }
                teammateEnergyUpdates.set(member.id, { ref: db.collection("users").doc(member.id), updates: check.updates });
            }
        }
        
        if (myUserDoc.exists) {
            transaction.update(myUserRef, energyCheck.updates);
        }
        if (oppUserDoc.exists) {
            transaction.update(oppUserRef, oppEnergyCheck.updates);
        }
        for (const item of teammateEnergyUpdates.values()) {
            transaction.update(item.ref, item.updates);
        }
        transaction.update(opponentRef, {
            status: "matched",
            battleId: resolvedBattleId
        });
        transaction.update(myRef, {
            status: "matched",
            battleId: resolvedBattleId
        });

        transaction.set(battleRef, {
            id: resolvedBattleId,
            type: resolvedTeamType,
            // Must match iOS BattleStatus.active rawValue ("Active Combat")
            status: "Active Combat",
            localTeam,
            opponentTeam,
            participantUids: participantUidsFromTeams(localTeam, opponentTeam),
            secondsRemaining: 60,
            combatLog: [],
            strikeCounts: {},
            lastStrikeAt: {},
            lastBotTickAt: null,
            createdByServer: true,
            createdAt: admin.firestore.FieldValue.serverTimestamp(),
        });

        success = true;
    });

    if (energyAbortReason) {
        throw new functions.https.HttpsError("failed-precondition", energyAbortReason);
    }
    
    return { success: success, battleId: resolvedBattleId, opponentData: actualOpponentData };
});

// -------------------------------------------------------------------
// 8b. HTTP Callable: Purchase Shop Item
// -------------------------------------------------------------------
export const purchaseItem = fitRpgOnCall(async (data, context) => {
    if (!context.auth) throw new functions.https.HttpsError("unauthenticated", "Auth required.");

    const uid = context.auth.uid;
    const itemId = typeof data?.itemId === "string" ? data.itemId.trim() : "";
    if (!itemId || !Object.prototype.hasOwnProperty.call(SHOP_ITEM_COSTS, itemId)) {
        throw new functions.https.HttpsError("invalid-argument", "Unknown shop item.");
    }

    const cost = SHOP_ITEM_COSTS[itemId];
    const slot = (Object.prototype.hasOwnProperty.call(SHOP_ITEM_SLOTS, itemId)
        ? SHOP_ITEM_SLOTS[itemId]
        : "weapon").toLowerCase();
    const userRef = db.collection("users").doc(uid);

    const result = await db.runTransaction(async (transaction) => {
        const userDoc = await transaction.get(userRef);
        if (!userDoc.exists) throw new functions.https.HttpsError("not-found", "User not found.");
        const userData = userDoc.data() || {};
        if (!isFitRPGClass(userData.selectedClass)) {
            throw new functions.https.HttpsError("failed-precondition", "Create a hero first.");
        }
        const owned: string[] = userData.ownedEquipmentIds || [];
        if (owned.includes(itemId)) {
            return { success: true, alreadyOwned: true, gold: userData.gold || 0 };
        }
        const gold = userData.gold || 0;
        if (gold < cost) {
            throw new functions.https.HttpsError("failed-precondition", "Not enough gold.");
        }
        owned.push(itemId);
        const updates: any = {
            gold: gold - cost,
            ownedEquipmentIds: owned
        };
        const canAutoEquip = isItemAllowedForClass(itemId, userData.selectedClass);
        if (canAutoEquip && slot === "weapon" && !userData.equippedWeaponId) updates.equippedWeaponId = itemId;
        if (canAutoEquip && slot === "armor" && !userData.equippedArmorId) updates.equippedArmorId = itemId;
        if (canAutoEquip && slot === "ring" && !userData.equippedRingId) updates.equippedRingId = itemId;
        if (canAutoEquip && slot === "amulet" && !userData.equippedAmuletId) updates.equippedAmuletId = itemId;
        transaction.update(userRef, updates);
        return { success: true, alreadyOwned: false, gold: gold - cost, cost };
    });

    return result;
});

// -------------------------------------------------------------------
// 9. HTTP Callable: Equip Item
// -------------------------------------------------------------------
export const equipItem = fitRpgOnCall(async (data, context) => {
    if (!context.auth) throw new functions.https.HttpsError("unauthenticated", "Auth required.");
    
    const uid = context.auth.uid;
    const itemId = typeof data?.itemId === "string" ? data.itemId : "";
    const slot = typeof data?.slot === "string" ? data.slot : "";
    const unequip = data?.unequip === true;
    
    if (!slot) {
        throw new functions.https.HttpsError("invalid-argument", "Missing slot.");
    }
    if (!unequip && !itemId) {
        throw new functions.https.HttpsError("invalid-argument", "Missing itemId or slot.");
    }
    
    const slotKey = (() => {
        const s = slot.toLowerCase();
        if (s === "weapon") return "equippedWeaponId";
        if (s === "armor") return "equippedArmorId";
        if (s === "ring") return "equippedRingId";
        if (s === "amulet") return "equippedAmuletId";
        return null;
    })();
    if (!slotKey) {
        throw new functions.https.HttpsError("invalid-argument", "Invalid slot.");
    }
    
    const userRef = db.collection("users").doc(uid);
    
    await db.runTransaction(async (transaction) => {
        const userDoc = await transaction.get(userRef);
        if (!userDoc.exists) throw new functions.https.HttpsError("not-found", "User not found.");
        
        const userData = userDoc.data();
        if (!userData) return;
        if (!isFitRPGClass(userData.selectedClass)) {
            throw new functions.https.HttpsError("failed-precondition", "Create a hero first.");
        }

        if (unequip) {
            transaction.update(userRef, { [slotKey]: admin.firestore.FieldValue.delete() });
            return;
        }
        
        const ownedIds = userData.ownedEquipmentIds || [];
        const isStarter = ["w_arch_1", "w_mage_1", "w_swor_1", "w_heal_1", "a_arch_1", "a_mage_1", "a_swor_1", "a_heal_1"].includes(itemId);
        if (!isStarter && !ownedIds.includes(itemId)) {
             throw new functions.https.HttpsError("failed-precondition", "User does not own this item.");
        }
        if (!isItemCompatibleWithSlot(itemId, slot, SHOP_ITEM_SLOTS)) {
             throw new functions.https.HttpsError("invalid-argument", "Item does not match this equipment slot.");
        }
        if (!isItemAllowedForClass(itemId, userData.selectedClass)) {
             throw new functions.https.HttpsError("failed-precondition", "Item is restricted to another class.");
        }
        
        transaction.update(userRef, { [slotKey]: itemId });
    });
    
    return { success: true, unequip };
});

// -------------------------------------------------------------------
// 9b. HTTP Callable: Allocate Stat Point (Constellation Skill Tree)
// -------------------------------------------------------------------
export const allocateStatPoint = fitRpgOnCall(async (data, context) => {
    if (!context.auth) throw new functions.https.HttpsError("unauthenticated", "Auth required.");

    const uid = context.auth.uid;
    const stat = String(data?.stat || "");
    const hasNodeId = data?.nodeId !== undefined && data?.nodeId !== null && data?.nodeId !== "";
    const rawNodeId = typeof data?.nodeId === "string" ? data.nodeId.trim() : "";
    if (hasNodeId && !rawNodeId) {
        throw new functions.https.HttpsError("invalid-argument", "Invalid constellation nodeId.");
    }
    const userRef = db.collection("users").doc(uid);

    const result = await db.runTransaction(async (transaction) => {
        const userDoc = await transaction.get(userRef);
        if (!userDoc.exists) throw new functions.https.HttpsError("not-found", "User not found.");
        const userData = userDoc.data() || {};
        if (!isFitRPGClass(userData.selectedClass)) {
            throw new functions.https.HttpsError("failed-precondition", "Create a hero first.");
        }

        const allocation = allocateStatPointUpdate(stat, userData);
        if (!allocation.ok) {
            if (allocation.reason === "invalid_stat") {
                throw new functions.https.HttpsError("invalid-argument", "Invalid stat code.");
            }
            throw new functions.https.HttpsError("failed-precondition", "No stat points available.");
        }

        const updates: Record<string, any> = { ...allocation.updates };
        let unlockedNodeId: string | undefined;
        if (hasNodeId) {
            const verdict = validateConstellationUnlock(
                userData.selectedClass,
                userData.unlockedConstellationIds,
                rawNodeId,
                allocation.stat
            );
            if (!verdict.ok) {
                if (verdict.reason === "unknown_node") {
                    throw new functions.https.HttpsError("invalid-argument", "Unknown constellation node.");
                }
                if (verdict.reason === "stat_mismatch") {
                    throw new functions.https.HttpsError("invalid-argument", "Requested stat does not match constellation node.");
                }
                if (verdict.reason === "wrong_class") {
                    throw new functions.https.HttpsError("failed-precondition", "Constellation node belongs to another class.");
                }
                if (verdict.reason === "missing_prerequisite") {
                    throw new functions.https.HttpsError("failed-precondition", "Unlock the prerequisite constellation node first.");
                }
                throw new functions.https.HttpsError("failed-precondition", "Constellation node already unlocked.");
            }
            unlockedNodeId = verdict.node.id;
            updates.unlockedConstellationIds = admin.firestore.FieldValue.arrayUnion(verdict.node.id);
        }

        transaction.update(userRef, updates);
        return {
            success: true,
            stat: allocation.stat,
            statPoints: allocation.updates.statPoints,
            newValue: allocation.newValue,
            nodeId: unlockedNodeId,
        };
    });

    return result;
});

// -------------------------------------------------------------------
// 9c. HTTP Callable: Deposit Gold to Clan Treasury
// -------------------------------------------------------------------
export const depositClanGold = fitRpgOnCall(async (data, context) => {
    if (!context.auth) throw new functions.https.HttpsError("unauthenticated", "Auth required.");

    const uid = context.auth.uid;
    const userRef = db.collection("users").doc(uid);

    const result = await db.runTransaction(async (transaction) => {
        const userDoc = await transaction.get(userRef);
        if (!userDoc.exists) throw new functions.https.HttpsError("not-found", "User not found.");
        const userData = userDoc.data() || {};
        const clanId = typeof userData.clanId === "string" ? userData.clanId : "";
        if (!clanId || !isValidDocId(clanId)) {
            throw new functions.https.HttpsError("failed-precondition", "Join a clan before depositing gold.");
        }

        const clanRef = db.collection("clans").doc(clanId);
        const clanDoc = await transaction.get(clanRef);
        if (!clanDoc.exists) {
            throw new functions.https.HttpsError("not-found", "Clan not found.");
        }
        const clanData = clanDoc.data() || {};
        const members = Array.isArray(clanData.members) ? clanData.members : [];
        if (!members.some((m: any) => m.id === uid)) {
            throw new functions.https.HttpsError("permission-denied", "Not a clan member.");
        }

        const dep = computeClanTreasuryDeposit({
            userGold: userData.gold,
            treasuryGold: clanData.treasuryGold,
            amount: data?.amount,
        });
        if (!dep.ok) {
            if (dep.reason === "invalid_amount") {
                throw new functions.https.HttpsError("invalid-argument", "Invalid deposit amount.");
            }
            throw new functions.https.HttpsError("failed-precondition", "Not enough gold.");
        }

        transaction.update(userRef, { gold: dep.nextUserGold });
        transaction.update(clanRef, { treasuryGold: dep.nextTreasuryGold });

        return {
            success: true,
            gold: dep.nextUserGold,
            treasuryGold: dep.nextTreasuryGold,
        };
    });

    return result;
});

// -------------------------------------------------------------------
// 9d. HTTP Callable: Activate Clan Buff (Leader / Officer)
// -------------------------------------------------------------------
export const activateClanBuff = fitRpgOnCall(async (data, context) => {
    if (!context.auth) throw new functions.https.HttpsError("unauthenticated", "Auth required.");

    const uid = context.auth.uid;
    const userRef = db.collection("users").doc(uid);

    const result = await db.runTransaction(async (transaction) => {
        const userDoc = await transaction.get(userRef);
        if (!userDoc.exists) throw new functions.https.HttpsError("not-found", "User not found.");
        const userData = userDoc.data() || {};
        const clanId = typeof userData.clanId === "string" ? userData.clanId : "";
        if (!clanId || !isValidDocId(clanId)) {
            throw new functions.https.HttpsError("failed-precondition", "Join a clan first.");
        }

        const clanRef = db.collection("clans").doc(clanId);
        const clanDoc = await transaction.get(clanRef);
        if (!clanDoc.exists) {
            throw new functions.https.HttpsError("not-found", "Clan not found.");
        }
        const clanData = clanDoc.data() || {};
        const members = Array.isArray(clanData.members) ? clanData.members : [];
        const me = members.find((m: any) => m.id === uid);
        if (!me) {
            throw new functions.https.HttpsError("permission-denied", "Not a clan member.");
        }

        const activation = computeClanBuffActivation({
            buffId: data?.buffId,
            role: me.role,
            treasuryGold: clanData.treasuryGold,
            activeBuffs: clanData.activeBuffs,
            nowMs: Date.now(),
        });
        if (!activation.ok) {
            if (activation.reason === "forbidden") {
                throw new functions.https.HttpsError("permission-denied", "Only Leaders and Officers can activate Guild Blessings.");
            }
            if (activation.reason === "invalid_buff") {
                throw new functions.https.HttpsError("invalid-argument", "Unknown guild blessing.");
            }
            if (activation.reason === "insufficient_treasury") {
                throw new functions.https.HttpsError("failed-precondition", "Not enough gold in Castle Treasury.");
            }
            throw new functions.https.HttpsError("already-exists", "This Guild Blessing is already active.");
        }

        transaction.update(clanRef, {
            treasuryGold: activation.nextTreasuryGold,
            activeBuffs: activation.nextActiveBuffs,
        });

        return {
            success: true,
            buffId: activation.buffId,
            treasuryGold: activation.nextTreasuryGold,
            activeBuffs: activation.nextActiveBuffs,
            expiresAt: activation.expiresAt,
        };
    });

    return result;
});

// -------------------------------------------------------------------
// 10a. HTTP Callable: Start PvE Battle (server-stamped session + 10 EN deduction)
// -------------------------------------------------------------------
export const startPvEBattle = fitRpgOnCall(async (data, context) => {
    if (!context.auth) throw new functions.https.HttpsError("unauthenticated", "Auth required.");

    const uid = context.auth.uid;
    const payload = data || {};
    const mode = String(payload.mode || "").trim().toLowerCase();
    if (mode !== "boss_raid" && mode !== "dungeon") {
        throw new functions.https.HttpsError("invalid-argument", "mode must be 'boss_raid' or 'dungeon'.");
    }

    const requestedBossId = typeof payload.bossId === "string" ? payload.bossId.trim() : "";
    const resolvedBossId = mode === "dungeon" ? "dungeon" : requestedBossId;
    if (mode === "boss_raid" && !resolvedBossId) {
        throw new functions.https.HttpsError("invalid-argument", "bossId is required for boss_raid.");
    }
    if (resolvedBossId && !pveBossReward(resolvedBossId, true).ok) {
        throw new functions.https.HttpsError("invalid-argument", "Unknown PvE bossId.");
    }

    const rawExerciseClass = typeof payload.exerciseClass === "string" ? payload.exerciseClass.trim() : "";
    const validExerciseClass = isFitRPGClass(rawExerciseClass) ? rawExerciseClass : null;

    const userRef = db.collection("users").doc(uid);
    const sessionId = randomUUID();
    const sessionRef = db.collection("pve_sessions").doc(sessionId);

    const out = await db.runTransaction(async (transaction) => {
        const userDoc = await transaction.get(userRef);
        if (!userDoc.exists) throw new functions.https.HttpsError("not-found", "User not found.");
        const userData = userDoc.data() || {};
        if (!isFitRPGClass(userData.selectedClass)) {
            throw new functions.https.HttpsError("failed-precondition", "Create a hero first.");
        }

        const nowMs = Date.now();
        const regen = applyPassiveEnergyRegen(userData, nowMs);
        if (regen.energy < PVE_BATTLE_ENERGY) {
            throw new functions.https.HttpsError("failed-precondition", "Not enough energy (need 10)");
        }
        const nextEnergy = regen.energy - PVE_BATTLE_ENERGY;
        const nextRegenAt = regen.energy >= regen.maxEnergy
            ? admin.firestore.Timestamp.fromMillis(nowMs)
            : admin.firestore.Timestamp.fromMillis(regen.nextRegenAtMs);

        transaction.update(userRef, {
            energy: nextEnergy,
            lastEnergyRegenAt: nextRegenAt,
            lastActive: admin.firestore.FieldValue.serverTimestamp(),
        });
        transaction.set(sessionRef, {
            uid,
            mode,
            bossId: resolvedBossId || null,
            exerciseClass: validExerciseClass,
            energySpent: PVE_BATTLE_ENERGY,
            createdAt: admin.firestore.Timestamp.now(),
            settled: false,
        });

        return { sessionId, energy: nextEnergy };
    });

    return { success: true, sessionId: out.sessionId, energy: out.energy };
});

// -------------------------------------------------------------------
// 10. HTTP Callable: Resolve PvE Battle
// -------------------------------------------------------------------
export const resolvePvEBattle = fitRpgOnCall(async (data, context) => {
    if (!context.auth) throw new functions.https.HttpsError("unauthenticated", "Auth required.");
    
    const uid = context.auth.uid;
    const payload = data || {};
    const sessionId = typeof payload.sessionId === "string" ? payload.sessionId.trim() : "";
    if (!isValidDocId(sessionId)) {
        throw new functions.https.HttpsError("failed-precondition", "Valid PvE sessionId is required.");
    }
    const won = payload.won === true;
    const safeReps = clampInt(payload.reps, 0, 120, 0);
    
    const userRef = db.collection("users").doc(uid);
    const sessionRef = db.collection("pve_sessions").doc(sessionId);
    let droppedItemId: string | null = null;
    let finalXp = 0;
    let finalGold = 0;
    let duplicateBonusGold = 0;
    
    await db.runTransaction(async (transaction) => {
        droppedItemId = null;
        duplicateBonusGold = 0;
        const [userDoc, sessionDoc] = await Promise.all([
            transaction.get(userRef),
            transaction.get(sessionRef),
        ]);
        if (!userDoc.exists) throw new functions.https.HttpsError("not-found", "User not found.");
        if (!sessionDoc.exists) {
            throw new functions.https.HttpsError("failed-precondition", "PvE session not found.");
        }
        
        const userData = userDoc.data();
        if (!userData) return;
        if (!isFitRPGClass(userData.selectedClass)) {
            throw new functions.https.HttpsError("failed-precondition", "Create a hero first.");
        }

        const nowMs = Date.now();
        const sessionData = sessionDoc.data() || {};
        const sessionCreatedMs = sessionData.createdAt?.toMillis
            ? sessionData.createdAt.toMillis()
            : Number(sessionData.createdAt || 0);
        const sessionCheck = validatePvESessionForResolve({
            session: {
                uid: sessionData.uid,
                mode: sessionData.mode,
                bossId: sessionData.bossId,
                settled: sessionData.settled,
                createdAtMs: sessionCreatedMs,
            },
            uid,
            requestedBossId: payload.bossId,
            won,
            nowMs,
        });
        if (!sessionCheck.ok) {
            const msg = sessionCheck.reason === "too_fast"
                ? "PvE battle completed too quickly."
                : sessionCheck.reason === "already_settled"
                ? "PvE session already settled."
                : "Invalid PvE session.";
            throw new functions.https.HttpsError("failed-precondition", msg);
        }

        const reward = pveBossReward(sessionCheck.bossId, won);
        if (!reward.ok) {
            throw new functions.https.HttpsError("invalid-argument", "Unknown boss.");
        }
        const bossLootChance = reward.lootChance;
        const bossXp = reward.xp;
        const bossGold = reward.gold;

        let clanBuffs = { xpMultiplier: 1.0, goldMultiplier: 1.0, warPowerBonus: 0.0 };
        if (typeof userData.clanId === "string" && isValidDocId(userData.clanId)) {
            const clanDoc = await transaction.get(db.collection("clans").doc(userData.clanId));
            if (clanDoc.exists) {
                const cData = clanDoc.data() || {};
                clanBuffs = computeClanBuffMultipliers(cData.activeBuffs, nowMs, Number(cData.level) || 1);
            }
        }

        // Rate limit: 20s minimum cooldown + max 30 PvE resolves / hour
        const lastResolveMs = userData.lastPvEResolveAt?.toMillis
            ? userData.lastPvEResolveAt.toMillis()
            : Number(userData.lastPvEResolveAt || 0);
        if (!canResolvePvEWithCooldown(lastResolveMs, nowMs)) {
            throw new functions.https.HttpsError("resource-exhausted", "Please wait a moment before resolving another PvE battle.");
        }
        const windowStart = userData.pveResolveWindowStart?.toMillis
            ? userData.pveResolveWindowStart.toMillis()
            : Number(userData.pveResolveWindowStart || 0);
        let resolveCount = userData.pveResolveCount || 0;
        if (!windowStart || nowMs - windowStart > 60 * 60 * 1000) {
            resolveCount = 0;
        }
        if (resolveCount >= 30) {
            throw new functions.https.HttpsError("resource-exhausted", "PvE resolve rate limit reached.");
        }

        const selectedClass = String(userData.selectedClass);
        const requestedExerciseClass = typeof payload.exerciseClass === "string"
            ? payload.exerciseClass
            : (typeof sessionData.exerciseClass === "string" ? sessionData.exerciseClass : "");
        const targetClass = isFitRPGClass(requestedExerciseClass) ? requestedExerciseClass : selectedClass;
        const bonuses = computeConstellationBonuses(selectedClass, userData.unlockedConstellationIds);

        const updates: any = {
            pveResolveCount: resolveCount + 1,
            pveResolveWindowStart: resolveCount === 0
                ? admin.firestore.Timestamp.now()
                : (userData.pveResolveWindowStart || admin.firestore.Timestamp.now()),
            lastPvEResolveAt: admin.firestore.Timestamp.now(),
        };

        let progressions = { ...(userData.progressions || {}) };
        
        if (won) {
            finalXp = Math.round(bossXp * clanBuffs.xpMultiplier * (1 + bonuses.xpBonus));
            finalGold = Math.round(bossGold * clanBuffs.goldMultiplier * (1 + bonuses.goldBonus));
            
            const { updates: progUpdates } = applyXpToProgression(
                progressions,
                selectedClass,
                finalXp,
                userData
            );
            Object.assign(updates, progUpdates, streakFieldsForUser(userData, nowMs));
            progressions = progUpdates.progressions || progressions;
            
            if (Math.random() <= bossLootChance) {
                const roll = Math.random();
                let rarityFilter = "_com_";
                if (roll > 0.6 && roll <= 0.85) rarityFilter = "_rar_";
                else if (roll > 0.85 && roll <= 0.95) rarityFilter = "_epi_";
                else if (roll > 0.95 && roll <= 0.99) rarityFilter = "_leg_";
                else if (roll > 0.99) rarityFilter = "_myt_";
                
                const ownedIds = [...(userData.ownedEquipmentIds || [])];
                droppedItemId = pickUnownedLootDrop(PVE_LOOT_POOL, rarityFilter, ownedIds, Math.random, selectedClass);
                if (droppedItemId) {
                    ownedIds.push(droppedItemId);
                    updates.ownedEquipmentIds = ownedIds;
                } else {
                    duplicateBonusGold = computeDuplicateLootBonusGold(finalGold);
                    finalGold += duplicateBonusGold;
                }
            }
            updates.gold = admin.firestore.FieldValue.increment(finalGold);
        }

        if (safeReps > 0) {
            const classProg = { ...(progressions[targetClass] || { level: 1, xp: 0, totalReps: 0, storyStage: 1 }) };
            classProg.totalReps = Math.max(0, Math.floor(Number(classProg.totalReps) || 0)) + safeReps;
            progressions[targetClass] = classProg;
            updates.progressions = progressions;
            const statKey = statFieldKeyForClass(targetClass);
            if (statKey) {
                updates[statKey] = admin.firestore.FieldValue.increment(safeReps);
            }
        }

        transaction.update(sessionRef, {
            settled: true,
            settledAt: admin.firestore.Timestamp.now(),
            won,
        });
        transaction.update(userRef, updates);
    });
    
    return {
        success: true,
        droppedItemId: droppedItemId,
        duplicateBonusGold: won ? duplicateBonusGold : 0,
        won,
        xp: won ? finalXp : 0,
        gold: won ? finalGold : 0,
        creditedReps: safeReps,
    };
});

// -------------------------------------------------------------------
// 10b. HTTP Callable: Resolve PvP Battle (server-authoritative rewards)
// -------------------------------------------------------------------
export const resolvePvPBattle = fitRpgOnCall(async (data, context) => {
    if (!context.auth) throw new functions.https.HttpsError("unauthenticated", "Auth required.");

    const uid = context.auth.uid;
    const battleId = assertValidDocId(data?.battleId, "battleId");

    const battleRef = db.collection("battles").doc(battleId);
    const userRef = db.collection("users").doc(uid);

    const result = await db.runTransaction(async (transaction) => {
        const battleDoc = await transaction.get(battleRef);
        const userDoc = await transaction.get(userRef);
        if (!battleDoc.exists) throw new functions.https.HttpsError("not-found", "Battle not found.");
        if (!userDoc.exists) throw new functions.https.HttpsError("not-found", "User not found.");

        const battle = battleDoc.data()!;
        const userData = userDoc.data()!;
        if (!isFitRPGClass(userData.selectedClass)) {
            throw new functions.https.HttpsError("failed-precondition", "Create a hero first.");
        }

        if (!isBattleParticipant(battle, uid)) {
            throw new functions.https.HttpsError("permission-denied", "Not a battle participant.");
        }

        // Clan War battles settle exclusively via recordClanWarAttack (prevents double rewards).
        if (isClanWarBattleType(battle.type)) {
            throw new functions.https.HttpsError(
                "failed-precondition",
                "Use recordClanWarAttack to settle Clan War battles."
            );
        }

        // Ranked settle requires a CF matchmaking/duel/bot stamp (blocks client-forged battles).
        if (battle.createdByServer !== true) {
            throw new functions.https.HttpsError(
                "failed-precondition",
                "Battle is not server-stamped; ranked rewards unavailable."
            );
        }

        const settled = battle.rewardsSettled || {};
        if (settled[uid]) {
            if (settled[uid] === "early_surrender") {
                return {
                    alreadySettled: true,
                    earlySurrender: true,
                    outcome: "early_surrender",
                    xp: 0,
                    gold: 0,
                    trophiesDelta: 0,
                    rewards: { xp: 0, gold: 0, trophies: 0 },
                    winnerId: battle.winnerId || "draw",
                };
            }
            return { alreadySettled: true, outcome: settled[uid] };
        }

        // Symmetrical early surrender: once flagged by the first settler, ALL participants settle
        // with 0 rewards/trophies regardless of how many seconds later they settle.
        if (battle.earlySurrender === true) {
            const lockedWinnerId = resolveLockedPvpWinnerId(battle, settled);
            settled[uid] = "early_surrender";
            transaction.update(battleRef, {
                status: "Finished",
                winnerId: lockedWinnerId,
                earlySurrender: true,
                rewardsSettled: settled,
                participantUids: battle.participantUids
                    || participantUidsFromTeams(battle.localTeam, battle.opponentTeam),
            });
            return {
                alreadySettled: false,
                earlySurrender: true,
                outcome: "draw",
                xp: 0,
                gold: 0,
                trophiesDelta: 0,
                rewards: { xp: 0, gold: 0, trophies: 0 },
                winnerId: lockedWinnerId,
            };
        }

        const nowMs = Date.now();
        const winStart = userData.pvpResolveWindowStart?.toMillis
            ? userData.pvpResolveWindowStart.toMillis()
            : Number(userData.pvpResolveWindowStart || 0);
        const sameWindow = nowMs - winStart < 3600_000;
        const usedThisHour = sameWindow ? Math.floor(Number(userData.pvpResolveCount) || 0) : 0;
        if (usedThisHour >= 30) {
            throw new functions.https.HttpsError("resource-exhausted", "PvP hourly settlement limit reached.");
        }

        const createdAtMs = battle.createdAt?.toMillis ? battle.createdAt.toMillis() : null;
        if (
            !canSettlePvPBattle(
                {
                    status: battle.status,
                    localTeam: battle.localTeam,
                    opponentTeam: battle.opponentTeam,
                    surrenderedBy: battle.surrenderedBy,
                    createdAtMs,
                },
                nowMs
            )
        ) {
            throw new functions.https.HttpsError("failed-precondition", "Battle not completed yet.");
        }

        // Anti-win-trade early surrender guard (< 15s OR < 3 total strikes -> 0 rewards/trophies)
        if (
            isEarlyWinTradeSurrender(
                {
                    earlySurrender: battle.earlySurrender,
                    surrenderedBy: battle.surrenderedBy,
                    createdAtMs,
                    strikeCounts: battle.strikeCounts,
                    localTeam: battle.localTeam,
                    opponentTeam: battle.opponentTeam,
                },
                nowMs
            )
        ) {
            const earlyWinnerId = resolveLockedPvpWinnerId(battle, settled);
            settled[uid] = "early_surrender";
            transaction.update(battleRef, {
                status: "Finished",
                winnerId: earlyWinnerId,
                earlySurrender: true,
                rewardsSettled: settled,
                participantUids: battle.participantUids
                    || participantUidsFromTeams(battle.localTeam, battle.opponentTeam),
            });
            return {
                alreadySettled: false,
                earlySurrender: true,
                outcome: "draw",
                xp: 0,
                gold: 0,
                trophiesDelta: 0,
                rewards: { xp: 0, gold: 0, trophies: 0 },
                winnerId: earlyWinnerId,
            };
        }

        // Deterministic catch-up for missed bot ticks on first settlement (blocks bot-suppression 100%-win exploit)
        let finalLocalTeam = Array.isArray(battle.localTeam) ? battle.localTeam : [];
        let finalOpponentTeam = Array.isArray(battle.opponentTeam) ? battle.opponentTeam : [];
        const battleSettlePatch: Record<string, any> = {};
        if (Object.keys(settled).length === 0) {
            const lastBotTickAtMs = battle.lastBotTickAt?.toMillis
                ? battle.lastBotTickAt.toMillis()
                : Number(battle.lastBotTickAt || 0);
            const sim = simulateMissedBotTicks({
                localTeam: finalLocalTeam,
                opponentTeam: finalOpponentTeam,
                surrenderedBy: battle.surrenderedBy,
                lastBotTickAtMs,
                createdAtMs,
                nowMs,
                damage: botTickDamage(resolveActiveClassLevel(userData)),
                seed: battleId,
            });
            if (sim.ticksApplied > 0) {
                finalLocalTeam = sim.localTeam;
                finalOpponentTeam = sim.opponentTeam;
                const tickTs = admin.firestore.Timestamp.fromMillis(sim.lastTickAtMs || nowMs);
                let nextLog = Array.isArray(battle.combatLog) ? battle.combatLog : [];
                for (const ev of sim.events) {
                    nextLog = appendCombatLog(nextLog, { ...ev, timestamp: tickTs });
                }
                battleSettlePatch.localTeam = finalLocalTeam;
                battleSettlePatch.opponentTeam = finalOpponentTeam;
                battleSettlePatch.combatLog = nextLog;
                battleSettlePatch.lastBotTickAt = tickTs;
            }
        }

        // Lock winnerId on first settlement so post-finish surrender writes cannot flip the winner
        const winnerId = resolveLockedPvpWinnerId(
            {
                ...battle,
                localTeam: finalLocalTeam,
                opponentTeam: finalOpponentTeam,
            },
            settled
        );

        const outcome = pvpOutcomeForPlayer(
            winnerId,
            uid,
            teamPlayerIds(finalLocalTeam),
            teamPlayerIds(finalOpponentTeam)
        );
        const isFriendDuel = battle.isFriendDuel === true || battleId.startsWith("fduel_");
        const baseRewards = rewardsForPvpOutcome(outcome, { isFriendDuel });
        const selectedClass = userData.selectedClass || "Archer";
        const bonuses = computeConstellationBonuses(selectedClass, userData.unlockedConstellationIds);
        const rewards = {
            xp: Math.round(baseRewards.xp * (1 + bonuses.xpBonus)),
            gold: Math.round(baseRewards.gold * (1 + bonuses.goldBonus)),
            trophies: baseRewards.trophies,
        };
        const { updates: progUpdates } = applyXpToProgression(
            userData.progressions || {},
            selectedClass,
            rewards.xp,
            userData
        );

        const trophies = { ...(userData.classTrophies || {}) };
        trophies[selectedClass] = Math.max(0, (trophies[selectedClass] || 0) + rewards.trophies);

        const userUpdates: any = {
            ...progUpdates,
            ...streakFieldsForUser(userData, nowMs),
            gold: admin.firestore.FieldValue.increment(rewards.gold),
            classTrophies: trophies,
            pvpTrophies: trophies[selectedClass] || 0,
            pvpResolveCount: usedThisHour + 1,
            pvpResolveWindowStart: sameWindow && userData.pvpResolveWindowStart
                ? userData.pvpResolveWindowStart
                : admin.firestore.Timestamp.now(),
        };
        if (outcome === "win" && !isFriendDuel) {
            userUpdates.pvpWins = admin.firestore.FieldValue.increment(1);
        }

        settled[uid] = outcome;
        transaction.update(battleRef, {
            ...battleSettlePatch,
            status: "Finished",
            winnerId,
            rewardsSettled: settled,
            participantUids: battle.participantUids
                || participantUidsFromTeams(finalLocalTeam, finalOpponentTeam),
        });
        transaction.update(userRef, userUpdates);

        return { alreadySettled: false, outcome, rewards, winnerId };
    });

    return { success: true, ...result };
});

// -------------------------------------------------------------------
// 10b2. HTTP Callable: Adjust energy (spend / refund / regen) — CF-only increases
// -------------------------------------------------------------------
const ENERGY_REGEN_INTERVAL_SEC = 5 * 60; // match client: 1 energy / 5 min

export const adjustEnergy = fitRpgOnCall(async (data, context) => {
    if (!context.auth) throw new functions.https.HttpsError("unauthenticated", "Auth required.");
    const uid = context.auth.uid;
    const payload = data || {};
    const op = String(payload.op || "");
    if (!["spend", "refund", "regen", "train"].includes(op)) {
        throw new functions.https.HttpsError("invalid-argument", "op must be spend|refund|regen|train.");
    }
    const amount = Math.floor(Number(payload.amount) || 0);
    if ((op === "spend" || op === "refund") && amount <= 0) {
        throw new functions.https.HttpsError("invalid-argument", "amount required.");
    }

    const userRef = db.collection("users").doc(uid);
    const result = await db.runTransaction(async (transaction) => {
        const userDoc = await transaction.get(userRef);
        if (!userDoc.exists) throw new functions.https.HttpsError("not-found", "User not found.");
        const userData = userDoc.data()!;
        if (!isFitRPGClass(userData.selectedClass)) {
            throw new functions.https.HttpsError("failed-precondition", "Create a hero first.");
        }
        const maxEnergy = Number(userData.maxEnergy) || 100;
        let energy = Number(userData.energy);
        if (!Number.isFinite(energy)) energy = maxEnergy;

        const now = admin.firestore.Timestamp.now();
        const nowMs = now.toMillis();
        const lastMs = userData.lastEnergyRegenAt?.toMillis
            ? userData.lastEnergyRegenAt.toMillis()
            : Number(userData.lastEnergyRegenAt || 0);

        // Always apply pending regen first. Preserve fractional interval on pure regen;
        // spend/refund/train snap the clock to `now` after the action.
        const regen = computePassiveRegen({
            energy,
            maxEnergy,
            lastRegenAtMs: lastMs,
            nowMs,
            intervalMs: ENERGY_REGEN_INTERVAL_SEC * 1000,
        });
        energy = regen.energy;
        const regenPoints = regen.points;

        const updates: any = {
            energy,
            lastEnergyRegenAt: admin.firestore.Timestamp.fromMillis(regen.nextRegenAtMs),
        };
        let chargeIdOut: string | undefined;
        let trainAwarded = 0;

        if (op === "spend") {
            if (energy < amount) {
                throw new functions.https.HttpsError("failed-precondition", "Not enough energy.");
            }
            energy -= amount;
            const chargeId = String(payload.chargeId || randomUUID()).slice(0, 64);
            if (!chargeId) {
                throw new functions.https.HttpsError("invalid-argument", "chargeId required.");
            }
            updates.energy = energy;
            updates.lastEnergyRegenAt = now;
            updates.pendingEnergyCharges = registerEnergySpend(
                userData.pendingEnergyCharges,
                chargeId,
                amount,
                nowMs
            );
            chargeIdOut = chargeId;
        } else if (op === "refund") {
            const chargeId = String(payload.chargeId || "");
            if (!chargeId) {
                throw new functions.https.HttpsError("invalid-argument", "chargeId required for refund.");
            }
            const consumed = consumeEnergyChargeForRefund(
                userData.pendingEnergyCharges,
                chargeId,
                amount,
                nowMs
            );
            if (!consumed.ok) {
                throw new functions.https.HttpsError(
                    "failed-precondition",
                    `Refund rejected (${consumed.reason}).`
                );
            }
            energy = Math.min(maxEnergy, energy + consumed.refundAmount);
            updates.energy = energy;
            updates.lastEnergyRegenAt = now;
            updates.pendingEnergyCharges = consumed.remaining;
        } else if (op === "train") {
            // Camera free-train session complete → +5 energy, max +40/day (UTC).
            // Health Sync must NOT use this op.
            const todayKey = utcDayKey(nowMs);
            const grant = computeTrainEnergyGrant({
                requested: amount > 0 ? amount : TRAIN_ENERGY_PER_SESSION,
                awardedToday: userData.trainEnergyAwardedToday,
                dayKey: userData.lastTrainEnergyDay,
                todayKey,
            });
            const room = Math.max(0, maxEnergy - energy);
            trainAwarded = Math.min(grant.awarded, room);
            const sameDay = String(userData.lastTrainEnergyDay || "") === todayKey;
            const used = sameDay ? Math.max(0, Math.floor(Number(userData.trainEnergyAwardedToday) || 0)) : 0;
            energy = Math.min(maxEnergy, energy + trainAwarded);
            updates.energy = energy;
            updates.lastEnergyRegenAt = now;
            updates.lastTrainEnergyDay = todayKey;
            // Only count energy actually granted (full bar does not burn daily budget).
            updates.trainEnergyAwardedToday = used + trainAwarded;
        }
        // regen: energy / lastEnergyRegenAt already set above (remainder preserved)

        transaction.update(userRef, updates);
        return { energy, maxEnergy, chargeId: chargeIdOut, trainAwarded, regenPoints };
    });

    return { success: true, ...result };
});

// -------------------------------------------------------------------
// 10c. HTTP Callable: Award capped activity rewards (training / quests / health)
// -------------------------------------------------------------------
export const claimClanBossCycleReward = fitRpgOnCall(async (_data, context) => {
    if (!context.auth) throw new functions.https.HttpsError("unauthenticated", "Auth required.");
    const uid = context.auth.uid;
    const userRef = db.collection("users").doc(uid);

    const result = await db.runTransaction(async (transaction) => {
        const userDoc = await transaction.get(userRef);
        if (!userDoc.exists) throw new functions.https.HttpsError("not-found", "User not found.");
        const userData = userDoc.data()!;
        if (!isFitRPGClass(userData.selectedClass)) {
            throw new functions.https.HttpsError("failed-precondition", "Create a hero first.");
        }
        const clanId = typeof userData.clanId === "string" ? userData.clanId : "";
        if (!clanId || !isValidDocId(clanId)) {
            throw new functions.https.HttpsError("failed-precondition", "not_member");
        }
        const clanRef = db.collection("clans").doc(clanId);
        const clanDoc = await transaction.get(clanRef);
        if (!clanDoc.exists) {
            throw new functions.https.HttpsError("failed-precondition", "not_member");
        }
        const clan = clanDoc.data() || {};
        const members = Array.isArray(clan.members) ? clan.members : [];
        const memberIds = Array.isArray(clan.memberIds) ? clan.memberIds : [];
        const memberEntry = members.find((member: { id?: string }) => member?.id === uid) as
            { repsContributed?: number; joinedAtClanReps?: number } | undefined;
        const isMember = memberIds.includes(uid) || Boolean(memberEntry);

        const nowMs = Date.now();
        const todayKey = utcDayKey(nowMs);
        const budget = readRewardBudget(userData.fitrpgRewardBudget, todayKey);
        const clanClaimedCycles = readClanBossClaimedCycles(
            userData.fitrpgRewardBudget,
            clanId,
            userData.claimedClanBossCycles
        );
        const claim = claimClanBossChest({
            totalReps: clan.totalReps,
            claimedCycles: clanClaimedCycles,
            claimsToday: budget.chestClaims,
            claimDay: budget.day,
            todayKey,
            isMember,
            memberRepsContributed: memberEntry?.repsContributed ?? 0,
            joinedAtClanReps: memberEntry?.joinedAtClanReps,
        });
        if (!claim.ok) {
            const code = claim.reason === "not_member" ? "permission-denied" : "failed-precondition";
            throw new functions.https.HttpsError(code, claim.reason);
        }

        let clanBuffs = { xpMultiplier: 1.0, goldMultiplier: 1.0, warPowerBonus: 0.0 };
        clanBuffs = computeClanBuffMultipliers(clan.activeBuffs, nowMs, Number(clan.level) || 1);
        const xp = Math.round(claim.xp * clanBuffs.xpMultiplier);
        const gold = Math.round(claim.gold * clanBuffs.goldMultiplier);
        const selectedClass = userData.selectedClass || "Archer";
        const { updates: progUpdates } = applyXpToProgression(
            userData.progressions || {},
            selectedClass,
            xp,
            userData
        );
        budget.chestClaims = claim.claimsToday;
        budget.clanBossClaimedByClan = {
            ...(budget.clanBossClaimedByClan || {}),
            [clanId]: claim.claimedCycles,
        };
        transaction.update(userRef, {
            ...progUpdates,
            gold: admin.firestore.FieldValue.increment(gold),
            claimedClanBossCycles: claim.claimedCycles,
            fitrpgRewardBudget: budget,
        });
        return { xp, gold, claimedCycles: claim.claimedCycles };
    });

    return { success: true, ...result };
});

export const awardActivityRewards = fitRpgOnCall(async (data, context) => {
    if (!context.auth) throw new functions.https.HttpsError("unauthenticated", "Auth required.");

    const uid = context.auth.uid;
    const payload = data || {};
    const reason = String(payload.reason || "activity").slice(0, 40).toLowerCase();
    if (!isAllowedActivityReason(reason)) {
        throw new functions.https.HttpsError("invalid-argument", "Activity reason not allowed.");
    }
    // Offline/local PvP must not mint via activity path
    if (reason.includes("pvp") || reason.includes("duel") || reason.includes("arena")) {
        throw new functions.https.HttpsError("invalid-argument", "Use resolvePvPBattle for PvP rewards.");
    }

    const userRef = db.collection("users").doc(uid);
    let storyStageOut: number | undefined;
    let finalXp = 0;
    let finalGold = 0;
    let claimedDayKey: string | undefined;
    let softZero = false;
    let softCapped = false;
    let targetClassOut: string | undefined;
    let creditedRepsOut = 0;
    await db.runTransaction(async (transaction) => {
        const userDoc = await transaction.get(userRef);
        if (!userDoc.exists) throw new functions.https.HttpsError("not-found", "User not found.");
        const userData = userDoc.data()!;
        if (!isFitRPGClass(userData.selectedClass)) {
            throw new functions.https.HttpsError("failed-precondition", "Create a hero first.");
        }
        const nowMs = Date.now();
        const nowUtc = new Date(nowMs);
        const utcMinutesSinceMidnight = nowUtc.getUTCHours() * 60 + nowUtc.getUTCMinutes();
        const selectedClass = String(userData.selectedClass);
        const targetClass = resolveActivityTargetClass(selectedClass, reason, payload.exerciseClass);
        targetClassOut = targetClass;
        const grant = activityRewardFromFacts({
            reason,
            reps: payload.reps,
            exercise: payload.exercise ?? payload.exerciseClass,
            nowMs,
            questId: payload.questId,
            stage: payload.completedStoryStage ?? payload.stage,
            currentStoryStage: userData.progressions?.[selectedClass]?.storyStage ?? 1,
            steps: payload.steps,
            calories: payload.activeCalories ?? payload.calories,
            minutes: payload.workoutMinutes ?? payload.minutes,
            clientXp: payload.xp,
            clientGold: payload.gold,
            todayKey: utcDayKey(nowMs),
            utcMinutesSinceMidnight,
            budget: userData.fitrpgRewardBudget,
        });
        if (!grant.ok && grant.reason === "no_activity") {
            softZero = true;
            return;
        }
        if (!grant.ok) {
            const code = grant.reason === "rep_log_rate_limit"
                ? "resource-exhausted"
                : (grant.reason === "daily_cap" || grant.reason === "wrong_stage"
                    ? "failed-precondition"
                    : "invalid-argument");
            throw new functions.https.HttpsError(code, grant.reason);
        }
        if (grant.capped === true && (reason === "health" || reason === "health_sync")) {
            softCapped = true;
            transaction.update(userRef, {
                lastHealthSyncDate: admin.firestore.Timestamp.now(),
                fitrpgRewardBudget: grant.budget,
                lastActive: admin.firestore.FieldValue.serverTimestamp(),
            });
            return;
        }

        const effectiveTargetClass = grant.targetClass || targetClass;
        targetClassOut = effectiveTargetClass;

        let clanBuffs = { xpMultiplier: 1.0, goldMultiplier: 1.0, warPowerBonus: 0.0 };
        if (reason !== "rep_log" && typeof userData.clanId === "string" && isValidDocId(userData.clanId)) {
            const clanDoc = await transaction.get(db.collection("clans").doc(userData.clanId));
            if (clanDoc.exists) {
                const cData = clanDoc.data() || {};
                clanBuffs = computeClanBuffMultipliers(cData.activeBuffs, nowMs, Number(cData.level) || 1);
            }
        }

        const windowStart = userData.activityRewardWindowStart?.toMillis
            ? userData.activityRewardWindowStart.toMillis()
            : Number(userData.activityRewardWindowStart || 0);
        let count = userData.activityRewardCount || 0;
        if (!windowStart || nowMs - windowStart > 60 * 60 * 1000) {
            count = 0;
        }
        if (count >= ACTIVITY_REWARDS_PER_HOUR) {
            throw new functions.https.HttpsError("resource-exhausted", "Activity reward rate limit reached.");
        }

        const updates: any = {
            activityRewardCount: count + 1,
            activityRewardWindowStart: count === 0
                ? admin.firestore.Timestamp.now()
                : (userData.activityRewardWindowStart || admin.firestore.Timestamp.now()),
            lastActivityRewardReason: reason,
            fitrpgRewardBudget: grant.budget,
        };

        if (grant.questId) {
            const dayKey = utcDayKey(nowMs);
            const claimRes = computeDailyQuestClaim({
                claimedDailyQuests: userData.claimedDailyQuests,
                dayKey,
                questId: grant.questId,
            });
            if (!claimRes.ok) {
                const code = claimRes.reason === "already_claimed" ? "already-exists" : "failed-precondition";
                const msg = claimRes.reason === "quests_incomplete"
                    ? "Complete and claim all 4 daily quests first."
                    : claimRes.reason === "daily_limit"
                    ? "Daily quest claim limit reached."
                    : "Daily quest already claimed today.";
                throw new functions.https.HttpsError(code, msg);
            }
            updates.claimedDailyQuests = claimRes.nextClaimed;
            claimedDayKey = dayKey;
        }
        if (reason === "health" || reason === "health_sync") {
            updates.lastHealthSyncDate = admin.firestore.Timestamp.now();
        }
        if (
            reason === "workout"
            || reason === "free_training"
            || reason === "training"
            || reason === "practice"
            || reason === "health"
            || reason === "health_sync"
            || reason === "story"
        ) {
            Object.assign(updates, streakFieldsForUser(userData, nowMs));
        }

        const bonuses = computeConstellationBonuses(selectedClass, userData.unlockedConstellationIds);
        finalXp = Math.round(grant.xp * clanBuffs.xpMultiplier * (1 + bonuses.xpBonus));
        finalGold = Math.round(grant.gold * clanBuffs.goldMultiplier * (1 + bonuses.goldBonus));

        if (finalGold > 0) {
            updates.gold = admin.firestore.FieldValue.increment(finalGold);
        }
        let progressions = { ...(userData.progressions || {}) };
        if (finalXp > 0) {
            const { updates: progUpdates } = applyXpToProgression(
                progressions,
                effectiveTargetClass,
                finalXp,
                userData
            );
            Object.assign(updates, progUpdates);
            progressions = progUpdates.progressions || progressions;
        }
        if (grant.advanceStoryTo) {
            const classProg = { ...(progressions[selectedClass] || { level: 1, xp: 0, totalReps: 0, storyStage: 1 }) };
            classProg.storyStage = grant.advanceStoryTo;
            progressions[selectedClass] = classProg;
            updates.progressions = progressions;
            storyStageOut = classProg.storyStage;
        }
        const creditedReps = Math.max(0, Math.floor(Number(grant.creditedReps) || 0));
        creditedRepsOut = creditedReps;
        if (creditedReps > 0) {
            const classProg = { ...(progressions[effectiveTargetClass] || { level: 1, xp: 0, totalReps: 0, storyStage: 1 }) };
            classProg.totalReps = Math.max(0, Math.floor(Number(classProg.totalReps) || 0)) + creditedReps;
            progressions[effectiveTargetClass] = classProg;
            updates.progressions = progressions;
            const statKey = statFieldKeyForClass(effectiveTargetClass);
            if (statKey) {
                updates[statKey] = admin.firestore.FieldValue.increment(creditedReps);
            }
        }
        updates.lastActive = admin.firestore.FieldValue.serverTimestamp();
        transaction.update(userRef, updates);
    });

    if (softZero) return { success: true, xp: 0, gold: 0, creditedReps: 0 };
    if (softCapped) return { success: true, xp: 0, gold: 0, capped: true, creditedReps: 0 };
    if (reason === "rep_log") {
        return {
            ok: true,
            success: true,
            xp: 0,
            gold: 0,
            repsLogged: creditedRepsOut,
            creditedReps: creditedRepsOut,
            targetClass: targetClassOut,
        };
    }
    return {
        success: true,
        xp: finalXp,
        gold: finalGold,
        storyStage: storyStageOut,
        claimedDayKey,
        targetClass: targetClassOut,
        creditedReps: creditedRepsOut,
    };
});

// -------------------------------------------------------------------
// 10c2. HTTP Callable: Fetch sanitized public FitRPG profiles (works for anonymous users too)
// -------------------------------------------------------------------
export const getPublicProfiles = fitRpgOnCall(async (data, context) => {
    if (!context.auth) throw new functions.https.HttpsError("unauthenticated", "Auth required.");
    const rawUids: unknown[] = Array.isArray(data?.uids) ? data.uids : [];
    const uids: string[] = Array.from(
        new Set<string>(
            rawUids
                .filter((u): u is string => isValidDocId(u))
                .slice(0, 25)
        )
    );
    if (uids.length === 0) return { profiles: {} };

    const refs = uids.map((id) => db.collection("users").doc(id));
    const snaps = await db.getAll(...refs);
    const profiles: Record<string, Record<string, any>> = {};
    for (const snap of snaps) {
        if (!snap.exists) continue;
        const d = snap.data() || {};
        if (!isFitRPGClass(d.selectedClass)) continue;
        if (d.fitrpgModerationStatus === "hidden") continue;
        profiles[snap.id] = stripUserForPublic({ ...d, id: snap.id }, snap.id);
    }
    return { profiles };
});

// -------------------------------------------------------------------
// 10d. HTTP Callable: FitRPG-scoped account cleanup (NO recursive users/{uid})
// -------------------------------------------------------------------
export const cleanupFitRPGAccount = fitRpgOnCall(async (data, context) => {
    if (!context.auth) throw new functions.https.HttpsError("unauthenticated", "Auth required.");
    const uid = context.auth.uid;
    const userRef = db.collection("users").doc(uid);
    const userDoc = await userRef.get();
    const userData = userDoc.data() || {};

    // Never touch sibling-only ecosystem accounts that have no FitRPG hero data.
    if (userDoc.exists && !hasFitRPGHeroData(userData)) {
        return { success: true, scoped: true, authDeleteSafe: false, authDeletedOnServer: false, skipped: true };
    }

    // Leave clan membership if present (reuses removeClanMember so memberIds & "Leader" stay valid)
    const clanId = userData.clanId;
    if (typeof clanId === "string" && isValidDocId(clanId)) {
        const clanRef = db.collection("clans").doc(clanId);
        await db.runTransaction(async (transaction) => {
            const clanDoc = await transaction.get(clanRef);
            if (!clanDoc.exists) return;
            const clan = clanDoc.data() || {};
            const members = Array.isArray(clan.members) ? clan.members : [];
            const removed = removeClanMember(
                {
                    members,
                    memberIds: Array.isArray(clan.memberIds) ? clan.memberIds : members.map((m: any) => m.id),
                    leaderId: String(clan.leaderId || ""),
                    level: Number(clan.level) || 1,
                    totalReps: Number(clan.totalReps) || 0,
                },
                uid
            );
            if (!removed.ok) return;
            if (removed.empty) {
                transaction.delete(clanRef);
            } else {
                transaction.update(clanRef, {
                    leaderId: removed.leaderId,
                    members: removed.members,
                    memberIds: removed.memberIds,
                });
            }
        });
    }

    // Decide before stripping fields. Shared logins (Food / Workout / Yoga / Wardrobe / Autora) stay.
    const authDeleteSafe = await readAuthDeleteSafe(db, uid);

    const deleteSubcollectionPaginated = async (subName: string) => {
        for (let page = 0; page < 25; page++) {
            const subSnap = await userRef.collection(subName).limit(200).get();
            if (subSnap.empty) break;
            const subBatch = db.batch();
            subSnap.docs.forEach((d) => subBatch.delete(d.ref));
            await subBatch.commit();
            if (subSnap.size < 200) break;
        }
    };

    // Capture friend UIDs before removing user doc so we can scrub stale references from ALL friends' lists.
    const friendUidsToScrub: string[] = Array.isArray(userData.friends)
        ? Array.from(
            new Set(
                userData.friends.filter(
                    (f: unknown): f is string => typeof f === "string" && isValidDocId(f) && f !== uid
                )
            )
        )
        : [];

    // Always remove FitRPG-exclusive subcollections (`notifications`, `fitrpg_blocked`),
    // even on crash-retry when users/{uid} was already deleted.
    // NEVER delete shared `users/{uid}/blocked` (used by WorkoutTracker).
    await deleteSubcollectionPaginated("notifications");
    await deleteSubcollectionPaginated("fitrpg_blocked");

    if (userDoc.exists) {
        if (authDeleteSafe) {
            await userRef.delete();
        } else {
            // Shared ecosystem account: strip FitRPG fields only, preserve sibling data + shared fcmToken + sibling subcollections.
            const deletions: Record<string, admin.firestore.FieldValue> = {};
            for (const key of fitrpgCleanupFieldNames(false)) {
                deletions[key] = admin.firestore.FieldValue.delete();
            }
            deletions["fitrpgDeletedAt"] = admin.firestore.FieldValue.serverTimestamp();
            await userRef.update(deletions);
        }
    }

    // Scrub deleted uid from existing FitRPG friends' `friends` and `friendRequests` arrays (chunked safely).
    if (friendUidsToScrub.length > 0) {
        for (let i = 0; i < friendUidsToScrub.length; i += 200) {
            const chunk = friendUidsToScrub.slice(i, i + 200);
            try {
                const refs = chunk.map((friendUid) => db.collection("users").doc(friendUid));
                const snaps = await db.getAll(...refs);
                const batch = db.batch();
                let updates = 0;
                for (const snap of snaps) {
                    if (!snap.exists || !isFitRPGClass(snap.data()?.selectedClass)) continue;
                    batch.update(snap.ref, {
                        friends: admin.firestore.FieldValue.arrayRemove(uid),
                        friendRequests: admin.firestore.FieldValue.arrayRemove(uid),
                    });
                    updates++;
                }
                if (updates > 0) {
                    await batch.commit();
                }
            } catch (err) {
                console.warn("cleanupFitRPGAccount friend scrub batch failed:", err);
            }
        }
    }

    // Scrub outgoing pending friendRequests referencing this uid across FitRPG users (paginated)
    for (let page = 0; page < 20; page++) {
        try {
            const reqSnap = await db.collection("users").where("friendRequests", "array-contains", uid).limit(100).get();
            if (reqSnap.empty) break;
            const batch = db.batch();
            let updates = 0;
            for (const doc of reqSnap.docs) {
                if (!isFitRPGClass(doc.data()?.selectedClass)) continue;
                batch.update(doc.ref, {
                    friendRequests: admin.firestore.FieldValue.arrayRemove(uid),
                });
                updates++;
            }
            if (updates > 0) {
                await batch.commit();
            }
            if (reqSnap.size < 100 || updates === 0) break;
        } catch (err) {
            console.warn("cleanupFitRPGAccount outgoing friendRequests scrub failed:", err);
            break;
        }
    }

    // Anonymize historical battles where participantUids contains uid so opponent history stays valid without PII
    for (let page = 0; page < 25; page++) {
        try {
            const battlesSnap = await db.collection("battles").where("participantUids", "array-contains", uid).limit(100).get();
            if (battlesSnap.empty) break;
            const batch = db.batch();
            for (const doc of battlesSnap.docs) {
                const anonymized = anonymizeBattleForDeletedUser(doc.data(), uid);
                batch.update(doc.ref, anonymized);
            }
            await batch.commit();
            if (battlesSnap.size < 100) break;
        } catch (err) {
            console.warn("cleanupFitRPGAccount battle anonymization batch failed:", err);
            break;
        }
    }

    // Cancel all open matchmaking tickets owned by user (paginated)
    for (let page = 0; page < 20; page++) {
        const tickets = await db.collection("matchmaking").where("uid", "==", uid).limit(100).get();
        if (tickets.empty) break;
        const batch = db.batch();
        tickets.docs.forEach((d) => batch.delete(d.ref));
        await batch.commit();
        if (tickets.size < 100) break;
    }

    // Scrub matchmaking tickets where pendingInvites contains uid (paginated)
    for (let page = 0; page < 20; page++) {
        try {
            const inviteTickets = await db.collection("matchmaking").where("pendingInvites", "array-contains", uid).limit(100).get();
            if (inviteTickets.empty) break;
            const batch = db.batch();
            inviteTickets.docs.forEach((d) =>
                batch.update(d.ref, { pendingInvites: admin.firestore.FieldValue.arrayRemove(uid) })
            );
            await batch.commit();
            if (inviteTickets.size < 100) break;
        } catch (err) {
            console.warn("cleanupFitRPGAccount matchmaking pendingInvites scrub failed:", err);
            break;
        }
    }

    // Remove targeted friend-duel matchmaking tickets where targetUid == uid (paginated)
    for (let page = 0; page < 20; page++) {
        try {
            const targetedTickets = await db.collection("matchmaking").where("targetUid", "==", uid).limit(100).get();
            if (targetedTickets.empty) break;
            const batch = db.batch();
            targetedTickets.docs.forEach((d) => batch.delete(d.ref));
            await batch.commit();
            if (targetedTickets.size < 100) break;
        } catch (err) {
            console.warn("cleanupFitRPGAccount matchmaking targetUid scrub failed:", err);
            break;
        }
    }

    // Clean up FitRPG PvE sessions owned by user (paginated)
    for (let page = 0; page < 20; page++) {
        const sessions = await db.collection("pve_sessions").where("uid", "==", uid).limit(100).get();
        if (sessions.empty) break;
        const batch = db.batch();
        sessions.docs.forEach((d) => batch.delete(d.ref));
        await batch.commit();
        if (sessions.size < 100) break;
    }

    // Remove user's world boss attacker record and topAttackers.<uid> entry (best effort)
    try {
        await db.collection("world_bosses").doc("current").collection("attackers").doc(uid).delete();
    } catch (err) {
        console.warn("cleanupFitRPGAccount world boss attacker cleanup failed:", err);
    }
    if (isValidDocId(uid)) {
        try {
            const wbRef = db.collection("world_bosses").doc("current");
            const wbSnap = await wbRef.get();
            if (wbSnap.exists) {
                const top = wbSnap.data()?.topAttackers;
                if (top && typeof top === "object" && Object.prototype.hasOwnProperty.call(top, uid)) {
                    await wbRef.update({
                        [`topAttackers.${uid}`]: admin.firestore.FieldValue.delete(),
                    });
                }
            }
        } catch (err) {
            console.warn("cleanupFitRPGAccount world boss topAttackers cleanup failed:", err);
        }
    }

    // Delete Firebase Auth atomically on server when this is a solo FitRPG account,
    // unless the client explicitly defers Auth deletion to revoke Sign in with Apple first.
    const deferAuthDelete = data?.deferAuthDelete === true;
    let authDeletedOnServer = false;
    if (shouldDeleteAuthOnServer(authDeleteSafe, deferAuthDelete)) {
        try {
            await getAuth().deleteUser(uid);
            authDeletedOnServer = true;
        } catch (err: any) {
            if (err?.code === "auth/user-not-found") {
                authDeletedOnServer = true;
            } else {
                console.warn("cleanupFitRPGAccount server auth.deleteUser failed:", err);
            }
        }
    }

    return { success: true, scoped: true, authDeleteSafe, authDeletedOnServer };
});

// -------------------------------------------------------------------
// 12. Firestore Trigger: On Matchmaking Ticket Created
// -------------------------------------------------------------------
export const onMatchmakingTicketCreated = functions.firestore
    .document('matchmaking/{ticketId}')
    .onCreate(async (snap, _context) => {
        const ticket = snap.data() || {};
        const isFriendDuel = ticket.status === "waitingForFriend"
            && isValidDocId(ticket.targetUid)
            && isValidDocId(ticket.uid);
        const isClanTeamSearch = (ticket.teamType === "3v3 Team Battle" || ticket.teamType === "team3v3")
            && ticket.status === "searchingTeammates"
            && isValidDocId(ticket.uid)
            && !ticket.battleId;
        if (!isFriendDuel && !isClanTeamSearch) {
            return null;
        }

        // Per-creator 60s server-only cooldown (blocks create/delete ticket spam & clan read amplification)
        const cooldownRef = db.collection("fitrpg_rate_limits").doc(`mm_push_${ticket.uid}`);
        const nowMs = Date.now();
        const cooldownAllowed = await db.runTransaction(async (tx) => {
            const cdDoc = await tx.get(cooldownRef);
            const lastMs = cdDoc.exists ? cdDoc.data()?.lastMatchmakingPushAtMs : null;
            if (!isMatchmakingPushAllowed(lastMs, nowMs)) {
                return false;
            }
            tx.set(cooldownRef, {
                lastMatchmakingPushAtMs: nowMs,
                updatedAt: admin.firestore.FieldValue.serverTimestamp(),
            }, { merge: true });
            return true;
        });
        if (!cooldownAllowed) {
            return null;
        }

        if (isFriendDuel) {
            const targetRef = db.collection("users").doc(ticket.targetUid);
            const senderRef = db.collection("users").doc(ticket.uid);
            const [senderDoc, targetDoc, targetBlockedFitRpg, targetBlockedLegacy] = await Promise.all([
                senderRef.get(),
                targetRef.get(),
                targetRef.collection("fitrpg_blocked").doc(ticket.uid).get(),
                targetRef.collection("blocked").doc(ticket.uid).get(),
            ]);
            const senderData = senderDoc.data() || {};
            const targetData = targetDoc.data() || {};
            // Never push-spam non-FitRPG sibling app users, non-friends, or users who blocked the sender
            if (!senderDoc.exists || !isFitRPGClass(senderData.selectedClass)) {
                return null;
            }
            if (!targetDoc.exists || !isFitRPGClass(targetData.selectedClass)) {
                return null;
            }
            const targetFriends: unknown[] = Array.isArray(targetData.friends) ? targetData.friends : [];
            const senderFriends: unknown[] = Array.isArray(senderData.friends) ? senderData.friends : [];
            if (!targetFriends.includes(ticket.uid) && !senderFriends.includes(ticket.targetUid)) {
                return null;
            }
            if (targetBlockedFitRpg.exists || targetBlockedLegacy.exists) {
                return null;
            }
            const senderName = senderData.username || senderData.name || "A friend";
            
            await Promise.all([
                writeInAppNotification(ticket.targetUid, {
                    title: "Duel Challenge! ⚔️",
                    message: `${senderName} challenged you to a 1v1 duel! Tap to accept.`,
                    type: "DUEL",
                    actionData: { type: "duel", ticketId: snap.id, senderUid: String(ticket.uid) },
                }),
                sendPushNotification(
                    ticket.targetUid,
                    "Duel Request! ⚔️",
                    `${senderName} challenged you to a duel! Open the app to accept.`,
                    { type: "duel", ticketId: snap.id, senderUid: String(ticket.uid) }
                ),
            ]);
        } else if (isClanTeamSearch) {
            const senderDoc = await db.collection("users").doc(ticket.uid).get();
            const userData = senderDoc.data();
            if (!userData || !isFitRPGClass(userData.selectedClass)) return null;
            const senderName = userData.username || userData.name || "A clanmate";
            
            if (isValidDocId(userData.clanId)) {
                const clanDoc = await db.collection("clans").doc(userData.clanId).get();
                if (clanDoc.exists) {
                    const clan = clanDoc.data();
                    if (clan && Array.isArray(clan.members)) {
                        const pushItems = clan.members
                            .filter((member: any) => member?.id && member.id !== ticket.uid)
                            .map((member: any) => ({
                                uid: String(member.id),
                                title: "3v3 Team Up! 🛡️",
                                body: `${senderName} is looking for teammates for 3v3 Arena!`,
                                data: { type: "arena", ticketId: snap.id },
                            }));
                        await sendPushBatch(pushItems);
                    }
                }
            }
        }
        return null;
    });

// -------------------------------------------------------------------
// 12b. Firestore Trigger: On FitRPG UGC Report Created (24h SLA Alert)
// -------------------------------------------------------------------
export const onFitRPGReportCreated = functions.firestore
    .document("fitrpg_reports/{reportId}")
    .onCreate(async (snap, context) => {
        const reportId = String(context.params.reportId || snap.id || "");
        const alertPayload = buildModerationAlertPayload(reportId, snap.data() || {});
        functions.logger.error("[FITRPG_MODERATION_ALERT_24H_SLA]", alertPayload);
        return null;
    });

// -------------------------------------------------------------------
// 13. HTTP Callable: Fill Teammates With Bots
// -------------------------------------------------------------------
export const fillTeammatesWithBots = fitRpgOnCall(async (data, context) => {
    if (!context.auth) throw new functions.https.HttpsError("unauthenticated", "Auth required.");
    
    const uid = context.auth.uid;
    const ticketId = assertValidDocId(data?.ticketId, "ticketId");

    const ref = db.collection("matchmaking").doc(ticketId);
    
    let updated = false;
    await db.runTransaction(async (transaction) => {
        const doc = await transaction.get(ref);
        if (!doc.exists) return;
        
        const ticket = doc.data();
        if (!ticket) return;
        if (ticket.uid !== uid) return;
        if (ticket.status !== "searchingTeammates") return;
        const lobbyBattleId = isValidDocId(ticket.battleId) ? ticket.battleId : null;

        let validLobbyBattleRef: admin.firestore.DocumentReference | null = null;
        if (lobbyBattleId) {
            const bRef = db.collection("battles").doc(lobbyBattleId);
            const bDoc = await transaction.get(bRef);
            if (bDoc.exists) {
                const bData = bDoc.data() || {};
                if (
                    bData.createdByServer !== true
                    && bData.status === "Searching..."
                    && isBattleParticipant(bData, uid)
                ) {
                    validLobbyBattleRef = bRef;
                }
            }
        }
        
        const team = Array.isArray(ticket.team) ? [...ticket.team] : [];
        const allyNames = ["Life Binder", "Rune Companion", "Keen Scout"];
        const allyAvatars = ["avatar_healer", "avatar_mage", "avatar_archer"];
        const botHp = computeServerBotHealth(ticket.playerLevel);
        
        let botIdx = 0;
        while (team.length < 3) {
            const botClass = team.length === 1 ? "Healer" : "Mage";
            const avatar = allyAvatars[botIdx % allyAvatars.length];
            team.push({
                id: `bot_${admin.firestore.Timestamp.now().toMillis()}_${botIdx}`,
                name: allyNames[botIdx % allyNames.length] || "Dawn Sentinel",
                characterClass: botClass,
                health: botHp,
                maxHealth: botHp,
                avatarName: avatar,
                reps: 0,
                isBot: true
            });
            botIdx++;
        }
        
        transaction.update(ref, {
            team: team,
            status: "searchingOpponent"
        });

        if (validLobbyBattleRef) {
            transaction.update(validLobbyBattleRef, {
                localTeam: team,
                status: "Searching..."
            });
        }
        updated = true;
    });

    if (!updated) {
        throw new functions.https.HttpsError("permission-denied", "Not ticket host or invalid ticket state.");
    }
    
    return { success: true };
});


// -------------------------------------------------------------------
// 14. HTTP Callable: Trigger Opponent Bot Fallback
// -------------------------------------------------------------------

export const triggerOpponentBotFallback = fitRpgOnCall(async (data, context) => {
    if (!context.auth) throw new functions.https.HttpsError("unauthenticated", "Auth required.");
    
    const uid = context.auth.uid;
    const ticketId = assertValidDocId(data?.ticketId, "ticketId");
    const type = typeof data?.type === "string" ? data.type : "duel1v1";

    const ref = db.collection("matchmaking").doc(ticketId);
    const userRef = db.collection("users").doc(uid);
    const BOT_FALLBACK_MIN_WAIT_MS = 8_000;
    const PVP_MATCH_ENERGY_COST = 10;
    
    let finalBattleId = "";
    const finalBattleData = await db.runTransaction(async (transaction) => {
        const [doc, userSnap] = await Promise.all([
            transaction.get(ref),
            transaction.get(userRef),
        ]);
        if (!doc.exists) return;
        
        const ticket = doc.data();
        if (!ticket || ticket.uid !== uid) return;
        if (!ticket || ticket.status !== "searchingOpponent") return;

        const nowMs = Date.now();
        const ticketCreatedMs = ticket.createdAt?.toMillis ? ticket.createdAt.toMillis() : null;
        if (ticketCreatedMs !== null && nowMs - ticketCreatedMs < BOT_FALLBACK_MIN_WAIT_MS) {
            throw new functions.https.HttpsError("failed-precondition", "Still searching for human opponents.");
        }

        // Enforce 10 energy spend with passive regen + lastEnergyRegenAt reset (no free post-match refund).
        const userData = userSnap.exists ? (userSnap.data() || {}) : {};
        const energyCheck = consumeOrDeductMatchEnergy(userData, PVP_MATCH_ENERGY_COST, nowMs);
        if (!energyCheck.ok) {
            throw new functions.https.HttpsError("failed-precondition", "Not enough energy (need 10).");
        }
        const userEnergyUpdate: Record<string, any> | null = energyCheck.updates;
        
        let battleId = isValidDocId(ticket.battleId) ? ticket.battleId : randomUUID();
        let battleRef = db.collection("battles").doc(battleId);
        const existingBattle = await transaction.get(battleRef);
        if (existingBattle.exists) {
            const existingData = existingBattle.data() || {};
            const target = resolveBotFallbackBattleTarget(existingData, uid);
            if (!target.reuseExisting) {
                battleId = randomUUID();
                battleRef = db.collection("battles").doc(battleId);
            }
        }
        finalBattleId = battleId;

        const isTeam3v3 = type === "3v3 Team Battle" || type === "team3v3"
            || ticket.teamType === "3v3 Team Battle" || ticket.teamType === "team3v3";
        const canonicalBattleType = normalizePvpBattleType(isTeam3v3);
        const teammateUserDocs = new Map<string, Record<string, any>>();
        const localTeam = await sanitizeTeamInTransaction(
            transaction,
            ticket.team || [],
            uid,
            canonicalBattleType,
            teammateUserDocs
        );

        const teammateEnergyUpdates: Array<{ ref: admin.firestore.DocumentReference; updates: Record<string, any> }> = [];
        if (isTeam3v3) {
            for (const member of localTeam) {
                if (!member?.id || member.isBot || member.id.startsWith("bot_") || member.id === uid) continue;
                const mData = teammateUserDocs.get(member.id);
                if (!mData) continue;
                const check = consumeOrDeductMatchEnergy(mData, PVP_MATCH_ENERGY_COST, nowMs);
                if (!check.ok) {
                    throw new functions.https.HttpsError("failed-precondition", "A teammate does not have enough energy (need 10).");
                }
                teammateEnergyUpdates.push({ ref: db.collection("users").doc(member.id), updates: check.updates });
            }
        }

        const opponentTeam: any[] = [];
        const activeHostLevel = resolveActiveClassLevel(userData);
        const hostHp = localTeam.length > 0
            ? Number(localTeam[0].maxHealth || computeServerBotHealth(activeHostLevel, computeEffectiveCombatPower(userData)))
            : computeServerBotHealth(activeHostLevel, computeEffectiveCombatPower(userData));
        if (isTeam3v3) {
            const bots = [
                { name: "Shadow Warrior", cls: "Swordsman", avatar: "avatar_knight" },
                { name: "Frost Hexer", cls: "Mage", avatar: "avatar_mage" },
                { name: "Silent Arrow", cls: "Archer", avatar: "avatar_archer" },
            ];
            for (let i = 0; i < 3; i++) {
                const health = Math.min(3500, hostHp + (i * 15));
                opponentTeam.push({
                    id: `bot_${admin.firestore.Timestamp.now().toMillis()}_${i}`,
                    name: bots[i].name,
                    characterClass: bots[i].cls,
                    health: health,
                    maxHealth: health,
                    avatarName: bots[i].avatar,
                    reps: 0,
                    isBot: true,
                });
            }
        } else {
            opponentTeam.push({
                id: `bot_${admin.firestore.Timestamp.now().toMillis()}`,
                name: "Shadow Warrior",
                characterClass: "Swordsman",
                health: hostHp,
                maxHealth: hostHp,
                avatarName: "avatar_knight",
                reps: 0,
                isBot: true,
            });
        }
        
        const newBattle = {
            id: battleId,
            type: canonicalBattleType,
            // Must match iOS BattleStatus.active rawValue ("Active Combat")
            status: "Active Combat",
            localTeam,
            opponentTeam: opponentTeam,
            participantUids: participantUidsFromTeams(localTeam, opponentTeam),
            secondsRemaining: 60,
            combatLog: [],
            strikeCounts: {},
            lastStrikeAt: {},
            lastBotTickAt: null,
            createdByServer: true,
        };
        
        transaction.set(battleRef, { ...newBattle, createdAt: admin.firestore.FieldValue.serverTimestamp() });
        if (userEnergyUpdate && userSnap.exists) {
            transaction.update(userRef, userEnergyUpdate);
        }
        for (const item of teammateEnergyUpdates) {
            transaction.update(item.ref, item.updates);
        }
        
        transaction.update(ref, {
            status: "matched",
            battleId: battleId
        });
        
        return { ...newBattle, createdAt: new Date(nowMs).toISOString() };
    });

    if (!finalBattleId || !finalBattleData) {
        throw new functions.https.HttpsError("permission-denied", "Not ticket host or invalid ticket state.");
    }
    
    return { success: true, battleId: finalBattleId, battleData: finalBattleData };
});

// -------------------------------------------------------------------
// 15. HTTP Callable: Get Leaderboards
// -------------------------------------------------------------------
export const getLeaderboards = fitRpgOnCall(async (data, context) => {
    if (!context.auth) {
        throw new functions.https.HttpsError("unauthenticated", "Auth required.");
    }

    const allowedClasses = ["Archer", "Mage", "Swordsman", "Healer"];
    const allowedLeaderboardTypes = new Set(["global", "pvp_1v1", "clans", ...allowedClasses]);
    const rawTypes: unknown[] = Array.isArray(data?.types) ? data.types : ["global", "pvp_1v1"];
    const requestedTypes: string[] = Array.from(
        new Set(
            rawTypes
                .filter((t): t is string => typeof t === "string" && allowedLeaderboardTypes.has(t))
        )
    ).slice(0, 8);
    const result: Record<string, any[]> = {};

    const isVisiblePlayer = (d: FirebaseFirestore.QueryDocumentSnapshot | Record<string, any>) => {
        const raw = typeof (d as any).data === "function" ? (d as any).data() : d;
        return isFitRPGClass(raw?.selectedClass) && raw?.fitrpgModerationStatus !== "hidden";
    };

    // Shared currentLevel + pvpTrophies scans reused across "global", "pvp_1v1", and all 4 class leaderboards.
    // Merging both single-field auto-indexed scans ensures high-trophy low-level players are never truncated from class tabs.
    const needsClassScan = requestedTypes.some((t) => allowedClasses.includes(t));
    const needsGlobalOrClassScan = needsClassScan || requestedTypes.includes("global");
    const needsPvpScan = requestedTypes.includes("pvp_1v1");
    let sharedLevelPlayers: Array<Record<string, any>> = [];
    let sharedTrophyPlayers: Array<Record<string, any>> = [];
    const scanPromises: Array<Promise<void>> = [];

    if (needsGlobalOrClassScan) {
        const levelLimit = needsClassScan ? 200 : 60;
        scanPromises.push(
            db.collection("users")
                .orderBy("currentLevel", "desc")
                .limit(levelLimit)
                .get()
                .then((snap) => {
                    sharedLevelPlayers = snap.docs
                        .map((d) => ({ ...d.data(), id: d.id } as Record<string, any>))
                        .filter(isVisiblePlayer);
                })
                .catch((err) => {
                    console.error("Failed to fetch shared currentLevel leaderboard scan:", err);
                    sharedLevelPlayers = [];
                })
        );
    }

    if (needsGlobalOrClassScan || needsPvpScan) {
        const trophyLimit = needsGlobalOrClassScan ? 200 : 75;
        scanPromises.push(
            db.collection("users")
                .orderBy("pvpTrophies", "desc")
                .limit(trophyLimit)
                .get()
                .then((snap) => {
                    sharedTrophyPlayers = snap.docs
                        .map((d) => ({ ...d.data(), id: d.id } as Record<string, any>))
                        .filter(isVisiblePlayer);
                })
                .catch((err) => {
                    console.error("Failed to fetch shared pvpTrophies leaderboard scan:", err);
                    sharedTrophyPlayers = [];
                })
        );
    }

    await Promise.all(scanPromises);
    const sharedMergedPlayers = mergeLeaderboardPlayers(sharedLevelPlayers, sharedTrophyPlayers);

    for (const type of requestedTypes) {
        try {
            if (type === "pvp_1v1") {
                result[type] = sortPvpLeaderboard(sharedTrophyPlayers)
                    .slice(0, 50)
                    .map((p) => stripUserForPublic(p, p.id));
            } else if (type === "global") {
                // Global leaderboard: deterministic sort by max level -> totalReps -> pvpTrophies.
                result[type] = sortGlobalLeaderboard(sharedMergedPlayers)
                    .slice(0, 50)
                    .map((p) => stripUserForPublic(p, p.id));
            } else if (type === "clans") {
                const snap = await db.collection("clans")
                    .orderBy("trophies", "desc")
                    .limit(45)
                    .get();
                const visibleClans = snap.docs
                    .filter((d) => (d.data() || {}).fitrpgModerationStatus !== "hidden")
                    .map((d) => {
                        const raw = d.data() || {};
                        return {
                            id: d.id,
                            name: raw.name || "Clan",
                            description: raw.description || "",
                            emblem: raw.emblem || "shield.fill",
                            trophies: raw.trophies ?? 1000,
                            totalReps: raw.totalReps ?? 0,
                            level: raw.level ?? 1,
                            xp: raw.xp ?? 0,
                            leaderId: raw.leaderId || "",
                            members: (raw.members || []).map((m: any) => ({
                                id: m.id,
                                username: m.username,
                                level: m.level,
                                characterClass: m.characterClass,
                                role: m.role,
                            })),
                        };
                    })
                    .sort((a, b) => {
                        if (b.trophies !== a.trophies) return b.trophies - a.trophies;
                        if (b.level !== a.level) return b.level - a.level;
                        return b.totalReps - a.totalReps;
                    });
                result[type] = visibleClans.slice(0, 30);
            } else if (allowedClasses.includes(type)) {
                // Per-class leaderboard: deterministic sort by classTrophies -> class level -> class reps.
                const filtered = sharedMergedPlayers.filter((p: any) => {
                    const progressions = p.progressions || {};
                    const classProg = progressions[type] || {};
                    const classLevel = classProg.level || 1;
                    const trophies = effectiveClassTrophies(p, type);
                    return classLevel > 1 || trophies > 0 || p.selectedClass === type;
                });

                result[type] = sortClassLeaderboard(filtered, type)
                    .slice(0, 30)
                    .map((p: any) => stripUserForPublic(p, p.id));
            }
        } catch (err) {
            console.error(`Failed to fetch leaderboard type=${type}:`, err);
            result[type] = [];
        }
    }

    return result;
});

// -------------------------------------------------------------------
// P0: clan membership, ranked strikes, and UGC backstop.
// Admin SDK writes. Client updates of clan docs and stamped battle HP are denied in rules.
// -------------------------------------------------------------------
export const createFitRPGHero = fitRpgOnCall(async (data, context) => {
    if (!context.auth) throw new functions.https.HttpsError("unauthenticated", "Auth required.");
    return handleCreateFitRPGHero(db, context.auth.uid, data || {});
});

export const switchFitRPGClass = fitRpgOnCall(async (data, context) => {
    if (!context.auth) throw new functions.https.HttpsError("unauthenticated", "Auth required.");
    return handleSwitchFitRPGClass(db, context.auth.uid, data?.selectedClass);
});

export const updateFitRPGUsername = fitRpgOnCall(async (data, context) => {
    if (!context.auth) throw new functions.https.HttpsError("unauthenticated", "Auth required.");
    return handleUpdateFitRPGUsername(db, context.auth.uid, data?.username);
});

export const submitFitRPGReport = fitRpgOnCall(async (data, context) => {
    if (!context.auth) throw new functions.https.HttpsError("unauthenticated", "Auth required.");
    const isAnonymous = context.auth.token?.firebase?.sign_in_provider === "anonymous";
    return handleSubmitFitRPGReport(db, context.auth.uid, data || {}, { isAnonymous });
});

export const createClan = fitRpgOnCall(async (data, context) => {
    if (!context.auth) throw new functions.https.HttpsError("unauthenticated", "Auth required.");
    return handleCreateClan(db, context.auth.uid, data || {});
});

export const joinClan = fitRpgOnCall(async (data, context) => {
    if (!context.auth) throw new functions.https.HttpsError("unauthenticated", "Auth required.");
    return handleJoinClan(db, context.auth.uid, String(data?.clanId || ""));
});

export const leaveClan = fitRpgOnCall(async (_data, context) => {
    if (!context.auth) throw new functions.https.HttpsError("unauthenticated", "Auth required.");
    return handleLeaveClan(db, context.auth.uid);
});

export const kickClanMember = fitRpgOnCall(async (data, context) => {
    if (!context.auth) throw new functions.https.HttpsError("unauthenticated", "Auth required.");
    return handleKickClanMember(db, context.auth.uid, String(data?.clanId || ""), String(data?.memberId || ""));
});

export const setClanMemberRole = fitRpgOnCall(async (data, context) => {
    if (!context.auth) throw new functions.https.HttpsError("unauthenticated", "Auth required.");
    return handleSetClanRole(
        db,
        context.auth.uid,
        String(data?.clanId || ""),
        String(data?.memberId || ""),
        String(data?.role || "")
    );
});

export const updateClanDescription = fitRpgOnCall(async (data, context) => {
    if (!context.auth) throw new functions.https.HttpsError("unauthenticated", "Auth required.");
    return handleUpdateClanDescription(db, context.auth.uid, String(data?.clanId || ""), data?.description);
});

export const addClanReps = fitRpgOnCall(async (data, context) => {
    if (!context.auth) throw new functions.https.HttpsError("unauthenticated", "Auth required.");
    return handleAddClanReps(db, context.auth.uid, data?.reps);
});

export const disbandClan = fitRpgOnCall(async (_data, context) => {
    if (!context.auth) throw new functions.https.HttpsError("unauthenticated", "Auth required.");
    return handleDisbandClan(db, context.auth.uid);
});

export const recordBattleRep = fitRpgOnCall(async (data, context) => {
    if (!context.auth) throw new functions.https.HttpsError("unauthenticated", "Auth required.");
    return handleRecordBattleRep(db, context.auth.uid, String(data?.battleId || ""), data?.correctForm !== false);
});

export const tickBotCombat = fitRpgOnCall(async (data, context) => {
    if (!context.auth) throw new functions.https.HttpsError("unauthenticated", "Auth required.");
    return handleTickBotCombat(db, context.auth.uid, String(data?.battleId || ""));
});

export const moderateFitRPGProfile = functions.firestore
    .document("users/{userId}")
    .onWrite(async (change) => {
        if (!change.after.exists) return;
        const after = change.after.data() || {};
        if (!isFitRPGClass(after.selectedClass)) return;
        const before = change.before.exists ? change.before.data() || {} : {};
        const beforeName = before.username;
        const beforeClass = before.selectedClass;
        if (beforeName === after.username && beforeClass === after.selectedClass) return;
        const verdict = validateHeroName(after.username);
        if (verdict.ok && verdict.value === after.username) return;
        const safe = verdict.ok ? verdict.value : `Hero${String(change.after.id).slice(0, 4)}`;
        if (safe === after.username) return;
        await change.after.ref.update({
            username: safe,
            usernameLower: safe.toLowerCase(),
        });
    });

export const moderateFitRPGClan = functions.firestore
    .document("clans/{clanId}")
    .onWrite(async (change) => {
        if (!change.after.exists) return;
        const after = change.after.data() || {};
        if (change.before.exists) {
            const before = change.before.data() || {};
            if (before.name === after.name && (before.description || "") === (after.description || "")) {
                return;
            }
        }
        const name = validateClanName(after.name);
        const description = validateClanDescription(after.description ?? "");
        const updates: Record<string, string> = {};
        if (!name.ok) updates.name = "Guild";
        else if (name.value !== after.name) updates.name = name.value;
        if (!description.ok) updates.description = "";
        else if (description.value !== (after.description || "")) updates.description = description.value;
        if (Object.keys(updates).length === 0) return;
        await change.after.ref.update(updates);
    });

// =============================================================================
// SHARED AI PROXY FUNCTIONS
// (FoodTracker + WorkoutTracker AI endpoints)
// Re-added here because rpg-fitness deploys to the same Firebase project
// (serzhanovich-ecosystem-ce700) and was wiping these functions on each deploy.
// =============================================================================

const GEMINI_API_KEY_SECRET = defineSecret("GEMINI_API_KEY");
const PEXELS_API_KEY_SECRET = defineSecret("PEXELS_API_KEY");

const AI_SERVICE_ACCOUNT = "firebase-adminsdk-fbsvc@serzhanovich-ecosystem-ce700.iam.gserviceaccount.com";
const GEMINI_MODEL = "gemini-2.5-flash-lite";
const AI_WINDOW_MS = 7 * 24 * 60 * 60 * 1000;
const DEFAULT_AI_WEEKLY_LIMIT = 150;
const AUTO_BLOCK_REPORT_THRESHOLD_AI = 3;

const SAFETY_SETTINGS_USER = [
  { category: "HARM_CATEGORY_HARASSMENT", threshold: "BLOCK_MEDIUM_AND_ABOVE" },
  { category: "HARM_CATEGORY_HATE_SPEECH", threshold: "BLOCK_MEDIUM_AND_ABOVE" },
  { category: "HARM_CATEGORY_SEXUALLY_EXPLICIT", threshold: "BLOCK_LOW_AND_ABOVE" },
  { category: "HARM_CATEGORY_DANGEROUS_CONTENT", threshold: "BLOCK_MEDIUM_AND_ABOVE" },
];

const SAFETY_SETTINGS_MODERATOR = [
  { category: "HARM_CATEGORY_HARASSMENT", threshold: "BLOCK_NONE" },
  { category: "HARM_CATEGORY_HATE_SPEECH", threshold: "BLOCK_NONE" },
  { category: "HARM_CATEGORY_SEXUALLY_EXPLICIT", threshold: "BLOCK_NONE" },
  { category: "HARM_CATEGORY_DANGEROUS_CONTENT", threshold: "BLOCK_NONE" },
];

class RateLimitError extends Error {
  retryAfterSeconds: number;
  limit: number;
  constructor(retryAfterSeconds: number, limit: number) {
    super("rate_limited");
    this.retryAfterSeconds = retryAfterSeconds;
    this.limit = limit;
  }
}

async function enforceAIRateLimit(uid: string): Promise<void> {
  const firestoreDb = admin.firestore();
  const configSnap = await firestoreDb.collection("config").doc("ai_settings").get();
  const configData = configSnap.data() || {};
  const aiWeeklyLimit = typeof configData["weeklyLimit"] === "number"
    ? configData["weeklyLimit"] as number
    : DEFAULT_AI_WEEKLY_LIMIT;
  const ref = firestoreDb.collection("ai_usage").doc(uid);

  await firestoreDb.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    const now = Date.now();
    let windowStart = now;
    let count = 0;

    if (snap.exists) {
      const data = snap.data() || {};
      const ws = typeof data["windowStart"] === "number" ? data["windowStart"] as number : 0;
      if (now - ws < AI_WINDOW_MS) {
        windowStart = ws;
        count = (data["count"] as number) || 0;
      }
    }

    if (count >= aiWeeklyLimit) {
      const retryAfterSeconds = Math.ceil((windowStart + AI_WINDOW_MS - now) / 1000);
      throw new RateLimitError(retryAfterSeconds, aiWeeklyLimit);
    }

    tx.set(ref, {
      windowStart,
      count: count + 1,
      updatedAt: admin.firestore.FieldValue.serverTimestamp(),
    }, { merge: true });
  });
}

async function geminiApiFetch(body: Record<string, unknown>, apiKey: string): Promise<Record<string, unknown>> {
  const url = `https://generativelanguage.googleapis.com/v1beta/models/${GEMINI_MODEL}:generateContent?key=${apiKey}`;
  const resp = await fetch(url, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify(body),
  });
  const text = await resp.text();
  if (!resp.ok) throw new Error(`Gemini error ${resp.status}: ${text}`);
  return JSON.parse(text) as Record<string, unknown>;
}

function normalizeImageKey(keywords: unknown, title: string): string {
  let parts: string[] = Array.isArray(keywords)
    ? (keywords as unknown[]).map((k) => String(k).toLowerCase().trim()).filter(Boolean)
    : [];
  if (parts.length === 0 && title) {
    parts = String(title).toLowerCase().split(/[^a-z0-9]+/).filter((w) => w.length >= 3);
  }
  parts = [...new Set(parts)].sort();
  return parts.slice(0, 4).join("-") || "food-meal";
}

// ── 1. vertexProxy ─────────────────────────────────────────────────────────
export const vertexProxy = onRequestV2(
  {
    region: "us-central1",
    serviceAccount: AI_SERVICE_ACCOUNT,
    secrets: [GEMINI_API_KEY_SECRET],
    memory: "512MiB",
    timeoutSeconds: 300,
  },
  async (req, res) => {
    const appCheckToken = req.header("X-Firebase-AppCheck");
    if (!appCheckToken) {
      res.status(401).json({ error: "Missing App Check token" });
      return;
    }
    try {
      await getAppCheck().verifyToken(appCheckToken);
    } catch {
      res.status(401).json({ error: "Invalid App Check token" });
      return;
    }

    const authHeader = req.header("Authorization") || "";
    const m = authHeader.match(/^Bearer (.+)$/i);
    if (!m) {
      res.status(401).json({ error: "Missing Firebase ID token" });
      return;
    }
    let uid: string;
    try {
      const decoded = await getAuth().verifyIdToken(m[1]);
      uid = decoded.uid;
    } catch {
      res.status(401).json({ error: "Invalid Firebase ID token" });
      return;
    }

    try {
      await enforceAIRateLimit(uid);
    } catch (e) {
      if (e instanceof RateLimitError) {
        try {
          await admin.firestore().collection("limit_hits").add({
            uid,
            limit: e.limit,
            timestamp: admin.firestore.FieldValue.serverTimestamp(),
          });
        } catch (logErr) {
          console.error("Failed to log limit hit:", logErr);
        }
        res.set("Retry-After", String(e.retryAfterSeconds));
        res.status(429).json({
          error: "weekly_limit_reached",
          message: `You've reached your weekly limit of ${e.limit} AI requests.`,
          retryAfter: e.retryAfterSeconds,
        });
        return;
      }
      console.error("Rate limit check failed:", e);
      res.status(500).json({ error: "Rate limit check failed" });
      return;
    }

    // eslint-disable-next-line @typescript-eslint/no-explicit-any
    const body = (req.body || {}) as any;
    body.safetySettings = SAFETY_SETTINGS_USER;

    const streaming = req.query["stream"] === "true";
    const method = streaming ? "streamGenerateContent" : "generateContent";
    const sse = streaming ? "&alt=sse" : "";
    const url = `https://generativelanguage.googleapis.com/v1beta/models/${GEMINI_MODEL}:${method}?key=${GEMINI_API_KEY_SECRET.value()}${sse}`;

    const upstream = await fetch(url, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify(body),
    });

    if (!streaming) {
      const data = await upstream.text();
      if (!upstream.ok) console.error(`Vertex API Error: ${upstream.status} - ${data}`);
      res.status(upstream.status).set("Content-Type", "application/json").send(data);
      return;
    }

    if (!upstream.ok) console.error(`Vertex API Error (Streaming): ${upstream.status}`);
    res.status(upstream.status).set("Content-Type", "text/event-stream");
    // eslint-disable-next-line @typescript-eslint/no-explicit-any
    const reader = (upstream.body as any).getReader();
    const decoder = new TextDecoder();
    for (;;) {
      const { done, value } = await reader.read() as { done: boolean; value: Uint8Array };
      if (done) break;
      res.write(decoder.decode(value, { stream: true }));
    }
    res.end();
  }
);

// ── 2. imageProxy ──────────────────────────────────────────────────────────
export const imageProxy = onRequestV2(
  {
    region: "us-central1",
    serviceAccount: AI_SERVICE_ACCOUNT,
    secrets: [PEXELS_API_KEY_SECRET],
    memory: "256MiB",
    timeoutSeconds: 30,
  },
  async (req, res) => {
    const appCheckToken = req.header("X-Firebase-AppCheck");
    if (!appCheckToken) {
      res.status(401).json({ error: "Missing App Check token" });
      return;
    }
    try {
      await getAppCheck().verifyToken(appCheckToken);
    } catch {
      res.status(401).json({ error: "Invalid App Check token" });
      return;
    }

    // eslint-disable-next-line @typescript-eslint/no-explicit-any
    const body = (req.body || {}) as any;
    const keywords: unknown = body.keywords;
    const title: string = body.title || "";
    const key = normalizeImageKey(keywords, title);

    const firestoreDb = admin.firestore();
    const ref = firestoreDb.collection("meal_images").doc(key);

    try {
      const snap = await ref.get();
      const snapData = snap.data();
      if (snap.exists && snapData && snapData["url"]) {
        res.status(200).json({ url: snapData["url"], cached: true });
        return;
      }
    } catch (e) {
      console.error("meal_images read error:", e);
    }

    const query = Array.isArray(keywords) && (keywords as unknown[]).length
      ? (keywords as unknown[]).join(" ")
      : title || "food meal";
    try {
      const pexUrl = "https://api.pexels.com/v1/search?per_page=1&orientation=landscape&query=" +
        encodeURIComponent(query);
      const r = await fetch(pexUrl, { headers: { "Authorization": PEXELS_API_KEY_SECRET.value() } });
      if (!r.ok) {
        console.error("PEXELS ERROR", r.status, (await r.text()).slice(0, 200));
        res.status(200).json({ url: null });
        return;
      }
      // eslint-disable-next-line @typescript-eslint/no-explicit-any
      const data = await r.json() as any;
      const photoUrl: string | null = data?.photos?.[0]?.src?.large || null;
      console.log("PEXELS OK", { query, total: data?.total_results, photoUrl });

      if (photoUrl) {
        await ref.set({
          url: photoUrl,
          query,
          createdAt: admin.firestore.FieldValue.serverTimestamp(),
        });
      }
      res.status(200).json({ url: photoUrl });
    } catch (e) {
      console.error("pexels error:", e);
      res.status(200).json({ url: null });
    }
  }
);

// ── 3. deleteAccount (Food/Workout shared) ───────────────────────────────────
// WARNING: recursiveDelete(users/{uid}) wipes sibling apps. FitRPG MUST use
// cleanupFitRPGAccount + client Auth.user.delete() instead of this callable.
export const deleteAccount = onCallV2(
  {
    region: "us-central1",
    serviceAccount: AI_SERVICE_ACCOUNT,
    enforceAppCheck: true,
    memory: "512MiB",
    timeoutSeconds: 300,
  },
  async (request) => {
    // DANGER: recursiveDelete(users/{uid}) wipes sibling apps (Food/Workout/Yoga).
    // FitRPG MUST NEVER call this — use cleanupFitRPGAccount only.
    const uid = request.auth?.uid;
    if (!uid) {
      throw new HttpsErrorV2("unauthenticated", "You must be signed in to delete your account.");
    }

    const firestoreDb = admin.firestore();
    const sharedSnap = await firestoreDb.collection("shared_workouts")
      .where("creatorUid", "==", uid).get();
    const reportsSnap = await firestoreDb.collection("reports")
      .where("reporterUid", "==", uid).get();

    const refs = [
      ...sharedSnap.docs.map((d) => d.ref),
      ...reportsSnap.docs.map((d) => d.ref),
    ];
    for (let i = 0; i < refs.length; i += 450) {
      const batch = firestoreDb.batch();
      refs.slice(i, i + 450).forEach((r) => batch.delete(r));
      await batch.commit();
    }

    await firestoreDb.recursiveDelete(firestoreDb.collection("users").doc(uid));
    return { ok: true };
  }
);

// ── 4. moderateSharedWorkout ────────────────────────────────────────────────
export const moderateSharedWorkout = onDocCreated(
  {
    document: "shared_workouts/{workoutId}",
    region: "us-central1",
    serviceAccount: AI_SERVICE_ACCOUNT,
    secrets: [GEMINI_API_KEY_SECRET],
  },
  async (event) => {
    const snap = event.data;
    if (!snap) return;
    // eslint-disable-next-line @typescript-eslint/no-explicit-any
    const data = snap.data() as any || {};
    const ref = snap.ref;

    const title = String(data.title || "").slice(0, 300);
    const description = String(data.description || "").slice(0, 2000);
    // eslint-disable-next-line @typescript-eslint/no-explicit-any
    const exercises: any[] = Array.isArray(data.exercises) ? data.exercises.slice(0, 50) : [];
    const exerciseTexts = exercises
      .map((e) => {
        const name = String(e?.name || "").slice(0, 200);
        const notes = String(e?.notes || "").slice(0, 500);
        return notes ? `${name} — ${notes}` : name;
      })
      .filter(Boolean)
      .join("\n");

    const systemPrompt = `You are a strict content moderator for a fitness app.\nDecide if user-submitted workout text is acceptable on a public platform that may be used by minors.\nBLOCK any of:\n- Sexual content, suggestive language, or pornography\n- Hate speech, slurs, harassment of any group\n- Threats, violence promotion, self-harm encouragement\n- Illegal activity, drug promotion (including PEDs as instructions), spam, advertising\n- Personal data (phone numbers, emails, home addresses)\n- Off-topic content unrelated to fitness/workouts\nAPPROVE otherwise.\nRespond ONLY with JSON: {"decision":"approved"|"blocked","reason":"short reason"}.`;
    const userPayload = `TITLE: ${title}\nDESCRIPTION: ${description}\nEXERCISES:\n${exerciseTexts}`;

    let decision = "blocked";
    let reason = "Moderation service error";

    try {
      const body: Record<string, unknown> = {
        systemInstruction: { parts: [{ text: systemPrompt }] },
        contents: [{ role: "user", parts: [{ text: userPayload }] }],
        generationConfig: {
          temperature: 0.0,
          maxOutputTokens: 100,
          responseMimeType: "application/json",
          responseSchema: {
            type: "object",
            properties: {
              decision: { type: "string", enum: ["approved", "blocked"] },
              reason: { type: "string" },
            },
            required: ["decision", "reason"],
          },
        },
        safetySettings: SAFETY_SETTINGS_MODERATOR,
      };
      const resp = await geminiApiFetch(body, GEMINI_API_KEY_SECRET.value());
      // eslint-disable-next-line @typescript-eslint/no-explicit-any
      const textRaw = (resp as any)?.candidates?.[0]?.content?.parts?.[0]?.text || "{}";
      const parsed = JSON.parse(textRaw) as { decision?: string; reason?: string };
      if (parsed.decision === "approved" || parsed.decision === "blocked") {
        decision = parsed.decision;
        reason = String(parsed.reason || "").slice(0, 500);
      }
    } catch (e) {
      console.error("Moderation error:", e);
      decision = "blocked";
      reason = "Moderation service error";
    }

    await ref.update({
      status: decision,
      moderationReason: reason,
      moderatedAt: admin.firestore.FieldValue.serverTimestamp(),
    });
    console.log(`Moderated workout ${event.params.workoutId}: ${decision} — ${reason}`);
  }
);

// ── 5. onReportCreated ─────────────────────────────────────────────────────
export const onReportCreated = onDocCreated(
  {
    document: "reports/{reportId}",
    region: "us-central1",
    serviceAccount: AI_SERVICE_ACCOUNT,
  },
  async (event) => {
    const snap = event.data;
    if (!snap) return;
    // eslint-disable-next-line @typescript-eslint/no-explicit-any
    const data = snap.data() as any || {};
    if (isFitRpgPlayerReport(data)) {
      try {
        await handleFitRpgReport(admin.firestore(), String(data.targetUid));
      } catch (e) {
        console.error("FitRPG report handling failed:", e);
      }
      return;
    }
    const workoutId: unknown = data.workoutId;
    if (!workoutId || typeof workoutId !== "string") {
      console.warn("Report has no workoutId:", event.params.reportId);
      return;
    }

    const firestoreDb = admin.firestore();
    const workoutRef = firestoreDb.collection("shared_workouts").doc(workoutId);

    try {
      await firestoreDb.runTransaction(async (tx) => {
        const doc = await tx.get(workoutRef);
        if (!doc.exists) {
          console.warn(`Reported workout ${workoutId} does not exist`);
          return;
        }
        // eslint-disable-next-line @typescript-eslint/no-explicit-any
        const current = doc.data() as any || {};
        const newCount = ((current.reportCount as number) || 0) + 1;
        // eslint-disable-next-line @typescript-eslint/no-explicit-any
        const updates: any = { reportCount: newCount };
        if (newCount >= AUTO_BLOCK_REPORT_THRESHOLD_AI && current.status !== "blocked") {
          updates.status = "blocked";
          updates.moderationReason = `Auto-blocked after ${newCount} user reports`;
          updates.moderatedAt = admin.firestore.FieldValue.serverTimestamp();
        }
        tx.update(workoutRef, updates);
      });
      console.log(`Report ${event.params.reportId} processed for workout ${workoutId}`);
    } catch (e) {
      console.error("Report processing error:", e);
    }
  }
);
