import Foundation
import FirebaseAnalytics
import FirebaseCrashlytics

/// Lightweight, privacy-safe analytics & Crashlytics wrapper modeled on approved sibling app FoodTracker.
/// Uses `FirebaseAnalyticsCore` (no AdSupport / no IDFA / `NSPrivacyTracking = false`).
/// NEVER logs PII (email, full name) or raw Apple HealthKit measurements.
final class TrackingManager {
    static let shared = TrackingManager()
    private init() {}

    enum Event {
        case appOpened(source: String)
        case onboardingCompleted
        case heroCreated(characterClass: String)
        case classSwitched(toClass: String)
        case workoutCompleted(exerciseClass: String, reps: Int, capped: Bool)
        case pvpMatchStarted(mode: String)
        case pvpMatchCompleted(mode: String, outcome: String, surrendered: Bool)
        case pveBattleCompleted(mode: String, bossId: String, won: Bool)
        case worldBossAttacked(reps: Int, damage: Int)
        case itemPurchased(itemId: String, cost: Int)
        case itemEquipped(itemId: String, unequip: Bool)
        case dailyQuestClaimed(questId: String)
        case healthSyncCompleted(succeeded: Bool)
        case clanAction(action: String)
        case ugcReported(targetType: String)
        case ugcBlocked
        case accountLinked(provider: String)
        case accountSignedOut
        case accountDeleted(sharedAccount: Bool)
        case errorOccurred(errorType: String, screen: String)

        var name: String {
            switch self {
            case .appOpened: return "fitrpg_app_opened"
            case .onboardingCompleted: return "fitrpg_onboarding_completed"
            case .heroCreated: return "fitrpg_hero_created"
            case .classSwitched: return "fitrpg_class_switched"
            case .workoutCompleted: return "fitrpg_workout_completed"
            case .pvpMatchStarted: return "fitrpg_pvp_started"
            case .pvpMatchCompleted: return "fitrpg_pvp_completed"
            case .pveBattleCompleted: return "fitrpg_pve_completed"
            case .worldBossAttacked: return "fitrpg_world_boss_attacked"
            case .itemPurchased: return "fitrpg_item_purchased"
            case .itemEquipped: return "fitrpg_item_equipped"
            case .dailyQuestClaimed: return "fitrpg_daily_quest_claimed"
            case .healthSyncCompleted: return "fitrpg_health_sync"
            case .clanAction: return "fitrpg_clan_action"
            case .ugcReported: return "fitrpg_ugc_reported"
            case .ugcBlocked: return "fitrpg_ugc_blocked"
            case .accountLinked: return "fitrpg_account_linked"
            case .accountSignedOut: return "fitrpg_account_signed_out"
            case .accountDeleted: return "fitrpg_account_deleted"
            case .errorOccurred: return "fitrpg_error_occurred"
            }
        }

        var parameters: [String: Any]? {
            switch self {
            case .appOpened(let source):
                return ["source": source]
            case .onboardingCompleted:
                return nil
            case .heroCreated(let cls):
                return ["character_class": cls]
            case .classSwitched(let cls):
                return ["to_class": cls]
            case .workoutCompleted(let cls, let reps, let capped):
                return ["exercise_class": cls, "reps": reps, "capped": capped ? 1 : 0]
            case .pvpMatchStarted(let mode):
                return ["mode": mode]
            case .pvpMatchCompleted(let mode, let outcome, let surrendered):
                return ["mode": mode, "outcome": outcome, "surrendered": surrendered ? 1 : 0]
            case .pveBattleCompleted(let mode, let bossId, let won):
                return ["mode": mode, "boss_id": bossId, "won": won ? 1 : 0]
            case .worldBossAttacked(let reps, let damage):
                return ["reps": reps, "damage": damage]
            case .itemPurchased(let itemId, let cost):
                return ["item_id": itemId, "cost": cost]
            case .itemEquipped(let itemId, let unequip):
                return ["item_id": itemId, "unequip": unequip ? 1 : 0]
            case .dailyQuestClaimed(let questId):
                return ["quest_id": questId]
            case .healthSyncCompleted(let succeeded):
                return ["succeeded": succeeded ? 1 : 0]
            case .clanAction(let action):
                return ["action": action]
            case .ugcReported(let targetType):
                return ["target_type": targetType]
            case .ugcBlocked:
                return nil
            case .accountLinked(let provider):
                return ["provider": provider]
            case .accountSignedOut:
                return nil
            case .accountDeleted(let shared):
                return ["shared_account": shared ? 1 : 0]
            case .errorOccurred(let errorType, let screen):
                return ["error_type": String(errorType.prefix(64)), "screen": String(screen.prefix(40))]
            }
        }
    }

    func track(_ event: Event) {
        Analytics.logEvent(event.name, parameters: event.parameters)
        Crashlytics.crashlytics().log(event.name)
    }

    func setUserProperty(name: String, value: String?) {
        Analytics.setUserProperty(value, forName: name)
        Crashlytics.crashlytics().setCustomValue(value ?? "nil", forKey: name)
    }

    func recordError(_ error: Error, context: String? = nil) {
        if let context {
            Crashlytics.crashlytics().log("Error context: \(context)")
        }
        Crashlytics.crashlytics().record(error: error)
    }
}
