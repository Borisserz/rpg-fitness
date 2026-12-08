# FitRPG — App Store Submit Checklist (v2.0, Build 3)

Release metadata:
- **Bundle ID:** `com.borisdev.rpg-tracker` (Widget: `com.borisdev.rpg-tracker.FitRPGWidget`)
- **App Store ID (Apple ID):** `6785639478` (bundled in `AppStoreConfig.bundledAppStoreID`)
- **Version / Build:** `2.0` (`CURRENT_PROJECT_VERSION = 3`) across App + Widget + Tests
- **Device Family:** Universal (`TARGETED_DEVICE_FAMILY = "1,2"` — iPhone + iPad)
- **Team ID:** `LSCCP92LMG`
- **Firebase iOS App ID:** `1:667537183554:ios:9f339aae80c52eea786edb` (shared project `serzhanovich-ecosystem-ce700`)

---

## Pre-Archive (Done in Repo)

- [x] Marketing version `2.0`, build `3` synced across app, widget extension, and test targets
- [x] `AppStoreConfig.bundledAppStoreID = "6785639478"` and `RemoteConfigManager` migrated to `fitrpg_*` keys
- [x] `LegalURLs.swift` points to `https://borisserz.github.io/fitrpg-legal/{privacy,terms,support}.html` (plus offline bundled HTML fallbacks)
- [x] `PrivacyInfo.xcprivacy` expanded (`NSPrivacyTracking = false`) and included in Xcode target
- [x] UGC safety (Guideline 1.2): profanity/link filter, in-app Report & Block across Arena, Leaderboards, Friends, Clans, Team Lobby, World Boss, auto-hide at 3 reports, 24h SLA in legal docs
- [x] Account Deletion (`Profile → Settings → Account & Cloud Save → Delete Account`) with Sign in with Apple token revocation & server-side auth cleanup
- [x] HealthKit read-only & never auto-prompted on launch; raw samples never stored on servers
- [x] Flattened opaque RGB (`hasAlpha: no`) ASC screenshots generated under `marketing/ASC-UPLOAD/` (`iphone-6.9/en`, `iphone-6.9/ru`, `ipad-13/en`)
- [x] Asset verifier hardened & passing: `python3 scripts/verify_appstore_assets.py` (enforces non-zero screenshot count + both iPhone & iPad sets for Universal `1,2`)
- [x] Release Pack ready:
  - [`AppStoreDescription.md`](../AppStoreDescription.md) (EN + RU + UK/ES-MX spillover)
  - [`docs/APP_STORE_REVIEW_NOTES.md`](APP_STORE_REVIEW_NOTES.md)
  - [`docs/ExportOptions-AppStore.plist`](ExportOptions-AppStore.plist)

---

## Remaining Manual Steps Before Submit

### 1. Publish Legal Pages to GitHub Pages
- Publish `fitrpg-legal/` (`index.html`, `privacy.html`, `terms.html`, `support.html`) to the `borisserz.github.io/fitrpg-legal` GitHub Pages repository/branch.
- Verify HTTP `200` on all three public URLs before submitting in ASC:
  - `https://borisserz.github.io/fitrpg-legal/privacy.html`
  - `https://borisserz.github.io/fitrpg-legal/terms.html`
  - `https://borisserz.github.io/fitrpg-legal/support.html`

### 2. Firebase Console (`serzhanovich-ecosystem-ce700`)
Follow [`docs/DEPLOY_ECOSYSTEM.md`](DEPLOY_ECOSYSTEM.md) strictly — **NEVER** run bare `firebase deploy --only functions` from `rpg-fitness`.
- **Deploy Cloud Functions & Firestore Rules/Indexes:** run `./scripts/deploy-fitrpg-safe.sh` (includes preflight check protecting all sibling ecosystem apps).
- **App Check enrollment:** in Firebase Console → App Check → Apps, confirm **App Attest** (and DeviceCheck fallback) is registered for `1:667537183554:ios:9f339aae80c52eea786edb` (`3600s` TTL; Release entitlements use `com.apple.developer.devicecheck.appattest-environment = production`).
- **Remote Config (`fitrpg_*` namespace):** verify/publish keys:
  - `fitrpg_ios_app_store_id = "6785639478"`
  - `fitrpg_min_version = ""` *(keep empty until v2.0 is approved & live on the App Store)*
  - `fitrpg_latest_version = "2.0"`
  - `fitrpg_update_required = false`
  - `fitrpg_update_title`, `fitrpg_update_message`, `fitrpg_update_url`

