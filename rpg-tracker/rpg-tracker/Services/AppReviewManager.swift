import Foundation
import StoreKit
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// Prompts for an App Store rating at positive fitness/combat milestones (max once per app version).
@MainActor
final class AppReviewManager {
    static let shared = AppReviewManager()

    static var appStoreID: String {
        AppStoreConfig.bundledAppStoreID ?? "6785639478"
    }

    @AppStorage("fitrpg_completed_milestones_count") private var completedMilestonesCount = 0
    @AppStorage("fitrpg_last_review_prompt_version") private var lastReviewPromptAppVersion = ""

    private init() {}

    /// Call after completing a real workout, boss raid victory, or Arena win.
    func recordPositiveMilestone() {
        completedMilestonesCount += 1
        let milestones = [3, 12, 35]
        if milestones.contains(completedMilestonesCount) {
            requestReview()
        }
    }

    private func requestReview() {
        let currentVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
        guard !currentVersion.isEmpty, currentVersion != lastReviewPromptAppVersion else { return }

        #if canImport(UIKit)
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
            guard let windowScene = UIApplication.shared.connectedScenes
                .first(where: { $0.activationState == .foregroundActive }) as? UIWindowScene else {
                return
            }
            if #available(iOS 18.0, *) {
                AppStore.requestReview(in: windowScene)
            } else {
                SKStoreReviewController.requestReview(in: windowScene)
            }
            self.lastReviewPromptAppVersion = currentVersion
        }
        #endif
    }

    static func reviewURL(from baseURL: URL?) -> URL? {
        guard let baseURL,
              var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false) else {
            return nil
        }
        var queryItems = components.queryItems ?? []
        queryItems.removeAll { $0.name == "action" }
        queryItems.append(URLQueryItem(name: "action", value: "write-review"))
        components.queryItems = queryItems
        return components.url
    }

    static func reviewURL(remoteConfig: RemoteConfigManager? = nil) -> URL? {
        reviewURL(from: AppStoreConfig.appStoreURL(remoteConfig: remoteConfig))
    }

    static func openAppStoreReview() {
        #if canImport(UIKit)
        guard let url = reviewURL() else { return }
        UIApplication.shared.open(url, options: [:], completionHandler: nil)
        #endif
    }
}
