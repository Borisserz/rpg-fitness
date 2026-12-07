#!/bin/bash
# Safe FitRPG deploy for shared project serzhanovich-ecosystem-ce700.
# Never wipes sibling functions (Wardrobe, WorkoutTracker, FoodTracker, Yoga, Autora)
# and refuses to deploy rules/indexes if sibling blocks are missing.
set -euo pipefail

PROJECT="${FIREBASE_PROJECT:-serzhanovich-ecosystem-ce700}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

echo "Running ecosystem safety preflight checks..." >&2
python3 - <<'PY'
import json, pathlib, sys

rules = pathlib.Path("firestore.rules").read_text()
required_rule_markers = [
    "match /users/",
    "match /reports/",
    "match /shared_workouts/",
    "match /legendary_routines/",
    "match /explore_programs/",
    "match /premium_recipes/",
    "match /academy_categories/",
    "match /diets/",
    "match /fasting_plans/",
    "match /custom_barcodes/",
    "match /global_community_foods/",
    "match /yoga_users/",
    "match /yoga_leaderboard/",
    "match /tryon_jobs/",
    "match /garments/",
    "match /tryon_cache/",
    "match /autora_listings/",
    "match /autora_users/",
    "match /autora_messages/",
    "match /autora_chats/",
    "match /autora_favorites/",
    "match /autora_saved_searches/",
    "match /autora_reports/",
    "match /autora_blocks/",
    "match /autora_fx/",
    "match /autora_bumps/",
    "match /autora_deferred/",
    "match /autora_owned/",
    "match /autora_vin_reports/",
    "match /autora_search_hits/",
    "match /clans/",
    "match /battles/",
    "match /world_bosses/",
    "match /matchmaking/",
    "match /fitrpg_reports/",
    "match /pve_sessions/",
]
missing_rules = [m for m in required_rule_markers if m not in rules]
if missing_rules:
    print(f"ABORT: firestore.rules is missing sibling ecosystem blocks: {missing_rules}", file=sys.stderr)
    sys.exit(1)

indexes_data = json.loads(pathlib.Path("firestore.indexes.json").read_text())
indexes_list = indexes_data.get("indexes", [])
if len(indexes_list) < 13:
    print(f"ABORT: firestore.indexes.json has only {len(indexes_list)} indexes (expected >= 13).", file=sys.stderr)
    sys.exit(1)
groups = {idx.get("collectionGroup") for idx in indexes_list}
required_groups = {"autora_listings", "autora_messages", "attackers", "clans", "matchmaking", "users"}
missing_groups = sorted(required_groups - groups)
if missing_groups:
    print(f"ABORT: firestore.indexes.json is missing sibling ecosystem indexes: {missing_groups}", file=sys.stderr)
    sys.exit(1)

print("Preflight checks passed: all sibling ecosystem blocks present.", file=sys.stderr)
PY

echo "Building and testing functions..." >&2
npm --prefix functions test

ONLY=$(python3 - <<'PY'
import json, subprocess, sys

# FitRPG-only exports. NEVER include shared Food/Workout functions (vertexProxy, imageProxy,
# deleteAccount, moderateSharedWorkout) or Wardrobe/Autora/Yoga functions here.
# Note: onReportCreated is shared with WorkoutTracker; deploy it separately only after verifying
# WorkoutTracker compatibility.
exports = [
    "matchmakeClanWar",
    "cancelClanWarSearch",
    "processClanWarPhases",
    "startClanWarBattle",
    "recordClanWarAttack",
    "attackWorldBoss",
    "processWorldBossCycle",
    "sendFriendRequest",
    "searchPlayers",
    "inviteToTeam3v3",
    "acceptFriendRequest",
    "declineFriendRequest",
    "removeFriend",
    "acceptFriendDuel",
    "declineFriendDuel",
    "declineTeamInvite",
    "joinTeam",
    "leaveTeamMatchmaking",
    "matchWithOpponent",
    "fillTeammatesWithBots",
    "triggerOpponentBotFallback",
    "onMatchmakingTicketCreated",
    "equipItem",
    "purchaseItem",
    "allocateStatPoint",
    "startPvEBattle",
    "resolvePvEBattle",
    "resolvePvPBattle",
    "awardActivityRewards",
    "adjustEnergy",
    "claimClanBossCycleReward",
    "depositClanGold",
    "activateClanBuff",
    "createClan",
    "joinClan",
    "leaveClan",
    "kickClanMember",
    "setClanMemberRole",
    "updateClanDescription",
    "addClanReps",
    "disbandClan",
    "recordBattleRep",
    "tickBotCombat",
    "moderateFitRPGProfile",
    "moderateFitRPGClan",
    "createFitRPGHero",
    "switchFitRPGClass",
    "updateFitRPGUsername",
    "submitFitRPGReport",
    "cleanupFitRPGAccount",
    "getLeaderboards",
    "getPublicProfiles",
]
shared_excluded = {
    "vertexProxy",
    "imageProxy",
    "deleteAccount",
    "moderateSharedWorkout",
    "onReportCreated",
}
built_exports = set(json.loads(subprocess.check_output(
    ["node", "-e", "console.log(JSON.stringify(Object.keys(require('./functions/lib/index.js'))))"],
    text=True,
)))
unknown = sorted(built_exports - set(exports) - shared_excluded)
if unknown:
    print(f"ABORT: Unclassified exports in functions/lib/index.js: {unknown}. Add to deploy-fitrpg-safe.sh.", file=sys.stderr)
    sys.exit(1)
missing = sorted(set(exports) - built_exports)
if missing:
    print(f"ABORT: Expected FitRPG exports missing from build: {missing}", file=sys.stderr)
    sys.exit(1)
print(",".join(f"functions:{n}" for n in exports))
PY
)

echo "Deploying merged rules + indexes + targeted FitRPG functions to $PROJECT..." >&2
FITRPG_SAFE_DEPLOY=1 firebase deploy --non-interactive --project "$PROJECT" --only "firestore:rules,firestore:indexes,$ONLY"
echo "Done." >&2
