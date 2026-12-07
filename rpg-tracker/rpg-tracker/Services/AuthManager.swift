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
    /// Top-level account notice (e.g., Apple token revocation warning) that survives session resets & onboarding transitions.
    @Published var pendingAccountNotice: String? = nil
    
    static let shared = AuthManager()
    nonisolated static let defaultInteractiveLeaseTTL: TimeInterval = 120

    private var authStateHandle: AuthStateDidChangeListenerHandle?
    private var idTokenHandle: IDTokenDidChangeListenerHandle?
    private var activeInteractiveLeases: [UUID: Date] = [:]
    private var endedEarlyLeases: Set<UUID> = []
    private var manualInteractiveSignInFlag: Bool = false

    /// Lease-backed flag preventing automatic anonymous sign-in from racing interactive Apple/Google sign-in or account switching (FoodTracker pattern).
    var isInteractiveSignInInFlight: Bool {
        get {
            manualInteractiveSignInFlag || activeInteractiveLeaseCount() > 0
        }
        set {
            manualInteractiveSignInFlag = newValue
        }
    }

    nonisolated static func shouldResumeAnonymousSession(
        hasUser: Bool,
        isInteractiveSignInInFlight: Bool
    ) -> Bool {
        !hasUser && !isInteractiveSignInInFlight
    }

    private init() {
        authStateHandle = Auth.auth().addStateDidChangeListener { [weak self] _, user in
            Task { @MainActor [weak self] in
                guard let self = self else { return }
                self.applyUserState(user)
                self.pruneExpiredInteractiveLeases()
                if Self.shouldResumeAnonymousSession(
                    hasUser: user != nil,
                    isInteractiveSignInInFlight: self.isInteractiveSignInInFlight
                ) {
                    self.signInAnonymously()
                }
            }
        }
        idTokenHandle = Auth.auth().addIDTokenDidChangeListener { [weak self] _, user in
            Task { @MainActor [weak self] in
                self?.applyUserState(user)
            }
        }
    }

    func ensureAnonymousSessionIfNeeded() {
        pruneExpiredInteractiveLeases()
        let hasUser = currentUser != nil || Auth.auth().currentUser != nil
        if Self.shouldResumeAnonymousSession(
            hasUser: hasUser,
            isInteractiveSignInInFlight: isInteractiveSignInInFlight
        ) {
            signInAnonymously()
        }
    }

    @discardableResult
    func beginInteractiveSignInLease(id: UUID = UUID(), startedAt: Date = Date()) -> UUID {
        if endedEarlyLeases.remove(id) == nil {
            activeInteractiveLeases[id] = startedAt
        }
        return id
    }

    func endInteractiveSignInLease(_ id: UUID) {
        if activeInteractiveLeases.removeValue(forKey: id) == nil {
            if endedEarlyLeases.count > 64 {
                endedEarlyLeases.removeAll()
            }
            endedEarlyLeases.insert(id)
        }
    }

    func pruneExpiredInteractiveLeases(now: Date = Date(), ttl: TimeInterval = defaultInteractiveLeaseTTL) {
        activeInteractiveLeases = activeInteractiveLeases.filter { _, startedAt in
            now.timeIntervalSince(startedAt) < ttl
        }
    }

    func activeInteractiveLeaseCount(now: Date = Date(), ttl: TimeInterval = defaultInteractiveLeaseTTL) -> Int {
        activeInteractiveLeases.values.reduce(0) { count, startedAt in
            count + (now.timeIntervalSince(startedAt) < ttl ? 1 : 0)
        }
    }

    func resetInteractiveLeasesForTesting() {
        activeInteractiveLeases.removeAll()
        endedEarlyLeases.removeAll()
        manualInteractiveSignInFlag = false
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
    
    private var isAnonymousSignInInFlight = false

    private func signInAnonymously() {
        guard !isAnonymousSignInInFlight else { return }
        isAnonymousSignInInFlight = true
        isConnecting = true
        Auth.auth().signInAnonymously { [weak self] authResult, error in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.isAnonymousSignInInFlight = false
                if let error {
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
        applyUserState(nil)
    }

    func signOut() async throws {
        try await SocialAuthService.shared.signOut()
        applyUserState(nil)
    }
}
