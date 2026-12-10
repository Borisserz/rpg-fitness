import * as fs from "node:fs";
import * as path from "node:path";
import {
  EARLY_SURRENDER_MIN_ELAPSED_MS,
  EARLY_SURRENDER_MIN_STRIKES,
  isEarlyWinTradeSurrender,
  mergeLeaderboardPlayers,
  sortClassLeaderboard,
  sortGlobalLeaderboard,
} from "./battleHelpers";
import {
  isMatchmakingPushAllowed,
  MATCHMAKING_PUSH_COOLDOWN_MS,
} from "./matchmakingHelpers";
import {
  nextWorldBossTemplateId,
  pveBossReward,
  WORLD_BOSS_ROTATION,
} from "./rewardFacts";

function assert(cond: boolean, msg: string) {
  if (!cond) throw new Error(msg);
}

// ============================================================================
// P1-1: onMatchmakingTicketCreated push & read spam cooldown helper
// ============================================================================
{
  const now = 1_700_000_100_000;
  assert(MATCHMAKING_PUSH_COOLDOWN_MS === 60_000, "matchmaking push cooldown must be 60s");
  assert(isMatchmakingPushAllowed(null, now) === true, "first push (null) allowed");
  assert(isMatchmakingPushAllowed(undefined, now) === true, "first push (undefined) allowed");
  assert(isMatchmakingPushAllowed(0, now) === true, "first push (0) allowed");
  assert(isMatchmakingPushAllowed(now - 1_000, now) === false, "blocked 1s after previous push");
  assert(isMatchmakingPushAllowed(now - 59_999, now) === false, "blocked at 59.999s");
  assert(isMatchmakingPushAllowed(now - 60_000, now) === true, "allowed at exact 60s");
  assert(isMatchmakingPushAllowed(now - 120_000, now) === true, "allowed after 120s");
  assert(isMatchmakingPushAllowed(now + 5_000, now) === false, "future timestamp blocked");
}

// ============================================================================
// P1-2: Hardened early-surrender win-trade bypass (elapsed < 15s || totalStrikes < 3)
// ============================================================================
{
  const t0 = 1_700_000_000_000;
  assert(EARLY_SURRENDER_MIN_ELAPSED_MS === 15_000, "early surrender min elapsed is 15s");
  assert(EARLY_SURRENDER_MIN_STRIKES === 3, "early surrender min strikes is 3");

  // Delayed-resolve bypass: surrender at t=1s with 0 strikes, wait until t=16s -> STILL blocked
  assert(
    isEarlyWinTradeSurrender(
      {
        surrenderedBy: "u1",
        createdAtMs: t0,
        strikeCounts: { u1: 0, u2: 0 },
        localTeam: [{ id: "u1", reps: 0 }],
        opponentTeam: [{ id: "u2", reps: 0 }],
      },
      t0 + 16_000
    ) === true,
    "surrender with 0 strikes after 16s must still be flagged as early win-trade"
  );

  // Delayed-resolve bypass with 2 strikes (< 3) after 40s -> STILL blocked
  assert(
    isEarlyWinTradeSurrender(
      {
        surrenderedBy: "u1",
        createdAtMs: t0,
        strikeCounts: { u1: 1, u2: 1 },
        localTeam: [{ id: "u1", reps: 1 }],
        opponentTeam: [{ id: "u2", reps: 1 }],
      },
      t0 + 40_000
    ) === true,
    "surrender with 2 total strikes after 40s must still be flagged as early win-trade"
  );

  // Fast surrender (< 15s) even with >= 3 strikes -> STILL blocked
  assert(
    isEarlyWinTradeSurrender(
      {
        surrenderedBy: "u1",
        createdAtMs: t0,
        strikeCounts: { u1: 2, u2: 2 },
        localTeam: [{ id: "u1", reps: 2 }],
        opponentTeam: [{ id: "u2", reps: 2 }],
      },
      t0 + 14_999
    ) === true,
    "surrender before 15s with 4 strikes must still be flagged as early win-trade"
  );

  // Legitimate surrender: >= 15s elapsed AND >= 3 total strikes -> allowed
  assert(
    isEarlyWinTradeSurrender(
      {
        surrenderedBy: "u1",
        createdAtMs: t0,
        strikeCounts: { u1: 2, u2: 1 },
        localTeam: [{ id: "u1", reps: 2 }],
        opponentTeam: [{ id: "u2", reps: 1 }],
      },
      t0 + 15_000
    ) === false,
    "surrender at >= 15s with >= 3 total strikes must be allowed"
  );

  // Legitimate surrender counted via team reps when strikeCounts is empty
  assert(
    isEarlyWinTradeSurrender(
      {
        surrenderedBy: "u2",
        createdAtMs: t0,
        localTeam: [{ id: "u1", reps: 3 }],
        opponentTeam: [{ id: "u2", reps: 0 }],
      },
      t0 + 25_000
    ) === false,
    "surrender at >= 15s with >= 3 team reps must be allowed"
  );

  // Non-surrender battle is never flagged (unless earlySurrender already persisted)
  assert(
    isEarlyWinTradeSurrender(
      {
        surrenderedBy: null,
        createdAtMs: t0,
        strikeCounts: {},
      },
      t0 + 2_000
    ) === false,
    "non-surrender battle is not early win-trade"
  );
  assert(
    isEarlyWinTradeSurrender({ earlySurrender: true }, t0 + 60_000) === true,
    "persisted earlySurrender=true stays sticky symmetrically"
  );
}

