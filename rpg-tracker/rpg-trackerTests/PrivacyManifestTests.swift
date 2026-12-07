import XCTest
import FirebaseAuth
@testable import rpg_tracker

@MainActor
final class PrivacyManifestTests: XCTestCase {

    // MARK: - Privacy Manifests

    private func loadPlist(at url: URL) throws -> [String: Any] {
        let data = try Data(contentsOf: url)
        return try XCTUnwrap(
            try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
            "Privacy manifest at \(url.path) must parse as a valid Property List dictionary"
        )
    }

    func testMainAppPrivacyManifestIsValidAndDeclaresRequiredTypes() throws {
        let bundle = Bundle(for: FirebaseService.self)
        let url = try XCTUnwrap(
            bundle.url(forResource: "PrivacyInfo", withExtension: "xcprivacy")
                ?? Bundle.main.url(forResource: "PrivacyInfo", withExtension: "xcprivacy"),
            "Main app PrivacyInfo.xcprivacy must exist in the app bundle"
        )
        let plist = try loadPlist(at: url)

        XCTAssertEqual(plist["NSPrivacyTracking"] as? Bool, false)
        XCTAssertEqual(plist["NSPrivacyTrackingDomains"] as? [String], [])

        let apiTypes = try XCTUnwrap(plist["NSPrivacyAccessedAPITypes"] as? [[String: Any]])
        let userDefaultsEntry = try XCTUnwrap(
            apiTypes.first { ($0["NSPrivacyAccessedAPIType"] as? String) == "NSPrivacyAccessedAPICategoryUserDefaults" },
            "Main app PrivacyInfo.xcprivacy must declare NSPrivacyAccessedAPICategoryUserDefaults"
        )
        let reasons = Set(userDefaultsEntry["NSPrivacyAccessedAPITypeReasons"] as? [String] ?? [])
        XCTAssertTrue(reasons.contains("CA92.1"))
        XCTAssertTrue(reasons.contains("1C8F.1"))

        let collected = try XCTUnwrap(plist["NSPrivacyCollectedDataTypes"] as? [[String: Any]])
        let types = Set(collected.compactMap { $0["NSPrivacyCollectedDataType"] as? String })

        let requiredDataTypes = [
            "NSPrivacyCollectedDataTypeHealth",
            "NSPrivacyCollectedDataTypeFitness",
            "NSPrivacyCollectedDataTypeOtherDiagnosticData",
            "NSPrivacyCollectedDataTypeCrashData",
            "NSPrivacyCollectedDataTypeDeviceID",
            "NSPrivacyCollectedDataTypeUserID",
            "NSPrivacyCollectedDataTypeName",
            "NSPrivacyCollectedDataTypeEmailAddress",
            "NSPrivacyCollectedDataTypeOtherUserContent",
            "NSPrivacyCollectedDataTypeGameplayContent",
            "NSPrivacyCollectedDataTypeProductInteraction"
        ]
        for requiredType in requiredDataTypes {
            XCTAssertTrue(types.contains(requiredType), "Missing collected data type: \(requiredType)")
        }

        for entry in collected {
            XCTAssertEqual(
                entry["NSPrivacyCollectedDataTypeTracking"] as? Bool,
                false,
                "All collected data types must declare NSPrivacyCollectedDataTypeTracking = false"
            )
        }
    }

    func testWidgetExtensionPrivacyManifestIsValidAndDeclaresUserDefaultsReasons() throws {
        let appBundle = Bundle(for: FirebaseService.self)
        let embeddedWidgetURL = appBundle.builtInPlugInsURL?
            .appendingPathComponent("FitRPGWidget.appex")
            .appendingPathComponent("PrivacyInfo.xcprivacy")

        let sourceFallbackURL = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("FitRPGWidget")
            .appendingPathComponent("PrivacyInfo.xcprivacy")

        let resolvedURL: URL
        if let embeddedWidgetURL, FileManager.default.fileExists(atPath: embeddedWidgetURL.path) {
            resolvedURL = embeddedWidgetURL
        } else if FileManager.default.fileExists(atPath: sourceFallbackURL.path) {
            resolvedURL = sourceFallbackURL
        } else {
            XCTFail("FitRPGWidget/PrivacyInfo.xcprivacy not found in PlugIns bundle or project directory")
            return
        }

        let plist = try loadPlist(at: resolvedURL)
        XCTAssertEqual(plist["NSPrivacyTracking"] as? Bool, false)
        XCTAssertEqual(plist["NSPrivacyTrackingDomains"] as? [String], [])

        let apiTypes = try XCTUnwrap(plist["NSPrivacyAccessedAPITypes"] as? [[String: Any]])
        let userDefaultsEntry = try XCTUnwrap(
            apiTypes.first { ($0["NSPrivacyAccessedAPIType"] as? String) == "NSPrivacyAccessedAPICategoryUserDefaults" },
            "Widget PrivacyInfo.xcprivacy must declare NSPrivacyAccessedAPICategoryUserDefaults"
        )
        let reasons = Set(userDefaultsEntry["NSPrivacyAccessedAPITypeReasons"] as? [String] ?? [])
        XCTAssertTrue(reasons.contains("CA92.1"))
        XCTAssertTrue(reasons.contains("1C8F.1"))
    }

