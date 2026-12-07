import {
  canSettlePvPBattle,
  CLAN_WAR_BATTLE_TYPE,
  computeServerBotHealth,
  derivePvpWinnerId,
  effectiveClassTrophies,
  effectiveGlobalLevel,
  isAllowedActivityReason,
  isBattleParticipant,
  isBattleWiped,
  isClanWarBattleType,
  isValidDocId,
  participantUidsFromTeams,
  pickUnownedLootDrop,
  resolveLockedPvpWinnerId,
  sanitizeBattlePlayerFromUser,
  sortClassLeaderboard,
  sortGlobalLeaderboard,
  sortPvpLeaderboard,
  stripUserForPublic,
} from "./battleHelpers";

function assert(cond: boolean, msg: string) {
  if (!cond) throw new Error(msg);
}

const local = [{ id: "u1", health: 50, reps: 10 }];
const opp = [{ id: "u2", health: 0, reps: 3 }];

assert(participantUidsFromTeams(local, opp).sort().join(",") === "u1,u2", "uids");
assert(isBattleParticipant({ localTeam: local, opponentTeam: opp }, "u1"), "participant");
assert(!isBattleParticipant({ localTeam: local, opponentTeam: opp }, "u3"), "non-participant");

assert(derivePvpWinnerId({ localTeam: local, opponentTeam: opp }) === "u1", "hp wipe win");
assert(
  derivePvpWinnerId({
    localTeam: [{ id: "u1", health: 10, reps: 5 }],
    opponentTeam: [{ id: "u2", health: 10, reps: 8 }],
  }) === "u2",
  "reps win"
);
assert(
  derivePvpWinnerId({
    localTeam: [{ id: "u1", health: 10, reps: 5 }],
    opponentTeam: [{ id: "bot_1", health: 10, reps: 8 }],
    surrenderedBy: "u1",
  }) === "bot_1",
  "surrender vs bot"
);

assert(
  derivePvpWinnerId({
    localTeam: [
      { id: "u1", health: 50, reps: 2 },
      { id: "bot_ally", health: 50, reps: 0 },
    ],
    opponentTeam: [
      { id: "bot_1", health: 40, reps: 1 },
      { id: "bot_2", health: 40, reps: 1 },
      { id: "bot_3", health: 40, reps: 1 },
    ],
    surrenderedBy: "u1",
  }) === "bot_1",
  "3v3 surrender vs bots"
);

assert(
  resolveLockedPvpWinnerId(
    {
      localTeam: [{ id: "u1", health: 50, reps: 10 }],
      opponentTeam: [{ id: "u2", health: 0, reps: 3 }],
      surrenderedBy: "u1", // attacker wrote surrender AFTER u1 already settled!
      winnerId: "u1",
    },
    { u1: "win" }
  ) === "u1",
  "locked winnerId cannot be flipped by post-settlement surrender"
);
assert(
  resolveLockedPvpWinnerId(
    {
      localTeam: [{ id: "u1", health: 50, reps: 10 }],
      opponentTeam: [{ id: "u2", health: 50, reps: 3 }],
      surrenderedBy: "u1",
      winnerId: "u1", // untrusted client winnerId before any settlement
    },
    {}
  ) === "u2",
  "derives winner fresh when no participant has settled yet"
);

assert(isAllowedActivityReason("training"), "training ok");
assert(isAllowedActivityReason("quest_daily"), "quest_ ok");
assert(!isAllowedActivityReason("pvp_hack"), "pvp blocked by allowlist");

const pub = stripUserForPublic({
  id: "x",
  username: "A",
  fcmToken: "secret",
  gold: 999,
  pvpTrophies: 10,
  stats: { totalSquats: 12, totalPushups: 0, totalPullups: 0, totalDips: 0 },
});
assert(
  pub.username === "A" && pub.pvpTrophies === 10 && pub.stats?.totalSquats === 12 && !("fcmToken" in pub) && !("gold" in pub),
  "strip"
);

