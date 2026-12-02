# FitRPG — Cloud Functions Gen 2 & Isolated Codebase Migration Plan

## Context
The shared Firebase project `serzhanovich-ecosystem-ce700` hosts 8 apps (`rpg-tracker`, `FoodTracker2026`, `WorkoutTracker`, `Stepper`, `Yoga`, `Wardrobe`, `Autora`, `CoolAV.by`).
Currently, FitRPG Cloud Functions live in `functions/src/index.ts` under the default codebase (`"codebase": "default"`) alongside 5 shared ecosystem functions (`vertexProxy`, `imageProxy`, `deleteAccount`, `moderateSharedWorkout`, `onReportCreated`). Most FitRPG callables/schedules use Gen 1 (`firebase-functions/v1`).

## Goals
1. Isolate FitRPG deploys into `"codebase": "fitrpg"` in `firebase.json` so `firebase deploy --only functions:fitrpg` can **never** delete or overwrite sibling app functions.
2. Migrate FitRPG callables and scheduled jobs from Gen 1 (`functions.https.onCall`, `functions.pubsub.schedule`) to Gen 2 (`firebase-functions/v2/https`, `firebase-functions/v2/scheduler`) for Cloud Run concurrency, lower cold starts, and longer support lifecycle.

## Pre-Migration Requirements
1. **Move the 5 shared functions** (`vertexProxy`, `imageProxy`, `deleteAccount`, `moderateSharedWorkout`, `onReportCreated`) into a dedicated ecosystem-admin repo or sibling codebase (`"codebase": "ecosystem-core"`) and verify live traffic before removing them from `rpg-fitness/functions/src/index.ts`.
2. **Audit `scripts/deploy-fitrpg-safe.sh`** — keep using explicit `functions:<name>` targets until the codebase split is complete.

## Step-by-Step Migration (Zero-Downtime)
1. **Update `firebase.json`:**
   ```json
   {
     "functions": [
       {
         "source": "functions",
         "codebase": "fitrpg",
         "runtime": "nodejs22",
         "predeploy": ["npm --prefix \"$RESOURCE_DIR\" run build"]
       }
     ]
   }
   ```
2. **Replace `fitRpgOnCall` wrapper in `functions/src/index.ts`:**
   - Replace `functions.runWith({ enforceAppCheck: true }).https.onCall((data, context) => ...)` with:
     ```ts
     import { onCall, HttpsError } from "firebase-functions/v2/https";
     export function fitRpgOnCall<T = any>(
       handler: (data: T, auth: { uid: string; token: any } | undefined) => Promise<any>
     ) {
       return onCall({ enforceAppCheck: true, region: "us-central1", memory: "256MiB", concurrency: 40 }, async (request) => {
         return handler(request.data as T, request.auth);
       });
     }
     ```
   - Migrate `processClanWarPhases` and `processWorldBossCycle` to `onSchedule({ schedule: "...", timeZone: "UTC", region: "us-central1" }, async () => ...)`.
3. **Gen 1 → Gen 2 Cutover Rule:**
   - Firebase does **not** allow in-place upgrade of an existing Gen 1 function name to Gen 2 without deleting the Gen 1 function first (brief ~15–30s window per function) OR deploying under v2 names with a transitional client release.
   - Recommended rollout during low-traffic window (03:00 UTC):
     1. Run `npm --prefix functions test` (all unit tests pass).
     2. Delete & redeploy non-critical callables first (`getPublicProfiles`, `searchPlayers`, `getLeaderboards`).
     3. Delete & redeploy economy/combat callables in small groups (5 functions at a time) and smoke-test on TestFlight immediately.
     4. Migrate scheduled crons (`processClanWarPhases`, `processWorldBossCycle`) last.
4. **Verify Ecosystem Safety:**
   - Run `firebase functions:list --project serzhanovich-ecosystem-ce700` after each batch and confirm all sibling functions (`food*`, `autora*`, `yoga*`, `wardrobe*`, `vertexProxy`, `imageProxy`) remain `ACTIVE` and untouched.
