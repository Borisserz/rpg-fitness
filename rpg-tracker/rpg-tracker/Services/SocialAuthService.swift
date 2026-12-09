import Foundation
import AuthenticationServices
import CryptoKit
import FirebaseAuth
import FirebaseCore
import GoogleSignIn
import UIKit

@MainActor
final class SocialAuthService {
    static let shared = SocialAuthService()
    private init() {}

    private var currentNonce: String?
    private var lastNonceGeneratedAt: Date?
    private var appleRequestLeaseID: UUID?
    private var isAppleAuthorizationInFlight: Bool = false
    private var isGoogleAuthorizationInFlight: Bool = false

    nonisolated static func shouldReuseRecentNonce(existingNonce: String?, elapsed: TimeInterval) -> Bool {
        existingNonce != nil && elapsed >= 0 && elapsed < 2.0
    }

    /// Returns true when the user intentionally dismissed the Apple or Google sign-in sheet.
    /// Approved sibling pattern (FoodTracker / WorkoutTracker): never display raw `error 1001`.
    nonisolated static func isCancellationError(_ error: Error) -> Bool {
        if let asError = error as? ASAuthorizationError, asError.code == .canceled {
            return true
        }
        let nsError = error as NSError
        if nsError.domain == ASAuthorizationError.errorDomain,
           nsError.code == ASAuthorizationError.canceled.rawValue {
            return true
        }
        if nsError.domain == kGIDSignInErrorDomain, nsError.code == GIDSignInError.canceled.rawValue {
            return true
        }
        return false
    }

    // MARK: - Apple Sign In
    func signInWithApple(forceExistingSignIn: Bool = false) async throws {
        guard !isAppleAuthorizationInFlight else {
            throw SocialAuthError.signInAlreadyInProgress
        }
        isAppleAuthorizationInFlight = true
        let leaseID = AuthManager.shared.beginInteractiveSignInLease()
        defer {
            isAppleAuthorizationInFlight = false
            AuthManager.shared.endInteractiveSignInLease(leaseID)
            currentNonce = nil
            lastNonceGeneratedAt = nil
        }

        let nonce = Self.randomNonce()
        currentNonce = nonce
        lastNonceGeneratedAt = Date()

        let credential = try await performAppleAuthorization(nonce: nonce)
        try await finishAppleCredential(credential, nonce: nonce, forceExistingSignIn: forceExistingSignIn)
    }

    /// Configures an official `SignInWithAppleButton` request with a fresh SHA-256 nonce.
    /// Reuses a <2s nonce if SwiftUI invokes `onRequest` twice back-to-back (FoodTracker pattern).
    func configureAppleButtonRequest(_ request: ASAuthorizationAppleIDRequest) {
        guard !isAppleAuthorizationInFlight else { return }
        let elapsed = lastNonceGeneratedAt.map { Date().timeIntervalSince($0) } ?? .infinity
        let reuseNonce = Self.shouldReuseRecentNonce(existingNonce: currentNonce, elapsed: elapsed)
        if !reuseNonce, let staleLease = appleRequestLeaseID {
            appleRequestLeaseID = nil
            AuthManager.shared.endInteractiveSignInLease(staleLease)
        }
        if appleRequestLeaseID == nil {
            appleRequestLeaseID = AuthManager.shared.beginInteractiveSignInLease()
        }
        let nonce: String
        if reuseNonce, let existing = currentNonce {
            nonce = existing
        } else {
            nonce = Self.randomNonce()
            currentNonce = nonce
            lastNonceGeneratedAt = Date()
        }
        request.requestedScopes = [.fullName, .email]
        request.nonce = Self.sha256(nonce)
    }

    /// Handles completion from an official `SignInWithAppleButton`.
    func handleAppleButtonCompletion(_ result: Result<ASAuthorization, Error>, forceExistingSignIn: Bool = false) async throws {
        guard !isAppleAuthorizationInFlight else {
            throw SocialAuthError.signInAlreadyInProgress
        }
        isAppleAuthorizationInFlight = true
        let leaseID = appleRequestLeaseID
        defer {
            isAppleAuthorizationInFlight = false
            currentNonce = nil
            lastNonceGeneratedAt = nil
            appleRequestLeaseID = nil
            if let leaseID {
                AuthManager.shared.endInteractiveSignInLease(leaseID)
            }
        }
        switch result {
        case .failure(let error):
            throw error
        case .success(let auth):
            guard let credential = auth.credential as? ASAuthorizationAppleIDCredential,
                  let nonce = currentNonce else {
                throw SocialAuthError.invalidAppleCredential
            }
            try await finishAppleCredential(credential, nonce: nonce, forceExistingSignIn: forceExistingSignIn)
        }
    }