    // MARK: - VersionManager Strict Semver Parser

    func testVersionManagerStrictComparisonHandlesValidSemverAndRejectsMalformedStrings() {
        XCTAssertTrue(VersionManager.isVersion("1.0.9", lessThan: "1.0.10"))
        XCTAssertTrue(VersionManager.isVersion("1.2", lessThan: "1.2.1"))
        XCTAssertFalse(VersionManager.isVersion("1.2.0", lessThan: "1.2"))
        XCTAssertFalse(VersionManager.isVersion("2.0.0", lessThan: "1.9.9"))
        XCTAssertFalse(VersionManager.isVersion("1.10.0", lessThan: "1.9.9"))
        XCTAssertTrue(VersionManager.isVersion(" 1.2.0 ", lessThan: " 1.3.0\n"))

        let malformedInputs = ["v2.0", "2.0-beta", "", " ", "1..2", "1. 2.0", "bad"]
        for malformed in malformedInputs {
            XCTAssertFalse(
                VersionManager.isVersion("1.0.0", lessThan: malformed),
                "Expected malformed target version '\(malformed)' to fail closed (false)"
            )
            XCTAssertFalse(
                VersionManager.isVersion(malformed, lessThan: "2.0.0"),
                "Expected malformed current version '\(malformed)' to fail closed (false)"
            )
            XCTAssertEqual(
                VersionManager.evaluateRequirement(
                    current: "1.0.0",
                    minimum: malformed,
                    latest: malformed,
                    forceRequired: true
                ),
                .noUpdate,
                "Malformed remote versions '\(malformed)' must never trigger an update lockout"
            )
        }
    }

    // MARK: - SocialAuthService & AuthManager Hardening

    func testExtractAppleAuthorizationCodeThrowsOnNilEmptyAndInvalidUTF8() throws {
        XCTAssertThrowsError(try SocialAuthService.extractAppleAuthorizationCode(from: nil)) { error in
            guard case SocialAuthError.missingAppleAuthorizationCode = error else {
                XCTFail("Expected SocialAuthError.missingAppleAuthorizationCode, got \(error)")
                return
            }
            XCTAssertFalse(error.localizedDescription.isEmpty)
        }

        XCTAssertThrowsError(try SocialAuthService.extractAppleAuthorizationCode(from: Data())) { error in
            guard case SocialAuthError.missingAppleAuthorizationCode = error else {
                XCTFail("Expected SocialAuthError.missingAppleAuthorizationCode, got \(error)")
                return
            }
        }

        XCTAssertThrowsError(try SocialAuthService.extractAppleAuthorizationCode(from: Data([0xFF, 0xFE]))) { error in
            guard case SocialAuthError.missingAppleAuthorizationCode = error else {
                XCTFail("Expected SocialAuthError.missingAppleAuthorizationCode, got \(error)")
                return
            }
        }

        let code = try SocialAuthService.extractAppleAuthorizationCode(from: Data("c12345.apple.code".utf8))
        XCTAssertEqual(code, "c12345.apple.code")
    }

    func testMapAuthErrorMapsProviderCollisionAndPreservesOtherErrors() {
        let collisionError = NSError(
            domain: AuthErrorDomain,
            code: AuthErrorCode.accountExistsWithDifferentCredential.rawValue,
            userInfo: nil
        )
        let mapped = SocialAuthService.mapAuthError(collisionError)
        guard case SocialAuthError.accountExistsWithOtherProvider = mapped else {
            XCTFail("Expected SocialAuthError.accountExistsWithOtherProvider, got \(mapped)")
            return
        }
        XCTAssertFalse(mapped.localizedDescription.isEmpty)

        let unrelated = NSError(domain: NSURLErrorDomain, code: NSURLErrorTimedOut, userInfo: nil)
        let unmapped = SocialAuthService.mapAuthError(unrelated) as NSError
        XCTAssertEqual(unmapped.domain, NSURLErrorDomain)
        XCTAssertEqual(unmapped.code, NSURLErrorTimedOut)

        XCTAssertFalse(SocialAuthError.unsupportedProviderReauth.localizedDescription.isEmpty)
    }

