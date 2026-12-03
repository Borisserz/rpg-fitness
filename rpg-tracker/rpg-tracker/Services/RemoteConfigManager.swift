import Combine
import Foundation
import FirebaseRemoteConfig

@MainActor
final class RemoteConfigManager: ObservableObject {
    static let shared = RemoteConfigManager()

    /// FitRPG-prefixed keys (shared Firebase project — do not collide with food_/workout_/yoga_).
    enum Keys {
        static let minVersion = "fitrpg_min_version"
        static let latestVersion = "fitrpg_latest_version"
        static let updateRequired = "fitrpg_update_required"
        static let updateTitle = "fitrpg_update_title"
        static let updateMessage = "fitrpg_update_message"
        static let updateURL = "fitrpg_update_url"
        static let appStoreID = "fitrpg_ios_app_store_id"
        // Legacy aliases (pre-fitrpg_ rename)
        static let legacyMin = "rpg_minimum_ios_version"
        static let legacyRec = "rpg_recommended_ios_version"
        static let legacyStoreID = "rpg_ios_app_store_id"
    }

    private var didConfigureRemoteConfig = false
    private var inFlightFetch: Task<Void, Never>?
    private var fetchGeneration: UInt64 = 0

    private init() {}

    private func configuredRemoteConfig() -> RemoteConfig {
        let rc = RemoteConfig.remoteConfig()
        if !didConfigureRemoteConfig {
            didConfigureRemoteConfig = true
            let settings = RemoteConfigSettings()
            #if DEBUG
            settings.minimumFetchInterval = 0
            #else
            settings.minimumFetchInterval = 3600
            #endif
            rc.configSettings = settings
            rc.setDefaults([
                Keys.minVersion: NSString(string: ""),
                Keys.latestVersion: NSString(string: ""),
                Keys.updateRequired: NSNumber(value: false),
                Keys.updateTitle: NSString(string: "Update Available"),
                Keys.updateMessage: NSString(string: "A new version of FitRPG is available with improvements and fixes."),
                Keys.updateURL: NSString(string: ""),
                Keys.appStoreID: NSString(string: AppStoreConfig.bundledAppStoreID ?? ""),
            ] as [String: NSObject])
        }
        return rc
    }

    func fetchCloudValues(force: Bool = false) async {
        if let existing = inFlightFetch {
            await existing.value
            if !force {
                return
            }
        }
        let rc = configuredRemoteConfig()
        fetchGeneration &+= 1
        let capturedGeneration = fetchGeneration
        let task = Task {
            do {
                if force {
                    _ = try await rc.fetch(withExpirationDuration: 0)
                    _ = try await rc.activate()
                    #if DEBUG
                    print("RemoteConfig force refreshed and activated.")
                    #endif
                } else {
                    let status = try await rc.fetchAndActivate()
                    if status == .successFetchedFromRemote || status == .successUsingPreFetchedData {
                        #if DEBUG
                        print("RemoteConfig successfully fetched and activated.")
                        #endif
                    }
                }
            } catch {
                #if DEBUG
                print("RemoteConfig \(force ? "forceRefresh" : "fetch") failed: \(error)")
                #endif
            }
        }
        inFlightFetch = task
        await task.value
        if fetchGeneration == capturedGeneration {
            inFlightFetch = nil
        }
    }

    /// Bypasses minimumFetchInterval so users on `UpdateRequiredView` can re-check immediately (FoodTracker pattern).
    func forceRefresh() async {
        await fetchCloudValues(force: true)
    }

    func getString(forKey key: String) -> String {
        configuredRemoteConfig().configValue(forKey: key).stringValue
    }

    func getBool(forKey key: String) -> Bool {
        configuredRemoteConfig().configValue(forKey: key).boolValue
    }

    /// Hard gate version (empty = no hard gate).
    var minVersion: String {
        let v = getString(forKey: Keys.minVersion).trimmingCharacters(in: .whitespacesAndNewlines)
        if !v.isEmpty { return v }
        return getString(forKey: Keys.legacyMin).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Soft / recommended version (empty = no soft prompt).
    var latestVersion: String {
        let v = getString(forKey: Keys.latestVersion).trimmingCharacters(in: .whitespacesAndNewlines)
        if !v.isEmpty { return v }
        return getString(forKey: Keys.legacyRec).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Force-update override (bool). When true, treat as hard update regardless of version.
    var forceUpdateRequired: Bool {
        getBool(forKey: Keys.updateRequired)
    }

    var updateTitle: String {
        let t = getString(forKey: Keys.updateTitle).trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? "Update Available" : t
    }

    var updateMessage: String {
        let m = getString(forKey: Keys.updateMessage).trimmingCharacters(in: .whitespacesAndNewlines)
        return m.isEmpty
            ? "A new version of FitRPG is available with improvements and fixes."
            : m
    }

    var updateURLString: String {
        getString(forKey: Keys.updateURL).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
