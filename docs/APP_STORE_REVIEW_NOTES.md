# App Store Review Notes — FitRPG

Paste into App Store Connect → App Review Information → Notes.

---

## How to review

1. Launch the app — **no demo account or login credentials are required**. FitRPG automatically creates an instant guest session via Firebase Anonymous Auth so every core feature can be tested right away.
2. Step through the 5-slide Tavern onboarding (or tap **Skip**) and select a hero class (**Archer / Squats**, **Mage / Push-ups**, **Swordsman / Pull-ups**, or **Healer / Dips**).
3. An **active internet connection** is required for cloud profile sync, Arena matchmaking, Clans, World Boss raids, and Leaderboards.

## Sign-in

- **Instant Guest Mode:** Automatic Firebase Anonymous Auth on first launch (no paywall or mandatory registration).
- **Optional Cloud Linking:** Users may optionally link **Sign in with Apple** or **Continue with Google** during onboarding or anytime later in **Profile → Settings → Account & Cloud Save** to preserve progress across iPhone and iPad.

## On-Device Camera Rep Tracking (Vision)

- FitRPG uses Apple's **Vision** framework (`VNDetectHumanBodyPoseRequest`) strictly on-device to detect body landmarks and count reps for squats, push-ups, pull-ups, and dips.
- **Zero video upload:** Camera frames never leave the device and are never recorded, stored, or transmitted to any server.
- **Graceful permission handling:** If camera access is denied, the training view displays a clear explanation with a direct button to open iOS Settings.

## Optional Apple Health (HealthKit) Sync

- Strictly **optional** and **read-only** (Steps, Active Energy Burned, and Workouts).
- **Never prompted on launch:** HealthKit authorization is only requested when the user explicitly opens **Profile → Settings → Apple Health Sync** (or the Health sync screen) and taps to enable it.
- FitRPG **never writes** to Apple Health. Raw HealthKit samples are **never stored on external servers** — daily totals are processed transiently solely to award in-game hero XP and gold.
- Apple Health data is **never** used for advertising, marketing, or third-party analytics.

## Multiplayer, Matchmaking & Game Modes

- **1v1 Duels & 3v3 Co-op Arena:** Matchmaking searches for real online players first. If no live human opponent is available within ~10 seconds, the backend automatically backfills empty slots with balanced bot opponents so reviewers can always test full battles end-to-end without waiting for another human player.
- **Clans & Clan Wars:** Players can create or join clans and start Clan Wars (~45-second search with automatic shadow-clan pairing if no opponent clan is queued).
- **World Boss Raids, Dungeons & 40 Fitness Islands:** Cooperative server-wide World Boss events, solo Dungeon runs, and a 40-island campaign map with Royal Armory equipment and Constellation skill trees.

## User-Generated Content & Safety (Guideline 1.2)

- **Preventive filtering:** Usernames, clan names, and clan descriptions are checked by profanity and external-link filters on both client and server.
- **In-app Report & Block:** Available across **Arena**, **Leaderboards**, **Friends**, **Clans**, **Team Lobby**, and **World Boss**. Blocking a user immediately hides their profile/messages locally and syncs to the user's private block list (`fitrpg_blocked`).
- **Auto-quarantine:** Any reported player content or clan reaching **3 unique reports** is automatically hidden pending review.
- **Moderation SLA:** All reported objectionable content and abusive accounts are reviewed and acted upon within **24 hours** (content removal and account suspension/ban).

## Account Deletion (Guideline 5.1.1(v))

- **Path:** **Profile → Settings → Account & Cloud Save → Delete Account** (two-step confirmation).
- Deletes FitRPG character data, handles **Sign in with Apple token revocation**, and performs server-side Firebase Auth cleanup for FitRPG-only accounts.

## Analytics, Diagnostics, Push & Privacy Nutrition Labels

- Uses **Firebase Analytics (`FirebaseAnalyticsCore`)** without IDFA/AdSupport (no App Tracking Transparency prompt required; `NSPrivacyTracking = false`) and **Firebase Crashlytics** for crash diagnostics.
- **`UIBackgroundModes = remote-notification` (Guideline 2.5.4):** Used solely for Firebase Cloud Messaging push delivery (incoming friend duel invites, 3v3 team invites, Clan War phase alerts, and World Boss respawn/raid notifications).
- **App Store Connect Privacy Nutrition Labels note:** Labels match `PrivacyInfo.xcprivacy` (`NSPrivacyTracking = false`) and **MUST include `Other Diagnostic Data` (Not Linked to User, App Functionality)** as declared by `FirebaseCrashlytics`.

## Monetization

- FitRPG is **100% free**. There are **zero In-App Purchases**, **zero subscriptions**, and no StoreKit paywalls in this build.

## Legal & Support

- Privacy Policy: https://borisserz.github.io/fitrpg-legal/privacy.html
- Terms of Use: https://borisserz.github.io/fitrpg-legal/terms.html
- Support: https://borisserz.github.io/fitrpg-legal/support.html

All legal pages are also bundled inside the app and accessible from **Onboarding** and **Profile → Settings → Legal, Safety & Support**.
