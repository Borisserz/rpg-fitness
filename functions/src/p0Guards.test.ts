import {
  findBlockedTerm,
  validateClanDescription,
  validateClanEmblem,
  validateClanName,
  validateHeroName,
} from "./ugcText";
import {
  applyBotTick,
  applyPlayerStrike,
  botTickDamage,
  cooldownReady,
  strikeDamage,
} from "./battleStrike";
import {
  addClanMember,
  addMemberReps,
  kickClanMember,
  removeClanMember,
  setClanRole,
} from "./clanGuards";
import * as fs from "node:fs";
import * as path from "node:path";
import {
  buildFitRPGClassSwitchPayload,
  buildFitRPGHeroInitPayload,
  canDeclineFriendDuelBattle,
  FITRPG_DOC_KEYS,
  fitrpgAuthDeleteSafe,
  fitrpgCleanupFieldNames,
  hasFitRPGHeroData,
  isFitRpgPlayerReport,
  isSearchableFitRPGPlayer,
  moderationAfterReport,
  shouldDeleteAuthOnServer,
} from "./accountSafety";
import {
  normalizePvpBattleType,
  resolveBotFallbackBattleTarget,
  sanitizeBattlePlayerFromUser,
  stripUserForPublic,
} from "./battleHelpers";
import { rewardsForPvpOutcome } from "./economyHelpers";
import { activityRewardFromFacts, claimClanBossChest } from "./rewardFacts";
import {
  handleJoinClan,
  handleKickClanMember,
  handleSetClanRole,
  handleUpdateClanDescription,
} from "./p0Handlers";

function assert(cond: boolean, msg: string) {
  if (!cond) throw new Error(msg);
}

const hero = { id: "u1", name: "Ada", health: 100, reps: 0 };
const foe = { id: "u2", name: "Bea", health: 80, reps: 0 };

assert(validateHeroName("Ada").ok, "plain hero name");
assert(!validateHeroName("a").ok, "one letter rejected");
assert(!validateHeroName("bad fuck name").ok, "slur rejected");
assert(!validateHeroName("see https://x.test").ok, "url rejected");
assert(findBlockedTerm("xxXPORN") === "porn", "blocked term case");
assert(validateClanName("Iron Guild").ok, "clan name");
assert(!validateClanDescription("mail me a@b.co").ok, "description contact");
assert(validateClanDescription("").ok, "empty description");
assert(validateClanEmblem("shield.fill").ok, "emblem");
assert(!validateClanEmblem("shield fill").ok, "emblem spaces");

assert(strikeDamage(100, true) === 15, "strike from base power");
assert(strikeDamage(100, false) === 7, "bad form halves");
assert(strikeDamage(99999, true) === 250, "strike cap");
assert(botTickDamage(1) === 13, "bot tick level 1");
assert(cooldownReady(undefined, 1000, 450), "first strike");
assert(!cooldownReady(1000, 1200, 450), "cooldown holds");

const strike = applyPlayerStrike({
  localTeam: [hero],
  opponentTeam: [foe],
  uid: "u1",
  damage: 30,
  eventId: "e1",
});
assert(strike.ok, "strike lands");
if (strike.ok) {
  assert(strike.opponentTeam[0].health === 50, "hp dropped on server");
  assert(strike.localTeam[0].reps === 1, "rep counted");
  assert(hero.health === 100, "input not mutated");
}
assert(!applyPlayerStrike({
  localTeam: [hero],
  opponentTeam: [foe],
  uid: "stranger",
  damage: 10,
  eventId: "e2",
}).ok, "stranger cannot strike");
assert(!applyPlayerStrike({
  localTeam: [{ ...hero, health: 0 }],
  opponentTeam: [foe],
  uid: "u1",
  damage: 10,
  eventId: "e3",
}).ok, "dead player cannot strike");