// Anti-cheat: status='Finished' 2s after start with both teams alive MUST NOT settle
const t0 = 1_700_000_000_000;
assert(
  !canSettlePvPBattle(
    {
      status: "Finished",
      localTeam: [{ id: "u1", health: 100, reps: 1 }],
      opponentTeam: [{ id: "bot_1", health: 90, reps: 0 }],
      createdAtMs: t0,
    },
    t0 + 2_000
  ),
  "blocks 2-second early status=Finished exploit"
);
assert(
  canSettlePvPBattle(
    {
      status: "Finished",
      localTeam: [{ id: "u1", health: 100, reps: 1 }],
      opponentTeam: [{ id: "bot_1", health: 90, reps: 0 }],
      createdAtMs: t0,
    },
    t0 + 56_000
  ),
  "allows status=Finished once timer elapsed (>= 55s)"
);
assert(
  canSettlePvPBattle(
    {
      status: "Active Combat",
      localTeam: [{ id: "u1", health: 100, reps: 8 }],
      opponentTeam: [{ id: "bot_1", health: 0, reps: 0 }],
      createdAtMs: t0,
    },
    t0 + 10_000
  ),
  "allows early settle when one side is wiped"
);
assert(
  canSettlePvPBattle(
    {
      status: "Active Combat",
      localTeam: [{ id: "u1", health: 100, reps: 0 }],
      opponentTeam: [{ id: "u2", health: 100, reps: 0 }],
      surrenderedBy: "u1",
      createdAtMs: t0,
    },
    t0 + 3_000
  ),
  "allows settle on surrender"
);

const sanitized = sanitizeBattlePlayerFromUser(
  "u1",
  { username: "RealHero", selectedClass: "Mage", currentLevel: 5, avatarName: "avatar_mage" },
  { id: "u1", name: "Hacker", health: 999999, maxHealth: 999999, reps: 500 }
);
// Lv5 Mage CP = floor((100+140+40)*1.4) = 392 => HP = 140 + 5*15 + floor(392*0.25) + 0 = 313
assert(
  sanitized.name === "RealHero"
    && sanitized.characterClass === "Mage"
    && sanitized.health === 313
    && sanitized.maxHealth === 313
    && sanitized.reps === 0,
  "battle player stats derived from server user doc with reps reset to 0"
);

// P0: fallback class must be a valid Swift CharacterClass ("Swordsman"), never "Warrior"
const fallbackClassPlayer = sanitizeBattlePlayerFromUser("u2", {}, {});
assert(
  fallbackClassPlayer.characterClass === "Swordsman",
  "missing class defaults to valid Swordsman"
);

// P0: server-stamped battles settle after >= 55s even while status is still Active Combat
assert(
  canSettlePvPBattle(
    {
      status: "Active Combat",
      localTeam: [{ id: "u1", health: 100, reps: 4 }],
      opponentTeam: [{ id: "u2", health: 90, reps: 2 }],
      createdAtMs: t0,
    },
    t0 + 56_000
  ),
  "allows timeout settle on Active Combat once >= 55s elapsed"
);
assert(
  !canSettlePvPBattle(
    {
      status: "Active Combat",
      localTeam: [{ id: "u1", health: 100, reps: 4 }],
      opponentTeam: [{ id: "u2", health: 90, reps: 2 }],
      createdAtMs: t0,
    },
    t0 + 20_000
  ),
  "blocks Active Combat settle before 55s when both teams alive"
);

// P0: doc ID validation blocks path traversal / slashes
assert(isValidDocId("abc_123-XYZ"), "valid doc id");
assert(!isValidDocId("a/b"), "reject slash in doc id");
assert(!isValidDocId("../secret"), "reject traversal in doc id");
assert(!isValidDocId(""), "reject empty doc id");

// P0: battle wipe detection for server-side auto-finish
assert(isBattleWiped([{ id: "u1", health: 50 }], [{ id: "u2", health: 0 }]), "opp wiped");
assert(isBattleWiped([{ id: "u1", health: 0 }], [{ id: "u2", health: 50 }]), "local wiped");
assert(!isBattleWiped([{ id: "u1", health: 10 }], [{ id: "u2", health: 10 }]), "both alive");