### 3. Apple Developer Portal Capabilities
- Confirm App Group `group.com.borisdev.rpg-tracker` is enabled on both `com.borisdev.rpg-tracker` and `com.borisdev.rpg-tracker.FitRPGWidget`.
- Confirm Sign in with Apple, HealthKit, Push Notifications (`aps-environment = production`), and App Attest capabilities are active and refresh Distribution provisioning profiles before archiving.

### 4. Xcode Archive, Validate & Upload
- Run `python3 scripts/verify_appstore_assets.py` (must exit `0`).
- In Xcode (signed in with Apple ID for team `LSCCP92LMG`): **Product → Archive → Distribute App → App Store Connect** (or export via `docs/ExportOptions-AppStore.plist`).
- Run **Validate App** first to confirm `FirebaseAnalyticsCore` / `GoogleAppMeasurement` packaging passes without `ITMS-91061` and dSYMs upload cleanly (`uploadSymbols: true`).
- Do **not** upload Development-signed archives; always upload a fresh Release archive.

### 5. App Store Connect Setup (`Apple ID 6785639478`)
- **Categories:** Primary `Health & Fitness`, Secondary `Games → Role Playing`.
- **Metadata:** Paste EN (`English (U.S.)`), RU (`Russian`), and optional UK / ES-MX spillover from [`AppStoreDescription.md`](../AppStoreDescription.md).
- **Legal & Support URLs:** Set Privacy Policy & Support URLs to `https://borisserz.github.io/fitrpg-legal/{privacy,support}.html`.
- **Screenshots:** Upload opaque RGB PNGs from `marketing/ASC-UPLOAD/`:
  - iPhone 6.9" (`1320x2868`): `iphone-6.9/en/` (9 shots) and `iphone-6.9/ru/` (9 shots)
  - iPad 13" (`2064x2752`): `ipad-13/en/` (8 shots) — required because `TARGETED_DEVICE_FAMILY = "1,2"`
- **App Privacy (Nutrition Labels):**
  - Match `PrivacyInfo.xcprivacy` (`NSPrivacyTracking = false`, no tracking / no IDFA).
  - **CRITICAL:** Include **`Other Diagnostic Data`** (**Not Linked to User**, **App Functionality**) as declared by `FirebaseCrashlytics`.
- **Age Rating:** Health & Fitness + Infrequent/Mild Cartoon or Fantasy Violence; Unrestricted Web Access = No.
- **App Review Information → Notes:** Paste [`docs/APP_STORE_REVIEW_NOTES.md`](APP_STORE_REVIEW_NOTES.md).

### 6. Physical-Device TestFlight Smoke Test
Before clicking **Submit for Review**, smoke-test the TestFlight build on a physical iPhone (and iPad layout spot-check):
- [ ] Instant guest onboarding → class selection → Home hub
- [ ] On-device Vision camera rep counting (and denied-permission Settings prompt)
- [ ] HealthKit read-only opt-in from **Profile → Settings → Apple Health Sync** (verify NOT prompted on launch)
- [ ] 1v1 / 3v3 Arena matchmaking (including ~10 seconds bot backfill)
- [ ] Clan War start / attack / cancel, World Boss attack, Dungeon run, Armory equip, Daily Quest claim
- [ ] UGC Report & Block flow across Arena / Leaderboards / Clans / Friends
- [ ] Push notifications & Home Screen widget (`group.com.borisdev.rpg-tracker`)
- [ ] Sign in with Apple / Google linking and **Delete Account** end-to-end
- [ ] Watch Firebase Crashlytics + App Check metrics during 24h TestFlight soak