// 3v3 Healer class role: striking in a 3v3 team heals lowest-HP living teammate and logs Heal event
{
  const healer = { id: "h1", name: "Lyra", characterClass: "Healer", health: 120, maxHealth: 120, reps: 0 };
  const injuredAlly = { id: "a1", name: "Kael", characterClass: "Swordsman", health: 40, maxHealth: 120, reps: 0 };
  const deadAlly = { id: "d1", name: "Frey", characterClass: "Mage", health: 0, maxHealth: 120, reps: 0 };
  const opp1 = { id: "o1", name: "Foe1", characterClass: "Archer", health: 100, maxHealth: 100, reps: 0 };
  const teamStrike = applyPlayerStrike({
    localTeam: [healer, injuredAlly, deadAlly],
    opponentTeam: [opp1],
    uid: "h1",
    damage: 20,
    eventId: "e_heal_3v3",
    actorClass: "Healer",
  });
  assert(teamStrike.ok, "3v3 healer strike succeeds");
  if (teamStrike.ok) {
    assert(teamStrike.opponentTeam[0].health === 80, "healer still damages enemy");
    assert((teamStrike.localTeam[1].health || 0) === 49, "lowest-HP living ally healed by 9 HP");
    assert((teamStrike.localTeam[2].health || 0) === 0, "dead ally is not healed");
    assert(teamStrike.healEvent?.actionType === "Heal" && teamStrike.healEvent?.value === 9, "healEvent recorded");
  }

  const soloHealerStrike = applyPlayerStrike({
    localTeam: [{ ...healer, health: 80 }],
    opponentTeam: [opp1],
    uid: "h1",
    damage: 20,
    eventId: "e_heal_1v1",
    actorClass: "Healer",
  });
  assert(
    soloHealerStrike.ok
      && (soloHealerStrike.localTeam[0].health || 0) === 87
      && soloHealerStrike.healEvent?.actionType === "Heal"
      && soloHealerStrike.healEvent?.value === 7,
    "1v1 healer self-heals for 35% of strike damage when injured"
  );
}

const ticked = applyBotTick({
  localTeam: [hero],
  opponentTeam: [{ id: "bot_1", name: "Goblin", health: 90, reps: 0 }],
  damage: 10,
  rng: () => 0,
  eventId: () => "b1",
});
assert(ticked.didHit, "bot hits");
assert((ticked.localTeam[0].health || 0) === 90, "bot damage applied");

const clan = {
  members: [
    { id: "lead", role: "Leader", repsContributed: 0 },
    { id: "mem", role: "Member", repsContributed: 1 },
  ],
  memberIds: ["lead", "mem"],
  leaderId: "lead",
  level: 1,
  totalReps: 4,
};
const joined = addClanMember(clan, { id: "new", username: "Nova", role: "Member" });
assert(joined.ok && joined.members.length === 3, "open join appends self");
assert(!addClanMember(
  { ...clan, members: Array.from({ length: 10 }, (_, i) => ({ id: `m${i}` })) },
  { id: "overflow" }
).ok, "full clan rejects");
const left = removeClanMember(clan, "lead");
assert(left.ok && !left.empty && left.leaderId === "mem", "leader leave hands off");
assert(kickClanMember(clan, "mem", "lead").ok === false, "member cannot kick");
const promoted = setClanRole(clan, "lead", "mem", "Leader");
assert(promoted.ok && promoted.leaderId === "mem", "leader promotes");
const reps = addMemberReps(clan, "mem", 10);
assert(reps.ok && reps.totalReps === 14, "reps increment capped path");
assert(!addMemberReps(clan, "mem", 51).ok, "rep jump rejected");
assert(!addMemberReps(clan, "ghost", 1).ok, "outsider reps rejected");