    func testAuthManagerInteractiveSignInLeaseLifecycleAndTTLExpiration() {
        let authManager = AuthManager.shared
        authManager.resetInteractiveLeasesForTesting()
        defer { authManager.resetInteractiveLeasesForTesting() }

        XCTAssertFalse(authManager.isInteractiveSignInInFlight)

        // Out-of-order end before begin must not strand a lease
        let outOfOrderID = UUID()
        authManager.endInteractiveSignInLease(outOfOrderID)
        authManager.beginInteractiveSignInLease(id: outOfOrderID)
        XCTAssertEqual(authManager.activeInteractiveLeaseCount(), 0)
        XCTAssertFalse(authManager.isInteractiveSignInInFlight)

        // Normal lease lifecycle
        let leaseID = authManager.beginInteractiveSignInLease()
        XCTAssertEqual(authManager.activeInteractiveLeaseCount(), 1)
        XCTAssertTrue(authManager.isInteractiveSignInInFlight)
        authManager.endInteractiveSignInLease(leaseID)
        XCTAssertEqual(authManager.activeInteractiveLeaseCount(), 0)
        XCTAssertFalse(authManager.isInteractiveSignInInFlight)

        // Stale lease past 120s TTL is pruned automatically
        let now = Date()
        let staleID = UUID()
        authManager.beginInteractiveSignInLease(id: staleID, startedAt: now.addingTimeInterval(-300))
        authManager.pruneExpiredInteractiveLeases(now: now)
        XCTAssertEqual(authManager.activeInteractiveLeaseCount(now: now), 0)
        XCTAssertFalse(authManager.isInteractiveSignInInFlight)
    }

    // MARK: - AppReviewManager & LegalDocumentView

    func testAppReviewManagerURLDerivesFromAppStoreConfigWithWriteReviewAction() throws {
        let baseURL = try XCTUnwrap(AppStoreConfig.appStoreURL())
        let reviewURL = try XCTUnwrap(AppReviewManager.reviewURL())
        XCTAssertTrue(
            reviewURL.absoluteString.hasPrefix(baseURL.absoluteString),
            "Review URL (\(reviewURL.absoluteString)) must derive from AppStoreConfig (\(baseURL.absoluteString))"
        )
        let components = try XCTUnwrap(URLComponents(url: reviewURL, resolvingAgainstBaseURL: false))
        XCTAssertEqual(
            components.queryItems?.first(where: { $0.name == "action" })?.value,
            "write-review"
        )

        // Verify Remote Config override URLs are preserved when appending write-review
        let overrideBase = try XCTUnwrap(URL(string: "https://apps.apple.com/app/id9999999999"))
        let overrideReview = try XCTUnwrap(AppReviewManager.reviewURL(from: overrideBase))
        XCTAssertEqual(
            overrideReview.absoluteString,
            "https://apps.apple.com/app/id9999999999?action=write-review"
        )
    }

    func testLegalDocumentViewInterceptsMailtoAndExternalLinksOnly() throws {
        XCTAssertTrue(LegalDocumentView.shouldOpenExternally(try XCTUnwrap(URL(string: "mailto:borisserzh5@gmail.com"))))
        XCTAssertTrue(LegalDocumentView.shouldOpenExternally(try XCTUnwrap(URL(string: "https://apple.com"))))
        XCTAssertTrue(LegalDocumentView.shouldOpenExternally(try XCTUnwrap(URL(string: "http://example.com"))))
        XCTAssertFalse(LegalDocumentView.shouldOpenExternally(URL(fileURLWithPath: "/tmp/privacy.html")))
    }

    // MARK: - Wave 0 P0 Regression Tests (Sign-Out / Account Deletion)

    func testAuthManagerLeaseReleaseResumesAnonymousSessionOnlyWhenLastLeaseEndsAndSignedOut() {
        let authManager = AuthManager.shared
        authManager.resetInteractiveLeasesForTesting()
        defer { authManager.resetInteractiveLeasesForTesting() }

        XCTAssertTrue(
            AuthManager.shouldResumeAnonymousSession(hasUser: false, isInteractiveSignInInFlight: false),
            "Must resume anonymous session when signed out and no interactive lease is active"
        )
        XCTAssertFalse(
            AuthManager.shouldResumeAnonymousSession(hasUser: false, isInteractiveSignInInFlight: true),
            "Must NOT resume anonymous session while another interactive lease is still active"
        )
        XCTAssertFalse(
            AuthManager.shouldResumeAnonymousSession(hasUser: true, isInteractiveSignInInFlight: false),
            "Must NOT resume anonymous session when a user is already signed in"
        )

        var bootstrapCalls = 0
        let outerLease = authManager.beginInteractiveSignInLease()
        let innerLease = authManager.beginInteractiveSignInLease()

        // Inner lease ends while outer lease is still held -> must NOT bootstrap yet
        authManager.endInteractiveSignInLease(innerLease)
        if AuthManager.shouldResumeAnonymousSession(
            hasUser: false,
            isInteractiveSignInInFlight: authManager.isInteractiveSignInInFlight
        ) {
            bootstrapCalls += 1
        }
        XCTAssertEqual(bootstrapCalls, 0)

        // Outer lease ends -> must bootstrap immediately
        authManager.endInteractiveSignInLease(outerLease)
        if AuthManager.shouldResumeAnonymousSession(
            hasUser: false,
            isInteractiveSignInInFlight: authManager.isInteractiveSignInInFlight
        ) {
            bootstrapCalls += 1
        }
        XCTAssertEqual(bootstrapCalls, 1)
    }

