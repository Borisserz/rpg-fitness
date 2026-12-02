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

    // MARK: - Apple Sign In
    func signInWithApple(forceExistingSignIn: Bool = false) async throws {
        let nonce = Self.randomNonce()
        currentNonce = nonce
        defer { currentNonce = nil }

        let credential = try await performAppleAuthorization(nonce: nonce)
        try await finishAppleCredential(credential, nonce: nonce, forceExistingSignIn: forceExistingSignIn)
    }

    /// Configures an official `SignInWithAppleButton` request with a fresh SHA-256 nonce.
    func configureAppleButtonRequest(_ request: ASAuthorizationAppleIDRequest) {
        let nonce = Self.randomNonce()
        currentNonce = nonce
        request.requestedScopes = [.fullName, .email]
        request.nonce = Self.sha256(nonce)
    }

    /// Handles completion from an official `SignInWithAppleButton`.
    func handleAppleButtonCompletion(_ result: Result<ASAuthorization, Error>, forceExistingSignIn: Bool = false) async throws {
        defer { currentNonce = nil }
        switch result {
        case .failure(let error):
            throw error
        case .success(let auth):
            guard let credential = auth.credential as? ASAuthorizationAppleIDCredential,
                  let nonce = currentNonce else {
                throw AuthError.invalidAppleCredential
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
            throw AuthError.invalidAppleCredential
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
        guard let clientID = FirebaseApp.app()?.options.clientID else {
            throw AuthError.missingGoogleClientID
        }
 
        GIDSignIn.sharedInstance.configuration = GIDConfiguration(clientID: clientID)
        guard let presenter = Self.topViewController() else {
          throw AuthError.noPresentingController
        }
        
        let result = try await GIDSignIn.sharedInstance.signIn(withPresenting: presenter)
        guard let idToken = result.user.idToken?.tokenString else {
           throw AuthError.invalidGoogleCredential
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
        if forceExistingSignIn {
            _ = try await Auth.auth().signIn(with: credential)
            AuthManager.shared.refreshCurrentUserState()
            return
        }

        if let user = Auth.auth().currentUser {
            // Link both anonymous guest upgrades AND non-anonymous users adding a second provider.
            do {
                _ = try await user.link(with: credential)
                try? await user.reload()
                AuthManager.shared.refreshCurrentUserState()
            } catch let error as NSError {
                let code = AuthErrorCode(rawValue: error.code)
                if code == .providerAlreadyLinked {
                    AuthManager.shared.refreshCurrentUserState()
                } else if code == .credentialAlreadyInUse || code == .emailAlreadyInUse {
                    // Never silently discard guest progress or sign out a linked user — ask explicit confirmation first.
                    throw AuthError.accountAlreadyExists(provider: providerName, wasAnonymous: user.isAnonymous)
                } else {
                    throw error
                }
            }
        } else {
            _ = try await Auth.auth().signIn(with: credential)
            AuthManager.shared.refreshCurrentUserState()
        }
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
        let scene = UIApplication.shared.connectedScenes
            .first { $0.activationState == .foregroundActive } as? UIWindowScene
        var top = scene?.keyWindow?.rootViewController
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
            throw AuthError.notSignedIn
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
        return nil
    }

    func revokeAppleTokenIfNeeded(_ authCode: String?) async throws {
        guard let authCode, !authCode.isEmpty else { return }
        try await Auth.auth().revokeToken(withAuthorizationCode: authCode)
    }

    private func reauthenticateWithApple(user: User) async throws -> String? {
        let nonce = Self.randomNonce()
        currentNonce = nonce
        defer { currentNonce = nil }

        let appleIDCredential = try await performAppleAuthorization(nonce: nonce)

        guard
            let tokenData = appleIDCredential.identityToken,
            let idToken = String(data: tokenData, encoding: .utf8)
        else {
            throw AuthError.invalidAppleCredential
        }

        let firebaseCredential = OAuthProvider.appleCredential(
            withIDToken: idToken,
            rawNonce: nonce,
            fullName: appleIDCredential.fullName
        )

        // 1) Satisfy requiresRecentLogin.
        try await user.reauthenticate(with: firebaseCredential)

        // 2) Return authCode so caller revokes only if shared Auth account will be deleted.
        if let codeData = appleIDCredential.authorizationCode,
           let authCode = String(data: codeData, encoding: .utf8) {
            return authCode
        }
        return nil
    }

    private func reauthenticateWithGoogle(user: User) async throws {
        guard let clientID = FirebaseApp.app()?.options.clientID else {
            throw AuthError.missingGoogleClientID
        }
        GIDSignIn.sharedInstance.configuration = GIDConfiguration(clientID: clientID)

        guard let presenter = Self.topViewController() else {
            throw AuthError.noPresentingController
        }

        let result = try await GIDSignIn.sharedInstance.signIn(withPresenting: presenter)
        guard let idToken = result.user.idToken?.tokenString else {
            throw AuthError.invalidGoogleCredential
        }
        let credential = GoogleAuthProvider.credential(
            withIDToken: idToken,
            accessToken: result.user.accessToken.tokenString
        )
        try await user.reauthenticate(with: credential)
        // Google does not require token revocation for App Store account deletion.
    }

    func clearLocalProvidersForAccountChange() {
        GIDSignIn.sharedInstance.signOut()
        BlockedUsersStore.clearLocalCache()
    }

    func signOut() async throws {
        clearLocalProvidersForAccountChange()
        FirebaseService.shared.resetSessionForSignOut()
        try Auth.auth().signOut()
    }
}

enum AuthError: LocalizedError {
    case invalidAppleCredential
    case invalidGoogleCredential
    case missingGoogleClientID
    case noPresentingController
    case notSignedIn
    case accountAlreadyExists(provider: String, wasAnonymous: Bool)

    var errorDescription: String? {
        switch self {
        case .invalidAppleCredential:  return "Unable to retrieve Apple ID information."
        case .invalidGoogleCredential: return "Failed to obtain Google token."
        case .missingGoogleClientID:   return "Google sign-in is not configured."
        case .noPresentingController:  return "Failed to open login window."
        case .notSignedIn:             return "You are not signed in."
        case .accountAlreadyExists(let provider, let wasAnonymous):
            if wasAnonymous {
                return "This \(provider) account already exists. Confirm to switch to it (your current guest hero will be replaced)."
            }
            return "This \(provider) account is already linked to another profile."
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
        let scene = UIApplication.shared.connectedScenes
            .first { $0.activationState == .foregroundActive } as? UIWindowScene
        return scene?.keyWindow ?? ASPresentationAnchor()
    }
}
