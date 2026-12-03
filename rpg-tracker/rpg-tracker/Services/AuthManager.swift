import Foundation
import FirebaseAuth
import Combine

@MainActor
final class AuthManager: ObservableObject {
    @Published var isAnonymous: Bool = true
    @Published var isAuthenticated: Bool = false
    @Published var currentUser: FirebaseAuth.User?
    @Published var authError: String? = nil
    @Published var isConnecting: Bool = true
    
    static let shared = AuthManager()

    private var authStateHandle: AuthStateDidChangeListenerHandle?
    /// Lease flag preventing automatic anonymous sign-in from racing interactive Apple/Google sign-in or account switching (FoodTracker pattern).
    var isInteractiveSignInInFlight: Bool = false

    private init() {
        authStateHandle = Auth.auth().addStateDidChangeListener { [weak self] _, user in
            guard let self = self else { return }
            self.applyUserState(user)
            if user == nil && !self.isInteractiveSignInInFlight {
                self.signInAnonymously()
            }
        }
    }

    func refreshCurrentUserState() {
        applyUserState(Auth.auth().currentUser)
    }

    private func applyUserState(_ user: FirebaseAuth.User?) {
        self.currentUser = user
        self.isAnonymous = user?.isAnonymous ?? true
        self.isAuthenticated = user != nil && !(user?.isAnonymous ?? true)
        if user != nil {
            self.isConnecting = false
            self.authError = nil
        }
    }
    
    private func signInAnonymously() {
        isConnecting = true
        Auth.auth().signInAnonymously { [weak self] authResult, error in
            guard let self = self else { return }
            if let error = error {
                #if DEBUG
                print("Error signing in anonymously: \(error.localizedDescription)")
                #endif
                self.isConnecting = false
                self.authError = error.localizedDescription
            } else {
                #if DEBUG
                print("Signed in anonymously with uid: \(authResult?.user.uid ?? "")")
                #endif
                self.isConnecting = false
                self.authError = nil
            }
        }
    }

    func retryAnonymousSignIn() {
        authError = nil
        signInAnonymously()
    }

    var currentUserEmail: String? {
        currentUser?.email
    }

    func deleteCurrentUser() async throws {
        try await currentUser?.delete()
        self.currentUser = nil
    }

    func signOut() async throws {
        try await SocialAuthService.shared.signOut()
        self.currentUser = nil
    }
}
