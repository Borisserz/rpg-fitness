import Foundation
import WidgetKit

/// Shared snapshot persisted for FitRPGWidget across main app and widget extension.
public struct WidgetHeroSnapshot: Codable, Sendable {
    public var username: String
    public var className: String
    public var level: Int
    public var xp: Int
    public var nextLevelXP: Int
    public var gold: Int
    public var streakDays: Int
    public var updatedAt: Date

    public init(
        username: String,
        className: String,
        level: Int,
        xp: Int,
        nextLevelXP: Int,
        gold: Int,
        streakDays: Int,
        updatedAt: Date = Date()
    ) {
        self.username = username
        self.className = className
        self.level = level
        self.xp = xp
        self.nextLevelXP = nextLevelXP
        self.gold = gold
        self.streakDays = streakDays
        self.updatedAt = updatedAt
    }
}

public enum SharedWidgetStore {
    public static let appGroupIdentifier = "group.com.borisdev.rpg-tracker"
    private static let snapshotKey = "fitrpg_widget_hero_snapshot_v1"
    private static let languageCodeKey = "fitrpg_widget_language_code_v1"

    private static var defaults: UserDefaults {
        UserDefaults(suiteName: appGroupIdentifier) ?? .standard
    }

    public static func save(_ snapshot: WidgetHeroSnapshot, reloadTimelines: Bool = false) {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        defaults.set(data, forKey: snapshotKey)
        if reloadTimelines {
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    public static func load() -> WidgetHeroSnapshot? {
        guard let data = defaults.data(forKey: snapshotKey) else { return nil }
        return try? JSONDecoder().decode(WidgetHeroSnapshot.self, from: data)
    }

    public static func saveLanguageCode(_ code: String, reloadTimelines: Bool = false) {
        defaults.set(code, forKey: languageCodeKey)
        if reloadTimelines {
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    public static func loadLanguageCode() -> String? {
        defaults.string(forKey: languageCodeKey)
    }

    public static func clear() {
        defaults.removeObject(forKey: snapshotKey)
        WidgetCenter.shared.reloadAllTimelines()
    }
}
