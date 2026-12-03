import Foundation
import Combine

@MainActor
final class VersionManager: ObservableObject {
    static let shared = VersionManager()

    @Published var updateRequirement: UpdateRequirement = .noUpdate
    @Published var hasDismissedSoftUpdate: Bool = false

    enum UpdateRequirement: Equatable {
        case hardUpdate
        case softUpdate
        case noUpdate
    }

    private init() {}

    func checkVersion() async {
        let rc = RemoteConfigManager.shared
        let minVersion = rc.minVersion
        let latestVersion = rc.latestVersion
        let force = rc.forceUpdateRequired

        let currentVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
        #if DEBUG
        print("📱 App Version: \(currentVersion)")
        print("☁️ Min: \(minVersion), Latest: \(latestVersion), force=\(force)")
        #endif

        #if DEBUG
        // Allow local debugging even if RC force flag is on; still honor version gates when set.
        #endif

        let newRequirement = Self.evaluateRequirement(
            current: currentVersion,
            minimum: minVersion,
            latest: latestVersion,
            forceRequired: force
        )

        if newRequirement != self.updateRequirement {
            self.updateRequirement = newRequirement
        }
    }

    nonisolated static func evaluateRequirement(
        current: String,
        minimum: String,
        latest: String,
        forceRequired: Bool
    ) -> UpdateRequirement {
        if !minimum.isEmpty && isVersion(current, lessThan: minimum) {
            return .hardUpdate
        }
        // Only escalate forceRequired to a hard gate when a newer version is actually published
        // so flipping the flag in Remote Config can never lock out the latest release or App Review.
        if forceRequired && !latest.isEmpty && isVersion(current, lessThan: latest) {
            return .hardUpdate
        }
        if !latest.isEmpty && isVersion(current, lessThan: latest) {
            return .softUpdate
        }
        return .noUpdate
    }

    nonisolated static func isVersion(_ v1: String, lessThan v2: String) -> Bool {
        guard let v1Components = parsedComponents(from: v1),
              let v2Components = parsedComponents(from: v2) else {
            return false
        }
        let maxCount = max(v1Components.count, v2Components.count)

        for i in 0..<maxCount {
            let c1 = i < v1Components.count ? v1Components[i] : 0
            let c2 = i < v2Components.count ? v2Components[i] : 0
            if c1 < c2 { return true }
            if c1 > c2 { return false }
        }
        return false
    }

    private nonisolated static func parsedComponents(from raw: String) -> [Int]? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let parts = trimmed.split(separator: ".", omittingEmptySubsequences: false)
        var components: [Int] = []
        components.reserveCapacity(parts.count)
        for part in parts {
            guard !part.isEmpty,
                  part.allSatisfy({ $0 >= "0" && $0 <= "9" }),
                  let value = Int(part) else {
                return nil
            }
            components.append(value)
        }
        return components
    }
}