// P0: bot health strictly derived server-side from host level (never trusting 2000 HP)
assert(computeServerBotHealth(1) === 110, "level 1 bot health");
assert(computeServerBotHealth(5) === 150, "level 5 bot health");
assert(computeServerBotHealth(999) === 500, "bot health capped at 500");

// P0-2: Clan War battle type matches Swift BattleType.clanWar ("Clan War Battle") and guards legacy string
assert(CLAN_WAR_BATTLE_TYPE === "Clan War Battle", "Clan War battle type must match Swift BattleType.clanWar");
assert(isClanWarBattleType("Clan War Battle"), "accepts canonical Clan War Battle");
assert(isClanWarBattleType("Clan War"), "accepts legacy Clan War string");
assert(!isClanWarBattleType("1v1 Duel"), "rejects 1v1 Duel");

// P2-1: PvE loot drops never return an already-owned item as a fake new drop
const sampleLoot = ["arm_com_1", "arm_com_2", "arm_rar_1"];
assert(
  pickUnownedLootDrop(sampleLoot, "com", ["arm_com_1"], () => 0) === "arm_com_2",
  "skips already-owned item in target rarity"
);
assert(
  pickUnownedLootDrop(sampleLoot, "com", ["arm_com_1", "arm_com_2"], () => 0) === "arm_rar_1",
  "falls back to another unowned item when target rarity is fully owned"
);
assert(
  pickUnownedLootDrop(sampleLoot, "com", ["arm_com_1", "arm_com_2", "arm_rar_1"], () => 0) === null,
  "returns null when player already owns every item in the loot pool"
);

// Leaderboards: deterministic global, PvP 1v1, and per-class sorting with tie-breakers
assert(
  effectiveGlobalLevel({
    currentLevel: 4,
    progressions: { Archer: { level: 12 }, Mage: { level: 2 } },
  }) === 12,
  "effectiveGlobalLevel uses max across currentLevel and progressions"
);
assert(
  effectiveClassTrophies({ selectedClass: "Archer", pvpTrophies: 320 }, "Archer") === 320,
  "effectiveClassTrophies falls back to pvpTrophies for active class when classTrophies missing"
);
assert(
  effectiveClassTrophies({ selectedClass: "Archer", pvpTrophies: 320 }, "Mage") === 0,
  "effectiveClassTrophies does not leak active pvpTrophies to another class"
);

const globalSorted = sortGlobalLeaderboard([
  { id: "b", currentLevel: 10, stats: { totalSquats: 100 }, pvpTrophies: 50 },
  { id: "a", currentLevel: 10, stats: { totalSquats: 250 }, pvpTrophies: 10 },
  { id: "c", currentLevel: 12, stats: { totalSquats: 10 }, pvpTrophies: 0 },
]);
assert(
  globalSorted.map((p) => p.id).join(",") === "c,a,b",
  "global sort orders by max level, then totalReps, then pvpTrophies"
);

const pvpSorted = sortPvpLeaderboard([
  { id: "u1", pvpTrophies: 500, pvpWins: 4, currentLevel: 8 },
  { id: "u2", pvpTrophies: 500, pvpWins: 9, currentLevel: 5 },
  { id: "u3", pvpTrophies: 700, pvpWins: 2, currentLevel: 3 },
]);
assert(
  pvpSorted.map((p) => p.id).join(",") === "u3,u2,u1",
  "pvp sort orders by pvpTrophies then pvpWins"
);

const classSorted = sortClassLeaderboard(
  [
    { id: "m1", selectedClass: "Mage", classTrophies: { Archer: 0 }, progressions: { Archer: { level: 2, totalReps: 40 } } },
    { id: "m2", selectedClass: "Archer", classTrophies: { Archer: 0 }, progressions: { Archer: { level: 6, totalReps: 120 } } },
    { id: "m3", selectedClass: "Archer", classTrophies: { Archer: 180 }, progressions: { Archer: { level: 3, totalReps: 50 } } },
  ],
  "Archer"
);
assert(
  classSorted.map((p) => p.id).join(",") === "m3,m2,m1",
  "class sort orders by classTrophies then class level then class reps"
);

console.log("battleHelpers.test.ts: OK");
