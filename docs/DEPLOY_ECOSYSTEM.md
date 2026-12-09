# FitRPG Deploy Checklist (Shared Ecosystem `serzhanovich-ecosystem-ce700`)

Short checklist before deploying Firebase changes from `rpg-fitness`.

## Cloud Functions

- **ALWAYS deploy via [`scripts/deploy-fitrpg-safe.sh`](../scripts/deploy-fitrpg-safe.sh).** Full deploys automatically batch FitRPG Cloud Functions into chunks of 15 per `firebase deploy` invocation to avoid GCP `WriteRequestsPerMinute` 429 quota errors.
- **NEVER run bare `firebase deploy --only functions`, `firestore:rules`, or `firestore:indexes` from `rpg-fitness`.** `firebase.json` enforces `node scripts/check-safe-deploy.js` as a `predeploy` hook on both `functions` and `firestore`, blocking deploys without `FITRPG_SAFE_DEPLOY=1`. Live `codebase: "default"` also hosts Wardrobe/Stylist (`tryonWorker`, `tagGarment`, `stylistChat`, `stylistSuggest`, `deleteUserData`) and shared Food/Workout functions (`vertexProxy`, `imageProxy`, `deleteAccount`, `moderateSharedWorkout`, `onReportCreated`). Local copies of `vertexProxy` / `moderateSharedWorkout` in this repo are legacy reference stubs and MUST NOT be deployed from here.
- **For single-function hotfixes:** `./scripts/deploy-fitrpg-safe.sh --hotfix recordClanWarAttack,triggerOpponentBotFallback` (validates every function is in the FitRPG-only allowlist and blocks shared ecosystem functions).
- **Test with the emulator when possible:** `firebase emulators:start --only functions,firestore` before production deploy.

## Firestore Rules & Indexes

- **`scripts/deploy-fitrpg-safe.sh` runs preflight checks** refusing deploy if any sibling ecosystem block (`users`, `reports`, `shared_workouts`, `premium_recipes`, `yoga_users`, `tryon_jobs`, `garments`, `autora_*`, `clans`, `battles`, `world_bosses`, `matchmaking`, `fitrpg_reports`) is missing.
- Keep all 13 live composite indexes synced in `firestore.indexes.json` (including `autora_*`, `attackers`, `clans`, `matchmaking`, and `users`).

## General

- Never deploy from a dirty worktree without reviewing `git diff functions/ firestore.rules firestore.indexes.json`.
- After deploy, smoke-test: friends (accept/decline), clan war start/score, equip item, world boss, and App Check token validation logs.
