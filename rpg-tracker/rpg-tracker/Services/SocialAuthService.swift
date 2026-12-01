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
    func signInWithApple() async throws {
        let nonce = Self.randomNonce()
        currentNonce = nonce
        defer { currentNonce = nil }

        let credential = try await performAppleAuthorization(nonce: nonce)
        
        guard let tokenData = credential.identityToken,
              let idToken = String(data: tokenData, encoding: .utf8) else {
            throw AuthError.invalidAppleCredential
        }

        let firebaseCredential = OAuthProvider.appleCredential(
            withIDToken: idToken,
            rawNonce: nonce,
            fullName: credential.fullName
        )
        try await linkOrSignIn(with: firebaseCredential)
    }

    // MARK: - Google Sign In
    func signInWithGoogle() async throws {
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
        try await linkOrSignIn(with: credential)
    }

    // MARK: - Linking core
    private func linkOrSignIn(with credential: AuthCredential) async throws {
        if let user = Auth.auth().currentUser, user.isAnonymous {
            do {
                _ = try await user.link(with: credential)
                try? await user.reload()
                AuthManager.shared.refreshCurrentUserState()
            } catch let error as NSError {
                let code = AuthErrorCode(rawValue: error.code)
                if code == .credentialAlreadyInUse || code == .emailAlreadyInUse {
                    let updated = error.userInfo[AuthErrorUserInfoUpdatedCredentialKey] as? AuthCredential
                    _ = try await Auth.auth().signIn(with: updated ?? credential)
                    AuthManager.shared.refreshCurrentUserState()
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

    func signOut() async throws {
        GIDSignIn.sharedInstance.signOut()
        BlockedUsersStore.clearLocalCache()
        UserDefaults.standard.removeObject(forKey: "saved_character")
        try Auth.auth().signOut()
    }
}

enum AuthError: LocalizedError {
    case invalidAppleCredential
    case invalidGoogleCredential
    case missingGoogleClientID
    case noPresentingController
    case notSignedIn

    var errorDescription: String? {
        switch self {
        case .invalidAppleCredential:  return "Unable to retrieve Apple ID information."
        case .invalidGoogleCredential: return "Failed to obtain Google token."
        case .missingGoogleClientID:   return "Google sign-in is not configured."
        case .noPresentingController:  return "Failed to open login window."
        case .notSignedIn:             return "You are not signed in."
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