    func testAccountDeletionPipelineNeverRevokesAppleTokenOnSharedAccountOrCleanupFailure() async throws {
        // Case 1: Shared ecosystem account (FoodTracker / WorkoutTracker / Yoga) -> authDeleteSafe == false
        var stepsShared: [String] = []
        var receivedDeferFlag: Bool?
        let sharedWarning = try await FirebaseService.runAccountDeletionPipeline(
            appleAuthCode: "c12345.apple.code",
            cleanup: { deferAuthDelete in
                receivedDeferFlag = deferAuthDelete
                stepsShared.append("cleanup")
                return (authDeleteSafe: false, authDeletedOnServer: false)
            },
            revokeAppleToken: { _ in
                stepsShared.append("revokeApple")
                return nil
            },
            clearLocalSession: { _ in
                stepsShared.append("clearLocal")
            },
            deleteOrSignOutAuth: { _ in
                stepsShared.append("deleteAuth")
            },
            signOutSharedAccount: {
                stepsShared.append("signOutShared")
            }
        )
        XCTAssertNil(sharedWarning)
        XCTAssertEqual(receivedDeferFlag, true, "Must pass deferAuthDelete=true when Apple auth code is present")
        XCTAssertEqual(stepsShared, ["cleanup", "signOutShared"], "Must NEVER revoke Apple token or delete Firebase Auth on shared ecosystem account")

        // Case 2: Cleanup throws (network / App Check failure) -> must NOT revoke Apple token
        var stepsFail: [String] = []
        struct DummyError: Error {}
        do {
            _ = try await FirebaseService.runAccountDeletionPipeline(
                appleAuthCode: "c12345.apple.code",
                cleanup: { _ in
                    stepsFail.append("cleanup")
                    throw DummyError()
                },
                revokeAppleToken: { _ in
                    stepsFail.append("revokeApple")
                    return nil
                },
                clearLocalSession: { _ in stepsFail.append("clearLocal") },
                deleteOrSignOutAuth: { _ in stepsFail.append("deleteAuth") },
                signOutSharedAccount: { stepsFail.append("signOutShared") }
            )
            XCTFail("Expected cleanup error to propagate")
        } catch is DummyError {
            XCTAssertEqual(stepsFail, ["cleanup"], "Must abort before revoking Apple token when cleanup fails")
        }
    }

    func testAccountDeletionPipelineOrdersCleanupBeforeAppleRevocationAndAuthDelete() async throws {
        var steps: [String] = []
        var receivedDeferFlag: Bool?
        var receivedAuthDeletedOnServer: Bool?

        let warning = try await FirebaseService.runAccountDeletionPipeline(
            appleAuthCode: "c99999.apple.code",
            cleanup: { deferAuthDelete in
                receivedDeferFlag = deferAuthDelete
                steps.append("cleanup")
                return (authDeleteSafe: true, authDeletedOnServer: false)
            },
            revokeAppleToken: { code in
                XCTAssertEqual(code, "c99999.apple.code")
                steps.append("revokeApple")
                return "revocation_warning"
            },
            clearLocalSession: { notice in
                XCTAssertEqual(notice, "revocation_warning")
                steps.append("clearLocal")
            },
            deleteOrSignOutAuth: { authDeletedOnServer in
                receivedAuthDeletedOnServer = authDeletedOnServer
                steps.append("deleteAuth")
            },
            signOutSharedAccount: {
                steps.append("signOutShared")
            }
        )

        XCTAssertEqual(warning, "revocation_warning")
        XCTAssertEqual(receivedDeferFlag, true)
        XCTAssertEqual(receivedAuthDeletedOnServer, false)
        XCTAssertEqual(
            steps,
            ["cleanup", "revokeApple", "clearLocal", "deleteAuth"],
            "Must execute cleanup -> revokeApple -> clearLocal -> deleteAuth in strict order"
        )
    }
}
