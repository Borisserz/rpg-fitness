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

    static let appStoreID = "6785639478"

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

    static func openAppStoreReview() {
        #if canImport(UIKit)
        guard let url = URL(string: "https://apps.apple.com/app/id\(appStoreID)?action=write-review") else { return }
        UIApplication.shared.open(url, options: [:], completionHandler: nil)
        #endif
    }
}