assert(fitrpgAuthDeleteSafe(["username", "selectedClass", "gold"], [], "Archer", false), "solo hero can drop auth");
assert(fitrpgAuthDeleteSafe(["username", "selectedClass", "bestStreak", "unlockedConstellationIds"], ["notifications"], "Mage", false), "fitrpg extras ok");
assert(!fitrpgAuthDeleteSafe(["username", "selectedClass", "mealLogs"], [], "Archer", false), "food field keeps auth");
assert(!fitrpgAuthDeleteSafe(["username", "selectedClass", "steps"], [], "Archer", false), "unknown sibling field (steps) keeps auth via strict allowlist");
assert(!fitrpgAuthDeleteSafe(["username", "selectedClass", "isPro"], [], "Archer", false), "unknown sibling field (isPro) keeps auth via strict allowlist");
assert(!fitrpgAuthDeleteSafe(["username", "selectedClass"], [], "Archer", true), "external sibling collection (yoga/autora/wardrobe/workout) keeps auth");
assert(!fitrpgAuthDeleteSafe(["username", "selectedClass"], ["workouts"], "Archer", false), "foreign subcollection keeps auth");
assert(!fitrpgAuthDeleteSafe(["calories"], [], undefined, false), "non hero keeps auth");

const sharedCleanupKeys = fitrpgCleanupFieldNames(false);
assert(!sharedCleanupKeys.includes("fcmToken"), "shared user cleanup preserves fcmToken");
assert(sharedCleanupKeys.includes("lastEnergyRegenAt"), "cleanup strips lastEnergyRegenAt");
assert(sharedCleanupKeys.includes("fitrpgReportCount"), "cleanup strips fitrpgReportCount");
assert(sharedCleanupKeys.includes("unlockedConstellationIds"), "cleanup strips unlockedConstellationIds");
const soloCleanupKeys = fitrpgCleanupFieldNames(true);
assert(soloCleanupKeys.includes("fcmToken"), "solo FitRPG user cleanup removes fcmToken");

const heroInit = buildFitRPGHeroInitPayload("u1", "NovaKnight", "Swordsman", { dailyStepGoal: 10000 });
assert(heroInit.ok, "sibling user can bootstrap FitRPG hero");
if (heroInit.ok) {
  assert(heroInit.payload.gold === 100, "starter gold 100");
  assert(heroInit.payload.energy === 100 && heroInit.payload.maxEnergy === 100, "starter energy 100");
  assert(heroInit.payload.currentLevel === 1 && heroInit.payload.basePower === 100, "starter level/power");
  assert(heroInit.payload.equippedWeaponId === "w_swor_1" && heroInit.payload.equippedArmorId === "a_swor_1", "starter swordsman gear");
  assert(heroInit.payload.avatarName === "avatar_knight", "starter swordsman avatar");
  assert(heroInit.payload.usernameLower === "novaknight", "lowercased username");
  assert(heroInit.payload.progressions.Swordsman.level === 1, "starter class progression");
}
assert(!buildFitRPGHeroInitPayload("u1", "NovaKnight", "Paladin", {}).ok, "invalid class rejected");
assert(!buildFitRPGHeroInitPayload("u1", "bad fuck", "Archer", {}).ok, "slur hero name rejected");
assert(!buildFitRPGHeroInitPayload("u1", "NovaKnight", "Archer", { selectedClass: "Mage" }).ok, "existing hero cannot overwrite");

assert(isFitRpgPlayerReport({ app: "fitrpg", targetUid: "b", reporterUid: "a" }), "fitrpg report");
assert(!isFitRpgPlayerReport({ workoutId: "w", reporterUid: "a" }), "workout report is not fitrpg");
assert(moderationAfterReport(2).hideProfile, "third report hides profile");
assert(!moderationAfterReport(0).hideProfile, "first report stays visible");

