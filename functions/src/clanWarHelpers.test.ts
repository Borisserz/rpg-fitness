import {
  CLAN_WAR_ACTIVE_SECONDS,
  CLAN_WAR_BOT_CLAN_ID,
  CLAN_WAR_BOT_CLAN_NAME,
  CLAN_WAR_SEARCH_SECONDS,
  buildActiveWarVsBot,
  buildActiveWarVsOpponent,
  buildSearchingWar,
  canReuseActiveClanWarBattle,
  canUpdateOpponentClanWarScore,
  clampClanTrophiesAfterWar,
  computeBotWarScoreIncrement,
  isBotClanId,
  shouldAssignBotAfterSearch,
  shouldSkipBotScoreUpdate,
} from "./clanWarHelpers";

function assert(cond: boolean, msg: string) {
  if (!cond) throw new Error(msg);
}

assert(CLAN_WAR_SEARCH_SECONDS === 45, "search window 45s");
assert(CLAN_WAR_ACTIVE_SECONDS === 24 * 3600, "active lasts 24h");
assert(isBotClanId("bot_shadowfiend") === true, "bot_ prefix");
assert(isBotClanId("bot_abc") === true, "bot_abc");
assert(isBotClanId("clan_real") === false, "human clan");
assert(isBotClanId(null) === false, "null not bot");

const nowSec = 1_700_000_000;
const searching = buildSearchingWar(nowSec);
assert(searching.phase === "searching", "searching phase");
assert(searching.opponentClanId === null, "no opponent while searching");
assert(searching.phaseEndsAtSeconds === nowSec + CLAN_WAR_SEARCH_SECONDS, "search ends");

const vsHuman = buildActiveWarVsOpponent(nowSec, "clan_abc", "Rivals");
assert(vsHuman.phase === "active", "human match starts active");
assert(vsHuman.opponentClanId === "clan_abc", "opp id");
assert(vsHuman.opponentClanName === "Rivals", "opp name");
assert(vsHuman.phaseEndsAtSeconds === nowSec + CLAN_WAR_ACTIVE_SECONDS, "active end");
assert(vsHuman.myClanScore === 0 && vsHuman.opponentClanScore === 0, "scores zero");

const vsBot = buildActiveWarVsBot(nowSec);
assert(vsBot.phase === "active", "bot war starts active");
assert(vsBot.opponentClanId === CLAN_WAR_BOT_CLAN_ID, "bot id");
assert(vsBot.opponentClanName === CLAN_WAR_BOT_CLAN_NAME, "bot name");
assert(isBotClanId(vsBot.opponentClanId) === true, "bot id detector");

assert(
  shouldAssignBotAfterSearch({ phase: "searching", phaseEndsAtMs: nowSec * 1000 }, nowSec * 1000 + 1) === true,
  "timed out searching → bot"
);
assert(
  shouldAssignBotAfterSearch({ phase: "searching", phaseEndsAtMs: nowSec * 1000 + 5000 }, nowSec * 1000) === false,
  "still waiting"
);
assert(
  shouldAssignBotAfterSearch({ phase: "active", phaseEndsAtMs: 0 }, 999) === false,
  "not searching"
);

// Ending wars must not also receive bot score increments in the same batch.
assert(shouldSkipBotScoreUpdate("clan_1", new Set(["clan_1", "clan_2"])) === true, "ending skipped");
assert(shouldSkipBotScoreUpdate("clan_3", new Set(["clan_1"])) === false, "ongoing kept");

// Bot war scoring scales realistically with clan size and caps cleanly (beatable!)
assert(computeBotWarScoreIncrement(3, 900, () => 0.05) === 0, "bot stops scoring at clan-size cap");
assert(computeBotWarScoreIncrement(5, 0, () => 0.9) === 0, "bot stays quiet on most 5-min ticks");
const botHit = computeBotWarScoreIncrement(5, 0, () => 0.05);
assert(botHit >= 10 && botHit <= 35, "bot scores 10..35 on active tick");

// Trophies never go negative
assert(clampClanTrophiesAfterWar(10, false, false) === 0, "loss clamps trophies at 0");
assert(clampClanTrophiesAfterWar(100, true, false) === 150, "win adds 50 trophies");
assert(clampClanTrophiesAfterWar(100, false, true) === 100, "tie preserves trophies");

// Guard opponent activeWar writes so finished/mismatched wars are never resurrected with partial fields
assert(
  canUpdateOpponentClanWarScore({ phase: "active", opponentClanId: "clan_a" }, "clan_a", 100) === true,
  "updates active opponent matched against attacker clan"
);
assert(
  canUpdateOpponentClanWarScore(undefined, "clan_a", 100) === false,
  "skips opponent whose activeWar was already cleared by cron"
);
assert(
  canUpdateOpponentClanWarScore({ phase: "searching", opponentClanId: null }, "clan_a", 100) === false,
  "skips opponent in searching phase"
);
assert(
  canUpdateOpponentClanWarScore({ phase: "active", opponentClanId: "clan_other" }, "clan_a", 100) === false,
  "skips opponent fighting a different clan"
);
assert(
  canUpdateOpponentClanWarScore({ phase: "active", opponentClanId: "clan_a" }, "clan_a", 0) === false,
  "skips when scoreToAdd is 0"
);

// Sprint 2: reuse active unfinished Clan War battle within 90s to block parallel spam
{
  const nowMs = 1_700_000_000_000;
  assert(
    canReuseActiveClanWarBattle(
      {
        status: "Active Combat",
        clanId: "clan_a",
        createdByServer: true,
        participantUids: ["u1"],
        clanWarAttackClaimedBy: {},
      },
      "u1",
      "clan_a",
      nowMs - 30_000,
      nowMs
    ) === true,
    "reuses active unfinished battle within 90s"
  );
  assert(
    canReuseActiveClanWarBattle(
      {
        status: "Finished",
        clanId: "clan_a",
        createdByServer: true,
        participantUids: ["u1"],
      },
      "u1",
      "clan_a",
      nowMs - 30_000,
      nowMs
    ) === false,
    "does not reuse finished battle"
  );
  assert(
    canReuseActiveClanWarBattle(
      {
        status: "Active Combat",
        clanId: "clan_a",
        createdByServer: true,
        participantUids: ["u1"],
        clanWarAttackClaimedBy: { u1: true },
      },
      "u1",
      "clan_a",
      nowMs - 30_000,
      nowMs
    ) === false,
    "does not reuse already claimed battle"
  );
  assert(
    canReuseActiveClanWarBattle(
      {
        status: "Active Combat",
        clanId: "clan_a",
        createdByServer: true,
        participantUids: ["u1"],
      },
      "u1",
      "clan_a",
      nowMs - 95_000,
      nowMs
    ) === false,
    "does not reuse expired battle older than 90s"
  );
}

console.log("clanWarHelpers.test.ts OK");