    private func finishAppleCredential(
        _ credential: ASAuthorizationAppleIDCredential,
        nonce: String,
        forceExistingSignIn: Bool
    ) async throws {
        guard let tokenData = credential.identityToken,
              let idToken = String(data: tokenData, encoding: .utf8) else {
            throw SocialAuthError.invalidAppleCredential
        }

        let firebaseCredential = OAuthProvider.appleCredential(
            withIDToken: idToken,
            rawNonce: nonce,
            fullName: credential.fullName
        )
        try await linkOrSignIn(with: firebaseCredential, providerName: "Apple", forceExistingSignIn: forceExistingSignIn)
    }

    // MARK: - Google Sign In
    func signInWithGoogle(forceExistingSignIn: Bool = false) async throws {
        guard !isGoogleAuthorizationInFlight else {
            throw SocialAuthError.signInAlreadyInProgress
        }
        isGoogleAuthorizationInFlight = true
        let leaseID = AuthManager.shared.beginInteractiveSignInLease()
        defer {
            isGoogleAuthorizationInFlight = false
            AuthManager.shared.endInteractiveSignInLease(leaseID)
        }

        guard let clientID = FirebaseApp.app()?.options.clientID else {
            throw SocialAuthError.missingGoogleClientID
        }
 
        GIDSignIn.sharedInstance.configuration = GIDConfiguration(clientID: clientID)
        guard let presenter = Self.topViewController() else {
          throw SocialAuthError.noPresentingController
        }
        
        let result = try await GIDSignIn.sharedInstance.signIn(withPresenting: presenter)
        guard let idToken = result.user.idToken?.tokenString else {
           throw SocialAuthError.invalidGoogleCredential
        }

        let credential = GoogleAuthProvider.credential(
           withIDToken: idToken,
           accessToken: result.user.accessToken.tokenString
         )
        try await linkOrSignIn(with: credential, providerName: "Google", forceExistingSignIn: forceExistingSignIn)
    }

    // MARK: - Linking core
    private func linkOrSignIn(
        with credential: AuthCredential,
        providerName: String,
        forceExistingSignIn: Bool
    ) async throws {
        let leaseID = AuthManager.shared.beginInteractiveSignInLease()
        defer { AuthManager.shared.endInteractiveSignInLease(leaseID) }

        if forceExistingSignIn {
            // Reset current local/listener state BEFORE switching directly from UID_A -> UID_B
            // so guest quests, HealthKit UUIDs, clan state, FCM token, and listeners never leak across accounts.
            let prevUid = Auth.auth().currentUser?.uid
            await FirebaseService.shared.clearFCMTokenForSignOut()
            FirebaseService.shared.resetSessionForSignOut(preserveLoadingState: true)
            clearLocalProvidersForAccountChange(for: prevUid)
            do {
                let authResult = try await Auth.auth().signIn(with: credential)
                _ = try? await authResult.user.getIDTokenResult(forcingRefresh: true)
                AuthManager.shared.refreshCurrentUserState()
                TrackingManager.shared.track(.accountLinked(provider: providerName.lowercased()))
                return
            } catch {
                // Recover full previous session (character, world boss, notifications, duels, block list)
                // so MainHubView never deadlocks or stays half-dead after a failed account switch.
                if let prevUid, !prevUid.isEmpty {
                    FirebaseService.shared.resumeSession(for: prevUid)
                } else {
                    FirebaseService.shared.isLoadingCharacter = false
                }
                throw Self.mapAuthError(error)
            }
        }

        if let user = Auth.auth().currentUser {
            // Link both anonymous guest upgrades AND non-anonymous users adding a second provider.
            do {
                let authResult = try await user.link(with: credential)
                try? await authResult.user.reload()
                _ = try? await authResult.user.getIDTokenResult(forcingRefresh: true)
                AuthManager.shared.refreshCurrentUserState()
                TrackingManager.shared.track(.accountLinked(provider: providerName.lowercased()))
            } catch let error as NSError {
                let code = AuthErrorCode(rawValue: error.code)
                if code == .providerAlreadyLinked {
                    _ = try? await user.getIDTokenResult(forcingRefresh: true)
                    AuthManager.shared.refreshCurrentUserState()
                } else if code == .credentialAlreadyInUse || code == .emailAlreadyInUse {
                    // Never silently discard guest progress or sign out a linked user — ask explicit confirmation first.
                    throw SocialAuthError.accountAlreadyExists(provider: providerName, wasAnonymous: user.isAnonymous)
                } else {
                    throw Self.mapAuthError(error)
                }
            }
        } else {
            do {
                let authResult = try await Auth.auth().signIn(with: credential)
                _ = try? await authResult.user.getIDTokenResult(forcingRefresh: true)
                AuthManager.shared.refreshCurrentUserState()
                TrackingManager.shared.track(.accountLinked(provider: providerName.lowercased()))
            } catch {
                throw Self.mapAuthError(error)
            }
        }
    }