// ============================================================================
// P1-3: mergeLeaderboardPlayers preserves high-trophy low-level players & dedupes
// ============================================================================
{
  const levelScan = [
    { id: "high_lvl_1", selectedClass: "Swordsman", currentLevel: 50, pvpTrophies: 100, classTrophies: { Swordsman: 100 }, progressions: { Swordsman: { level: 50, totalReps: 500 } } },
    { id: "shared_uid", selectedClass: "Swordsman", currentLevel: 30, pvpTrophies: 800, classTrophies: { Swordsman: 800 }, progressions: { Swordsman: { level: 30, totalReps: 300 } } },
  ];
  const trophyScan = [
    { id: "low_lvl_pvp_champ", selectedClass: "Swordsman", currentLevel: 3, pvpTrophies: 2400, classTrophies: { Swordsman: 2400 }, progressions: { Swordsman: { level: 3, totalReps: 40 } } },
    { id: "shared_uid", selectedClass: "Swordsman", currentLevel: 30, pvpTrophies: 800, classTrophies: { Swordsman: 800 }, progressions: { Swordsman: { level: 30, totalReps: 300 } } },
    { id: "", selectedClass: "Swordsman", currentLevel: 99, pvpTrophies: 9999 } as any,
  ];

  const merged = mergeLeaderboardPlayers(levelScan, trophyScan);
  assert(merged.length === 3, `expected 3 deduplicated players, got ${merged.length}`);
  assert(
    merged.map((p) => p.id).join(",") === "high_lvl_1,shared_uid,low_lvl_pvp_champ",
    "mergeLeaderboardPlayers dedupes by UID and skips invalid empty IDs"
  );

  // Class leaderboard ranks the low-level high-trophy champion #1
  const classRanked = sortClassLeaderboard(merged, "Swordsman");
  assert(
    classRanked[0].id === "low_lvl_pvp_champ",
    `expected low_lvl_pvp_champ #1 in Swordsman class leaderboard, got ${classRanked[0].id}`
  );

  // Global leaderboard still ranks highest level #1
  const globalRanked = sortGlobalLeaderboard(merged);
  assert(
    globalRanked[0].id === "high_lvl_1",
    `expected high_lvl_1 #1 in global leaderboard, got ${globalRanked[0].id}`
  );
}

// ============================================================================
// Source wiring checks in functions/src/index.ts (P1-1, P1-3, P2)
// ============================================================================
{
  const indexSrc = fs.readFileSync(path.join(__dirname, "../src/index.ts"), "utf8");

  const onCreateIdx = indexSrc.indexOf("export const onMatchmakingTicketCreated");
  const onCreateSlice = indexSrc.slice(onCreateIdx, onCreateIdx + 2000);
  assert(
    onCreateSlice.includes("isMatchmakingPushAllowed") && onCreateSlice.includes("fitrpg_rate_limits"),
    "onMatchmakingTicketCreated must enforce server-only per-creator push cooldown"
  );

  const fillBotsIdx = indexSrc.indexOf("export const fillTeammatesWithBots");
  const fillBotsSlice = indexSrc.slice(fillBotsIdx, fillBotsIdx + 3500);
  assert(
    fillBotsSlice.includes("isBot: true"),
    "fillTeammatesWithBots must set isBot: true on bot entries"
  );

  const lbIdx = indexSrc.indexOf("export const getLeaderboards");
  const lbSlice = indexSrc.slice(lbIdx, lbIdx + 4000);
  assert(
    lbSlice.includes('orderBy("pvpTrophies", "desc")') && lbSlice.includes("mergeLeaderboardPlayers"),
    "getLeaderboards must fetch pvpTrophies scan and merge with currentLevel scan"
  );

  const wbIdx = indexSrc.indexOf("export const processWorldBossCycle");
  const wbSlice = indexSrc.slice(wbIdx, wbIdx + 12000);
  assert(
    wbSlice.includes("nextWorldBossTemplateId(") && !wbSlice.includes("WORLD_BOSS_ROTATION[Math.floor(Math.random()"),
    "processWorldBossCycle must use deterministic nextWorldBossTemplateId instead of Math.random()"
  );
}