// P0-1: Account deletion MUST stay safe after playing PvP (pvpResolveCount / pvpResolveWindowStart)
assert(
  fitrpgAuthDeleteSafe(
    ["id", "username", "selectedClass", "pvpResolveCount", "pvpResolveWindowStart"],
    ["notifications", "fitrpg_blocked"],
    "Swordsman",
    false
  ),
  "solo FitRPG hero after PvP match with fitrpg_blocked must still be authDeleteSafe"
);
assert(
  !fitrpgAuthDeleteSafe(
    ["id", "username", "selectedClass"],
    ["blocked"],
    "Swordsman",
    false
  ),
  "shared WorkoutTracker/legacy blocked subcollection must preserve shared Firebase Auth"
);
assert(
  fitrpgCleanupFieldNames(true).includes("pvpResolveCount")
    && fitrpgCleanupFieldNames(true).includes("pvpResolveWindowStart"),
  "cleanup strips pvpResolveCount and pvpResolveWindowStart"
);

// Phase 0 P0-2: Existing hero with ownedEquipmentIds/fitrpgHeroInitializedAt cannot re-init for free 100 gold
assert(
  !buildFitRPGHeroInitPayload("u1", "NovaKnight", "Archer", {
    ownedEquipmentIds: ["w_arch_1"],
  }).ok,
  "existing hero missing selectedClass but having ownedEquipmentIds must not re-init"
);

// Phase 0 P0-2: Leader cannot self-demote via setClanRole
assert(
  !setClanRole(clan, "lead", "lead", "Member").ok,
  "clan leader must not be able to demote themselves"
);
assert(
  !setClanRole(clan, "lead", "lead", "Officer").ok,
  "clan leader must not be able to self-demote to Officer"
);

// Phase 0 P1: Profanity filter catches separator and leetspeak bypasses without false positives
assert(findBlockedTerm("f.u.c.k") !== null, "dot-separated slur caught");
assert(findBlockedTerm("f_u_c_k") !== null, "underscore-separated slur caught");
assert(findBlockedTerm("sh1t") !== null, "leetspeak sh1t caught");
assert(findBlockedTerm("n1gger") !== null, "leetspeak n1gger caught");
assert(findBlockedTerm("ShadowKnight") === null, "normal hero name allowed");
assert(findBlockedTerm("Iron_Titan") === null, "normal underscore name allowed");

// Phase 0 P0-2: Atomic class switch swaps incompatible weapon/armor cleanly
{
  const switched = buildFitRPGClassSwitchPayload("Mage", {
    selectedClass: "Swordsman",
    equippedWeaponId: "wpn_myt_1",
    equippedArmorId: "arm_myt_2",
    ownedEquipmentIds: ["w_mage_1", "a_mage_1", "wpn_myt_1", "arm_myt_2"],
    classTrophies: { Swordsman: 420, Mage: 120 },
    progressions: { Swordsman: { level: 5, xp: 40, totalReps: 100, storyStage: 3 } },
  });
  assert(switched.ok, "valid class switch succeeds");
  if (switched.ok) {
    assert(switched.selectedClass === "Mage", "switches to Mage");
    assert(switched.equippedWeaponId === "w_mage_1", "swaps incompatible Swordsman weapon to Mage starter");
    assert(switched.equippedArmorId === "a_mage_1", "swaps incompatible Swordsman armor to Mage starter");
    assert(switched.pvpTrophies === 120, "switches pvpTrophies to Mage classTrophies");
    assert(switched.progressions.Mage.level === 1, "initializes Mage progression");
    assert(switched.progressions.Swordsman.level === 5, "preserves Swordsman progression");
  }
  assert(!buildFitRPGClassSwitchPayload("Paladin", { selectedClass: "Swordsman" }).ok, "invalid class rejected");
  assert(!buildFitRPGClassSwitchPayload("Mage", {}).ok, "non-hero cannot switch class");
}

// Phase 0 P0-4: declineFriendDuel must NEVER close active server-stamped PvP battles
assert(
  canDeclineFriendDuelBattle(
    { status: "waitingForFriend" },
    { status: "Searching...", createdByServer: false },
    true
  ),
  "pending unstarted friend duel battle can be closed"
);
assert(
  !canDeclineFriendDuelBattle(
    { status: "waitingForFriend" },
    { status: "Active Combat", createdByServer: true },
    true
  ),
  "active server-stamped ranked PvP battle must NEVER be closed by declineFriendDuel"
);
assert(
  !canDeclineFriendDuelBattle(
    { status: "searching" },
    { status: "Searching...", createdByServer: false },
    true
  ),
  "non-waitingForFriend ticket must not close battle"
);

