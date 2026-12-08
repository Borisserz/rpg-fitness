#!/bin/bash
# Safe FitRPG deploy for shared project serzhanovich-ecosystem-ce700.
# Never wipes sibling functions (Wardrobe, WorkoutTracker, FoodTracker, Yoga, Autora)
# and refuses to deploy rules/indexes if sibling blocks are missing.
#
# Usage:
#   ./scripts/deploy-fitrpg-safe.sh
#   ./scripts/deploy-fitrpg-safe.sh --hotfix fn1,fn2
#   ./scripts/deploy-fitrpg-safe.sh --dry-run [--hotfix fn1,fn2]
set -euo pipefail

PROJECT="${FIREBASE_PROJECT:-serzhanovich-ecosystem-ce700}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

HOTFIX_FUNCS=""
DRY_RUN=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --hotfix)
      if [[ $# -lt 2 || -z "${2:-}" ]]; then
        echo "ABORT: --hotfix requires a comma-separated list of FitRPG function names." >&2
        exit 1
      fi
      HOTFIX_FUNCS="$2"
      shift 2
      ;;
    --hotfix=*)
      HOTFIX_FUNCS="${1#--hotfix=}"
      if [[ -z "$HOTFIX_FUNCS" ]]; then
        echo "ABORT: --hotfix= requires a comma-separated list of FitRPG function names." >&2
        exit 1
      fi
      shift
      ;;
    --dry-run)
      DRY_RUN=1
      shift
      ;;
    -h|--help)
      echo "Usage: $0 [--hotfix fn1,fn2] [--dry-run]" >&2
      exit 0
      ;;
    *)
      echo "ABORT: Unknown argument: $1" >&2
      echo "Usage: $0 [--hotfix fn1,fn2] [--dry-run]" >&2
      exit 1
      ;;
  esac
done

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

BATCHES=$(HOTFIX_FUNCS="$HOTFIX_FUNCS" python3 - <<'PY'
import json, os, subprocess, sys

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
    "onFitRPGReportCreated",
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

CHUNK_SIZE = 15
hotfix_raw = os.environ.get("HOTFIX_FUNCS", "").strip()
if hotfix_raw:
    requested = [fn.strip() for fn in hotfix_raw.split(",") if fn.strip()]
    if not requested:
        print("ABORT: --hotfix list is empty.", file=sys.stderr)
        sys.exit(1)
    # Deduplicate while preserving order
    seen = set()
    target_funcs = []
    for fn in requested:
        if fn not in seen:
            seen.add(fn)
            target_funcs.append(fn)
    forbidden = [fn for fn in target_funcs if fn in shared_excluded]
    if forbidden:
        print(f"ABORT: Refusing to hotfix shared ecosystem function(s): {forbidden}", file=sys.stderr)
        sys.exit(1)
    not_allowed = [fn for fn in target_funcs if fn not in set(exports)]
    if not_allowed:
        print(f"ABORT: Function(s) not in FitRPG-only allowlist: {not_allowed}", file=sys.stderr)
        sys.exit(1)
else:
    target_funcs = exports

for i in range(0, len(target_funcs), CHUNK_SIZE):
    chunk = target_funcs[i:i + CHUNK_SIZE]
    print(",".join(f"functions:{n}" for n in chunk))
PY
)

FUNC_BATCHES=()
while IFS= read -r line; do
  [[ -n "$line" ]] && FUNC_BATCHES+=("$line")
done <<< "$BATCHES"

if [[ -n "$HOTFIX_FUNCS" ]]; then
  echo "Deploying targeted FitRPG hotfix (${#FUNC_BATCHES[@]} batch(es)) to $PROJECT..." >&2
else
  echo "Deploying merged Firestore rules + indexes to $PROJECT..." >&2
  if [[ "$DRY_RUN" -eq 1 ]]; then
    echo "[DRY-RUN] FITRPG_SAFE_DEPLOY=1 firebase deploy --non-interactive --project \"$PROJECT\" --only \"firestore:rules,firestore:indexes\"" >&2
  else
    FITRPG_SAFE_DEPLOY=1 firebase deploy --non-interactive --project "$PROJECT" --only "firestore:rules,firestore:indexes"
  fi
  echo "Deploying ${#FUNC_BATCHES[@]} batched FitRPG function chunk(s) (max 15/chunk) to $PROJECT..." >&2
fi

batch_num=0
for batch in "${FUNC_BATCHES[@]}"; do
  batch_num=$((batch_num + 1))
  echo "Deploying function batch $batch_num/${#FUNC_BATCHES[@]}..." >&2
  if [[ "$DRY_RUN" -eq 1 ]]; then
    echo "[DRY-RUN] FITRPG_SAFE_DEPLOY=1 firebase deploy --non-interactive --project \"$PROJECT\" --only \"$batch\"" >&2
  else
    FITRPG_SAFE_DEPLOY=1 firebase deploy --non-interactive --project "$PROJECT" --only "$batch"
  fi
done

echo "Done." >&2