// ============================================================================
// Deterministic 18-boss World Boss rotation (nextWorldBossTemplateId)
// ============================================================================
{
  assert(
    WORLD_BOSS_ROTATION.length === 18,
    `expected 18 bosses in WORLD_BOSS_ROTATION, got ${WORLD_BOSS_ROTATION.length}`
  );
  assert(
    nextWorldBossTemplateId(undefined) === WORLD_BOSS_ROTATION[0],
    "undefined currentTemplateId defaults to WORLD_BOSS_ROTATION[0]"
  );
  assert(
    nextWorldBossTemplateId(null) === WORLD_BOSS_ROTATION[0],
    "null currentTemplateId defaults to WORLD_BOSS_ROTATION[0]"
  );
  assert(
    nextWorldBossTemplateId("") === WORLD_BOSS_ROTATION[0],
    "empty currentTemplateId defaults to WORLD_BOSS_ROTATION[0]"
  );
  assert(
    nextWorldBossTemplateId("unknown_boss_id") === WORLD_BOSS_ROTATION[0],
    "unknown currentTemplateId defaults to WORLD_BOSS_ROTATION[0]"
  );

  let current: string = WORLD_BOSS_ROTATION[0];
  const visited: string[] = [current];
  for (let i = 0; i < WORLD_BOSS_ROTATION.length - 1; i += 1) {
    const next = nextWorldBossTemplateId(current);
    assert(
      next === WORLD_BOSS_ROTATION[i + 1],
      `expected rotation[${i + 1}] (${WORLD_BOSS_ROTATION[i + 1]}) after ${current}, got ${next}`
    );
    visited.push(next);
    current = next;
  }
  assert(
    visited.length === 18 && new Set(visited).size === 18,
    "rotation must visit all 18 unique World Bosses sequentially"
  );
  assert(
    current === WORLD_BOSS_ROTATION[17],
    `expected final boss before wrap to be index 17 (${WORLD_BOSS_ROTATION[17]}), got ${current}`
  );
  assert(
    nextWorldBossTemplateId(current) === WORLD_BOSS_ROTATION[0],
    `expected index 17 (${current}) to wrap back to index 0 (${WORLD_BOSS_ROTATION[0]})`
  );
}

// ============================================================================
// All 23 Raid Bosses in PVE_BOSSES resolve cleanly through pveBossReward
// ============================================================================
{
  const raidBossIds = [
    "goblin_brute",
    "gorgon_behemoth",
    "ice_colossus",
    "volcanic_peak",
    "shadow_reaper",
    "ancient_dragon",
    "dark_lord",
    "crimson_vampire",
    "storm_leviathan",
    "iron_juggernaut",
    "cinder_hound",
    "frost_valkyrie",
    "venom_hydra",
    "bone_sovereign",
    "ember_warden",
    "void_architect",
    "obsidian_sentinel",
    "blight_colossus",
    "thunder_drake",
    "blood_baron",
    "glacier_wyrm",
    "forge_colossus",
    "abyssal_emperor",
  ] as const;
  assert(raidBossIds.length === 23, `expected 23 raid bosses, got ${raidBossIds.length}`);

  for (const bossId of raidBossIds) {
    const winRes = pveBossReward(bossId, true);
    assert(
      winRes.ok === true && winRes.xp > 0 && winRes.gold > 0 && winRes.lootChance > 0 && winRes.lootChance <= 0.35,
      `expected positive bounded reward for raid boss ${bossId}, got ${JSON.stringify(winRes)}`
    );
    const lossRes = pveBossReward(bossId, false);
    assert(
      lossRes.ok === true && lossRes.xp === 0 && lossRes.gold === 0 && lossRes.lootChance === 0,
      `expected zero reward on loss for raid boss ${bossId}, got ${JSON.stringify(lossRes)}`
    );
  }

  const unknownRes = pveBossReward("nonexistent_raid_boss", true);
  assert(
    unknownRes.ok === false && unknownRes.reason === "unknown_boss",
    `expected unknown_boss for nonexistent raid boss, got ${JSON.stringify(unknownRes)}`
  );
}

console.log("wave3Fixes.test.ts: ALL PASSED");