// P0-1 parity guard: EVERY key in firestore.rules fitrpgProtectedKeys() MUST exist in FITRPG_DOC_KEYS
const rulesSource = fs.readFileSync(path.resolve(__dirname, "../../firestore.rules"), "utf8");
const protectedBlock = rulesSource.match(/function fitrpgProtectedKeys\(\)\s*\{\s*return \[([\s\S]*?)\]\.toSet\(\);/);
assert(Boolean(protectedBlock), "fitrpgProtectedKeys() block must exist in firestore.rules");
const protectedKeys = Array.from(protectedBlock![1].matchAll(/'([^']+)'/g)).map((m) => m[1]);
const missingFromAllowlist = protectedKeys.filter((k) => !FITRPG_DOC_KEYS.has(k));
assert(
  missingFromAllowlist.length === 0,
  `FITRPG_DOC_KEYS missing firestore.rules protected keys: ${missingFromAllowlist.join(", ")}`
);

// P0-3: searchPlayers visibility guard excludes hidden users and non-FitRPG sibling docs
assert(
  isSearchableFitRPGPlayer({ selectedClass: "Archer", username: "Robin" }),
  "active FitRPG player is searchable"
);
assert(
  !isSearchableFitRPGPlayer({ selectedClass: "Archer", fitrpgModerationStatus: "hidden" }),
  "moderated hidden player must not appear in searchPlayers"
);
assert(
  !isSearchableFitRPGPlayer({ dailyStepGoal: 10000 }),
  "non-FitRPG sibling user doc must not appear in searchPlayers"
);

// P0-4: Clan handlers reject path-traversal & empty doc IDs before touching Firestore
async function testClanDocIdGuards() {
  let docTouched = false;
  const fakeDb = {
    collection: () => ({
      doc: () => {
        docTouched = true;
        throw new Error("should not touch Firestore on invalid doc id");
      },
    }),
  } as any;

  async function expectInvalidArg(fn: () => Promise<any>, label: string) {
    docTouched = false;
    let failed = false;
    try {
      await fn();
    } catch (err: any) {
      failed = err?.code === "invalid-argument";
    }
    assert(failed && !docTouched, `${label} must throw invalid-argument before db.doc()`);
  }

  await expectInvalidArg(() => handleJoinClan(fakeDb, "u1", "a/b/c"), "handleJoinClan traversal");
  await expectInvalidArg(() => handleKickClanMember(fakeDb, "u1", "", "u2"), "handleKickClanMember empty clanId");
  await expectInvalidArg(() => handleKickClanMember(fakeDb, "u1", "clan1", "u2/notifications/x"), "handleKickClanMember traversal targetUid");
  await expectInvalidArg(() => handleSetClanRole(fakeDb, "u1", "a/b", "u2", "Officer"), "handleSetClanRole traversal clanId");
  await expectInvalidArg(() => handleSetClanRole(fakeDb, "u1", "clan1", "", "Officer"), "handleSetClanRole empty targetUid");
  await expectInvalidArg(() => handleUpdateClanDescription(fakeDb, "u1", "../clans", "hi"), "handleUpdateClanDescription traversal");
}

// --- Sprint 0-1 P0/P1 TDD Regression Guards ---

// P0-1: triggerOpponentBotFallback must NEVER overwrite server-stamped, finished, or foreign battles
assert(
  resolveBotFallbackBattleTarget({ createdByServer: true, status: "Active Combat", localTeam: [{ id: "u1" }] }, "u1").reuseExisting === false,
  "must not overwrite active server-stamped battle even if caller is participant"
);
assert(
  resolveBotFallbackBattleTarget({ createdByServer: false, status: "Finished", localTeam: [{ id: "u1" }] }, "u1").reuseExisting === false,
  "must not overwrite finished battle"
);
assert(
  resolveBotFallbackBattleTarget({ createdByServer: false, status: "Searching...", localTeam: [{ id: "other" }] }, "u1").reuseExisting === false,
  "must not hijack another player's unstamped lobby battle"
);
assert(
  resolveBotFallbackBattleTarget({ createdByServer: false, status: "Searching...", localTeam: [{ id: "u1" }] }, "u1").reuseExisting === true,
  "host's own unstamped Searching... lobby battle can be promoted"
);
assert(normalizePvpBattleType(true) === "3v3 Team Battle", "3v3 canonical battle type");
assert(normalizePvpBattleType(false) === "1v1 Duel", "1v1 canonical battle type");

// P1-2: Public profile canonical doc ID cannot be spoofed by user-writable data.id
{
  const stripped = stripUserForPublic({ id: "victimUid", username: "Attacker", selectedClass: "Archer" }, "attackerUid");
  assert(stripped.id === "attackerUid", "canonical doc id must override spoofed data.id");
}

// P1-2 (Gameplay): sanitizeBattlePlayerFromUser uses active selectedClass progression level, not higher alt currentLevel
{
  const player = sanitizeBattlePlayerFromUser("u1", {
    username: "Switcher",
    selectedClass: "Mage",
    currentLevel: 12,
    progressions: {
      Archer: { level: 12, xp: 0 },
      Mage: { level: 2, xp: 0 },
    },
  });
  // Lv2 Mage CP = floor(280*1.1) = 308 => HP = 140 + 2*15 + floor(308*0.25) = 247 (not Lv12 Archer HP)
  assert(player.maxHealth === 247 && player.health === 247, `expected Lv2 Mage 247 HP, got ${player.maxHealth}`);
}

// P1-3: Friend Duel settlements are unranked (0 trophies) to stop zero-cost win-trading
{
  const rankedWin = rewardsForPvpOutcome("win");
  assert(rankedWin.trophies === 50, "ranked PvP win awards 50 trophies");
  const friendWin = rewardsForPvpOutcome("win", { isFriendDuel: true });
  assert(friendWin.trophies === 0 && friendWin.xp > 0 && friendWin.gold > 0, "friend duel win awards XP/gold with 0 trophies");
  const friendLoss = rewardsForPvpOutcome("loss", { isFriendDuel: true });
  assert(friendLoss.trophies === 0, "friend duel loss loses 0 trophies");
}

// P1-5: awardActivityRewards creditedReps must be capped to workout reps and 0 for non-workout reasons
{
  const questGrant = activityRewardFromFacts({
    reason: "quest",
    questId: "daily_bonus_chest",
    reps: 200,
    todayKey: "2026-12-03",
  });
  assert(questGrant.ok && (questGrant.creditedReps ?? 0) === 0, "quest claim must not credit fake reps");

  const workoutGrant = activityRewardFromFacts({
    reason: "workout",
    reps: 150,
    todayKey: "2026-12-03",
    budget: { day: "2026-12-03", workoutReps: 40, workoutXp: 0, workoutGold: 0, healthXp: 0, healthGold: 0, chestClaims: 0 },
  });
  assert(workoutGrant.ok && workoutGrant.creditedReps === 10, "workout creditedReps must be capped to remaining daily room");
}

// P1-7: cleanupFitRPGAccount must detect non-FitRPG sibling accounts and skip destructive field deletion
assert(hasFitRPGHeroData({ selectedClass: "Archer" }) === true, "FitRPG class counts as hero data");
assert(hasFitRPGHeroData({ fitrpgHeroInitializedAt: 123 }) === true, "init timestamp counts as hero data");
assert(hasFitRPGHeroData({ dailyStepGoal: 10000, username: "FoodUser" }) === false, "sibling-only doc is not FitRPG hero");

// P1-9: Clan-hopping cannot claim historical Clan Boss chests from reps earned before joining
{
  const hopAttempt = claimClanBossChest({
    totalReps: 5000,
    claimedCycles: 0,
    claimsToday: 0,
    claimDay: "2026-12-03",
    todayKey: "2026-12-03",
    isMember: true,
    memberRepsContributed: 15,
    joinedAtClanReps: 5000,
  });
  assert(!hopAttempt.ok && hopAttempt.reason === "nothing_to_claim", "new joiner cannot claim cycles completed before joining");

  const earnedAfterJoin = claimClanBossChest({
    totalReps: 5500,
    claimedCycles: 0,
    claimsToday: 0,
    claimDay: "2026-12-03",
    todayKey: "2026-12-03",
    isMember: true,
    memberRepsContributed: 15,
    joinedAtClanReps: 5000,
  });
  assert(earnedAfterJoin.ok && earnedAfterJoin.claimedCycles === 11, "member can claim cycle completed after joining");
}

// P1 UGC: Cyrillic homoglyph lookalikes caught by profanity filter
assert(findBlockedTerm("рorn") !== null, "Cyrillic р + orn caught");
assert(findBlockedTerm("fаggоt") !== null, "Cyrillic а/о lookalikes caught");
assert(findBlockedTerm("сunt") !== null, "Cyrillic с lookalike caught");

// P1 Class Switch: returns active class level for ClanMember sync
{
  const sw = buildFitRPGClassSwitchPayload("Mage", {
    selectedClass: "Swordsman",
    ownedEquipmentIds: ["w_mage_1", "a_mage_1"],
    progressions: {
      Swordsman: { level: 9, xp: 0, totalReps: 0, storyStage: 1 },
      Mage: { level: 3, xp: 10, totalReps: 5, storyStage: 1 },
    },
  });
  assert(sw.ok && sw.activeClassLevel === 3, "class switch payload includes activeClassLevel");
}

// P1 Rules Parity: lastPvEResolveAt and report rate-limit keys MUST be protected in firestore.rules
assert(protectedKeys.includes("lastPvEResolveAt"), "firestore.rules fitrpgProtectedKeys() must include lastPvEResolveAt");
assert(protectedKeys.includes("fitrpgReportHourKey"), "firestore.rules fitrpgProtectedKeys() must include fitrpgReportHourKey");
assert(protectedKeys.includes("fitrpgReportHourCount"), "firestore.rules fitrpgProtectedKeys() must include fitrpgReportHourCount");

// BE-P1-1: FitRPG-only user who submitted a UGC report MUST still pass fitrpgAuthDeleteSafe() (App Store 5.1.1(v))
assert(
  fitrpgAuthDeleteSafe(
    ["username", "selectedClass", "fitrpgReportHourKey", "fitrpgReportHourCount"],
    ["notifications", "fitrpg_blocked"],
    "Archer"
  ) === true,
  "FitRPG-only user with report rate-limit keys must remain eligible for Auth deletion"
);

// P0-1 Account Deletion: defer server auth.deleteUser when client must revoke Sign in with Apple token first
assert(shouldDeleteAuthOnServer(true, false) === true, "solo account without defer deletes Auth on server");
assert(shouldDeleteAuthOnServer(true, undefined) === true, "solo account with omitted defer deletes Auth on server");
assert(shouldDeleteAuthOnServer(true, true) === false, "solo account with deferAuthDelete=true keeps Auth live for Apple token revocation");
assert(shouldDeleteAuthOnServer(false, false) === false, "shared ecosystem account never deletes Auth on server");
assert(shouldDeleteAuthOnServer(false, true) === false, "shared ecosystem account with defer never deletes Auth on server");

testClanDocIdGuards().then(() => {
  console.log("p0Guards.test.ts: OK");
}).catch((err) => {
  console.error(err);
  process.exit(1);
});