    nonisolated static func mapAuthError(_ error: Error) -> Error {
        let nsError = error as NSError
        guard nsError.domain == AuthErrorDomain,
              let code = AuthErrorCode(rawValue: nsError.code) else {
            return error
        }
        if code == .accountExistsWithDifferentCredential {
            return SocialAuthError.accountExistsWithOtherProvider
        }
        return error
    }

    // MARK: - Helpers
    private static func randomNonce(length: Int = 32) -> String {
        var bytes = [UInt8](repeating: 0, count: length)
        let status = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        precondition(status == errSecSuccess, "SecRandomCopyBytes failed: \(status)")
        let charset = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz-._")
        return String(bytes.map { charset[Int($0) % charset.count] })
    }

    private static func sha256(_ input: String) -> String {
        SHA256.hash(data: Data(input.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    private static func topViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = scenes.first { $0.activationState == .foregroundActive }
            ?? scenes.first { $0.activationState == .foregroundInactive }
            ?? scenes.first
        let root = scene?.windows.first(where: \.isKeyWindow)?.rootViewController
            ?? scene?.windows.first?.rootViewController
        var top = root
        while let presented = top?.presentedViewController { top = presented }
        return top
    }

    // MARK: - Apple UI Flow
    private func performAppleAuthorization(nonce: String) async throws -> ASAuthorizationAppleIDCredential {
        let request = ASAuthorizationAppleIDProvider().createRequest()
        request.requestedScopes = [.fullName, .email]
        request.nonce = Self.sha256(nonce)

        return try await withCheckedThrowingContinuation { continuation in
            let delegate = AppleAuthorizationDelegate(continuation: continuation)
            let controller = ASAuthorizationController(authorizationRequests: [request])
            controller.delegate = delegate
            controller.presentationContextProvider = delegate
            delegate.retainSelf()
            controller.performRequests()
        }
    }
    // MARK: - Account deletion support (Guideline 5.1.1(v))
    
    /// Re-authenticates the current user immediately before deletion.
    /// For Sign in with Apple, returns the authorizationCode WITHOUT revoking yet —
    /// call `revokeAppleTokenIfNeeded(_:)` ONLY when `cleanupFitRPGAccount` confirms
    /// `authDeleteSafe == true` so sibling ecosystem apps keep a valid Apple login.
    func reauthenticateForDeletion() async throws -> String? {
        guard let user = Auth.auth().currentUser else {
            throw SocialAuthError.notSignedIn
        }

        // Anonymous users never linked a provider: no recent-login requirement,
        // and nothing to revoke.
        if user.isAnonymous { return nil }

        let providerIDs = user.providerData.map { $0.providerID }

        if providerIDs.contains("apple.com") {
            return try await reauthenticateWithApple(user: user)
        } else if providerIDs.contains("google.com") {
            try await reauthenticateWithGoogle(user: user)
            return nil
        }
        throw SocialAuthError.unsupportedProviderReauth
    }

    /// Retries Apple token revocation twice while `currentUser` is still active (FoodTracker pattern).
    /// Returns a non-fatal warning message if Apple's revocation endpoint fails so account deletion
    /// still completes cleanly instead of stranding a half-deleted session.
    func revokeAppleTokenBestEffort(_ authCode: String?) async -> String? {
        guard let authCode, !authCode.isEmpty else { return nil }
        for attempt in 1...2 {
            do {
                try await Auth.auth().revokeToken(withAuthorizationCode: authCode)
                return nil
            } catch {
                if attempt == 2 {
                    return AppLanguageManager.shared.localized(
                        "Your FitRPG data was deleted, but Apple Sign-In revocation could not be verified. You can also remove FitRPG under iOS Settings → Apple Account → Sign in with Apple."
                    )
                }
                try? await Task.sleep(nanoseconds: 400_000_000)
            }
        }
        return nil
    }

    func revokeAppleTokenIfNeeded(_ authCode: String?) async throws {
        guard let authCode, !authCode.isEmpty else { return }
        try await Auth.auth().revokeToken(withAuthorizationCode: authCode)
    }

    nonisolated static func extractAppleAuthorizationCode(from codeData: Data?) throws -> String {
        guard let codeData,
              let authCode = String(data: codeData, encoding: .utf8),
              !authCode.isEmpty else {
            throw SocialAuthError.missingAppleAuthorizationCode
        }
        return authCode
    }

    private func reauthenticateWithApple(user: User) async throws -> String {
        guard !isAppleAuthorizationInFlight else {
            throw SocialAuthError.signInAlreadyInProgress
        }
        isAppleAuthorizationInFlight = true
        let leaseID = AuthManager.shared.beginInteractiveSignInLease()
        let nonce = Self.randomNonce()
        currentNonce = nonce
        defer {
            isAppleAuthorizationInFlight = false
            AuthManager.shared.endInteractiveSignInLease(leaseID)
            currentNonce = nil
        }

        let appleIDCredential = try await performAppleAuthorization(nonce: nonce)

        guard
            let tokenData = appleIDCredential.identityToken,
            let idToken = String(data: tokenData, encoding: .utf8)
        else {
            throw SocialAuthError.invalidAppleCredential
        }

        let firebaseCredential = OAuthProvider.appleCredential(
            withIDToken: idToken,
            rawNonce: nonce,
            fullName: appleIDCredential.fullName
        )

        // 1) Satisfy requiresRecentLogin.
        try await user.reauthenticate(with: firebaseCredential)

        // 2) Return authCode so caller revokes only if shared Auth account will be deleted.
        return try Self.extractAppleAuthorizationCode(from: appleIDCredential.authorizationCode)
    }

    private func reauthenticateWithGoogle(user: User) async throws {
        guard !isGoogleAuthorizationInFlight else {
            throw SocialAuthError.signInAlreadyInProgress
        }
        isGoogleAuthorizationInFlight = true
        let leaseID = AuthManager.shared.beginInteractiveSignInLease()
        defer {
            isGoogleAuthorizationInFlight = false
            AuthManager.shared.endInteractiveSignInLease(leaseID)
        }

        guard let clientID = FirebaseApp.app()?.options.clientID else {
            throw SocialAuthError.missingGoogleClientID
        }
        GIDSignIn.sharedInstance.configuration = GIDConfiguration(clientID: clientID)

        guard let presenter = Self.topViewController() else {
            throw SocialAuthError.noPresentingController
        }

        let result = try await GIDSignIn.sharedInstance.signIn(withPresenting: presenter, hint: user.email)
        guard let idToken = result.user.idToken?.tokenString else {
            throw SocialAuthError.invalidGoogleCredential
        }
        let credential = GoogleAuthProvider.credential(
            withIDToken: idToken,
            accessToken: result.user.accessToken.tokenString
        )
        try await user.reauthenticate(with: credential)
        // Google does not require token revocation for App Store account deletion.
    }

    func clearLocalProvidersForAccountChange(for uid: String? = Auth.auth().currentUser?.uid) {
        GIDSignIn.sharedInstance.signOut()
        BlockedUsersStore.clearLocalCache(for: uid)
    }

    func signOut(clearRemoteFCMToken: Bool = true, clearDeviceCaches: Bool = false) async throws {
        let leaseID = AuthManager.shared.beginInteractiveSignInLease()
        defer {
            AuthManager.shared.endInteractiveSignInLease(leaseID)
            AuthManager.shared.ensureAnonymousSessionIfNeeded()
        }
        let prevUid = Auth.auth().currentUser?.uid
        if clearRemoteFCMToken {
            await FirebaseService.shared.clearFCMTokenForSignOut()
        }
        clearLocalProvidersForAccountChange(for: prevUid)
        FirebaseService.shared.resetSessionForSignOut(clearDeviceCaches: clearDeviceCaches)
        TrackingManager.shared.track(.accountSignedOut)
        try Auth.auth().signOut()
        AuthManager.shared.refreshCurrentUserState()
    }
}

typealias SocialAuthError = AuthError

enum AuthError: LocalizedError {
    case signInAlreadyInProgress
    case invalidAppleCredential
    case missingAppleAuthorizationCode
    case invalidGoogleCredential
    case missingGoogleClientID
    case noPresentingController
    case notSignedIn
    case accountAlreadyExists(provider: String, wasAnonymous: Bool)
    case accountExistsWithOtherProvider
    case unsupportedProviderReauth

    private static func localizedError(en: String, ru: String) -> String {
        let fromBundle = AppLanguageManager.localizedString(en)
        if fromBundle != en { return fromBundle }
        let saved = UserDefaults.standard.string(forKey: "fitrpg_app_language_option")
        let option = AppLanguageOption(rawValue: saved ?? "") ?? .system
        return option.languageCode == "ru" ? ru : en
    }

    var errorDescription: String? {
        switch self {
        case .signInAlreadyInProgress:
            return Self.localizedError(
                en: "A sign-in request is already in progress.",
                ru: "Вход уже выполняется."
            )
        case .invalidAppleCredential:  return AppLanguageManager.localizedString("Unable to retrieve Apple ID information.")
        case .missingAppleAuthorizationCode:
            return Self.localizedError(
                en: "Missing Apple authorization code. Please try signing in with Apple again before deleting your account.",
                ru: "Не получен код авторизации Apple. Попробуйте снова войти через Apple перед удалением аккаунта."
            )
        case .invalidGoogleCredential: return AppLanguageManager.localizedString("Failed to obtain Google token.")
        case .missingGoogleClientID:   return AppLanguageManager.localizedString("Google sign-in is not configured.")
        case .noPresentingController:  return AppLanguageManager.localizedString("Failed to open login window.")
        case .notSignedIn:             return AppLanguageManager.localizedString("You are not signed in.")
        case .accountAlreadyExists(let provider, let wasAnonymous):
            if wasAnonymous {
                return String(
                    format: AppLanguageManager.localizedString("This %@ account already exists. Confirm to switch to it (your current guest hero will be replaced)."),
                    provider
                )
            }
            return String(
                format: AppLanguageManager.localizedString("This %@ account is already linked to another profile."),
                provider
            )
        case .accountExistsWithOtherProvider:
            return Self.localizedError(
                en: "An account already exists with this email using a different sign-in method. Please sign in with your original provider.",
                ru: "Аккаунт с этим email уже существует с другим способом входа. Войдите через исходный провайдер."
            )
        case .unsupportedProviderReauth:
            return Self.localizedError(
                en: "For security, please sign out and sign in again with Apple or Google before deleting your account.",
                ru: "В целях безопасности выйдите и снова войдите через Apple или Google перед удалением аккаунта."
            )
        }
    }
}

@MainActor
private final class AppleAuthorizationDelegate: NSObject, ASAuthorizationControllerDelegate, ASAuthorizationControllerPresentationContextProviding {
    private let continuation: CheckedContinuation<ASAuthorizationAppleIDCredential, Error>
    private var selfRef: AppleAuthorizationDelegate?

    init(continuation: CheckedContinuation<ASAuthorizationAppleIDCredential, Error>) {
        self.continuation = continuation
    }

    func retainSelf() { selfRef = self }
    private func releaseSelf() { selfRef = nil }

    func authorizationController(controller: ASAuthorizationController, didCompleteWithAuthorization authorization: ASAuthorization) {
        defer { releaseSelf() }
        guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential else {
            continuation.resume(throwing: AuthError.invalidAppleCredential)
            return
        }
        continuation.resume(returning: credential)
    }

    func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) {
        defer { releaseSelf() }
        continuation.resume(throwing: error)
    }

    func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = scenes.first { $0.activationState == .foregroundActive }
            ?? scenes.first { $0.activationState == .foregroundInactive }
            ?? scenes.first
        return scene?.windows.first(where: \.isKeyWindow)
            ?? scene?.windows.first
            ?? ASPresentationAnchor()
    }
}
