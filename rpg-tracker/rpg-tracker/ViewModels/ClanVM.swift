import Foundation
import Combine
import FirebaseFirestore

struct ClanWarResult {
    var won: Bool
    var myScore: Int
    var oppScore: Int
    var xpEarned: Int
    var trophiesChange: Int
    var clanLeveledUp: Bool
    var lootRewarded: EquipmentItem?
}

@MainActor
class ClanVM: ObservableObject {
    @Published var userClan: Clan? {
        didSet {
            checkWarEnd()
        }
    }

    @Published var searchResults: [Clan] = []
    @Published var leaderboardClans: [Clan] = []
    @Published var leaderboardType: String = "global"
    @Published var clanNameInput: String = ""
    @Published var clanDescriptionInput: String = ""
    @Published var clanEmblemInput: String = "shield.fill"
    @Published var leaderboardPlayers: [Character] = []
    @Published var showWarResults: ClanWarResult? = nil
    @Published var isWarActionInFlight: Bool = false
    /// Last war snapshot while phase was active — used when cron clears activeWar.
    private var lastActiveWarSnapshot: (clanId: String, war: ClanWar)? = nil
    nonisolated(unsafe) private var searchClaimTask: Task<Void, Never>? = nil
    
    private let firebaseService = FirebaseService.shared
    private var cancellables = Set<AnyCancellable>()

    nonisolated deinit {
        clansListener?.remove()
        searchClaimTask?.cancel()
    }
    
    init() {
        // Bind to FirebaseService clan states
        firebaseService.$userClan
            .receive(on: DispatchQueue.main)
            .sink { [weak self] clan in
                self?.userClan = clan
                self?.scheduleBotClaimIfNeeded(for: clan)
            }
            .store(in: &cancellables)
            
        // Bind to FirebaseService leaderboards
        firebaseService.$leaderboards
            .receive(on: DispatchQueue.main)
            .sink { [weak self] dict in
                guard let self = self else { return }
                if self.leaderboardType != "clans" {
                    self.leaderboardPlayers = dict[self.leaderboardType] ?? []
                }
            }
            .store(in: &cancellables)
            
        $leaderboardType
            .receive(on: DispatchQueue.main)
            .sink { [weak self] lType in
                guard let self = self else { return }
                if lType == "clans" {
                    if self.leaderboardClans.isEmpty {
                        self.fetchClans()
                    }
                } else {
                    // Show cached data immediately if available, then refresh in background
                    self.leaderboardPlayers = self.firebaseService.leaderboards[lType] ?? []
                    self.firebaseService.fetchLeaderboards(for: [lType])
                }
            }
            .store(in: &cancellables)
        fetchClans()
    }

    var isCurrentLeaderboardLoading: Bool {
        if leaderboardType == "clans" {
            return isClansLoading
        }
        return firebaseService.leaderboardLoadingTypes.contains(leaderboardType)
    }

    var currentLeaderboardError: String? {
        if leaderboardType == "clans" { return nil }
        return firebaseService.leaderboardErrors[leaderboardType]
    }

    @Published var isClansLoading: Bool = false

    func refreshCurrentLeaderboard() async {
        if leaderboardType == "clans" {
            isClansLoading = true
            defer { isClansLoading = false }
            do {
                let snapshot = try await Firestore.firestore().collection("clans")
                    .order(by: "trophies", descending: true)
                    .limit(to: 50)
                    .getDocuments()
                let clans = snapshot.documents
                    .compactMap { try? $0.data(as: Clan.self) }
                    .filter { $0.fitrpgModerationStatus != "hidden" }
                    .sorted {
                        if $0.trophies != $1.trophies { return $0.trophies > $1.trophies }
                        if $0.level != $1.level { return $0.level > $1.level }
                        return $0.totalReps > $1.totalReps
                    }
                self.searchResults = clans
                self.leaderboardClans = clans
            } catch {
                #if DEBUG
                print("refreshCurrentLeaderboard clans error: \(error)")
                #endif
            }
        } else {
            await firebaseService.fetchLeaderboardsAsync(for: [leaderboardType])
        }
    }
    
    func createClan(completion: ((Result<Void, Error>) -> Void)? = nil) {
        let cleanName = clanNameInput.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanDesc = clanDescriptionInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanName.isEmpty else {
            completion?(.failure(NSError(domain: "FitRPG", code: -1, userInfo: [NSLocalizedDescriptionKey: AppLanguageManager.shared.localized("Enter a clan name.")])))
            return
        }
        
        let desc = cleanDesc.isEmpty ? "A standard clan for RPG fitness enthusiasts." : cleanDesc
        firebaseService.createClan(name: cleanName, description: desc, emblem: clanEmblemInput) { [weak self] result in
            switch result {
            case .success:
                self?.clanNameInput = ""
                self?.clanDescriptionInput = ""
                self?.clanEmblemInput = "shield.fill"
                completion?(.success(()))
            case .failure(let error):
                completion?(.failure(error))
            }
        }
    }
    
    func joinClan(_ clan: Clan) {
        firebaseService.joinClan(clan)
    }
    func kickMember(memberId: String) {
        firebaseService.kickMember(memberId: memberId)
    }
    
    func disbandClan() {
        firebaseService.disbandClan()
    }
    
    func leaveClan() {
        firebaseService.leaveClan()
    }
    
    func updateClanDescription(description: String) {
        firebaseService.updateClanDescription(description: description)
    }
    
    func depositGold(amount: Int) {
        firebaseService.depositClanGold(amount: amount)
    }

    func activateBuff(_ buff: ClanBuffType, completion: @escaping (Bool, String?) -> Void) {
        firebaseService.activateClanBuff(buff, completion: completion)
    }
    
    func changeMemberRole(memberId: String, newRole: ClanRole) {
        firebaseService.changeMemberRole(memberId: memberId, newRole: newRole)
    }
    
    func startWar() {
        guard !isWarActionInFlight else { return }
        isWarActionInFlight = true
        firebaseService.startClanWar { [weak self] _ in
            self?.isWarActionInFlight = false
        }
    }
    
    func cancelWarSearch() {
        guard !isWarActionInFlight else { return }
        isWarActionInFlight = true
        firebaseService.cancelClanWarSearch { [weak self] _ in
            self?.isWarActionInFlight = false
        }
    }

    func claimBotOpponentNow() {
        guard !isWarActionInFlight else { return }
        isWarActionInFlight = true
        firebaseService.claimClanWarBotOpponent { [weak self] _ in
            self?.isWarActionInFlight = false
        }
    }

    func forceActivatePreparation() {
        guard userClan?.activeWar?.phase == .preparation else { return }
        guard !isWarActionInFlight else { return }
        isWarActionInFlight = true
        firebaseService.startClanWar(acceptBot: true) { [weak self] _ in
            self?.isWarActionInFlight = false
        }
    }

    private func scheduleBotClaimIfNeeded(for clan: Clan?) {
        searchClaimTask?.cancel()
        searchClaimTask = nil
        guard let clan,
              clan.leaderId == firebaseService.currentCharacter?.id,
              let war = clan.activeWar,
              war.phase == .searching else { return }
        let delay = max(0.5, war.phaseEndsAt.timeIntervalSinceNow + 0.5)
        searchClaimTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            guard !Task.isCancelled else { return }
            guard let self,
                  let liveClan = self.userClan,
                  liveClan.leaderId == self.firebaseService.currentCharacter?.id,
                  let current = liveClan.activeWar,
                  current.phase == .searching else { return }
            self.claimBotOpponentNow()
        }
    }
    
    nonisolated(unsafe) private var clansListener: ListenerRegistration?
    
    func fetchClans(completion: (() -> Void)? = nil) {
        clansListener?.remove()
        var didComplete = false
        let finishOnce = {
            guard !didComplete else { return }
            didComplete = true
            completion?()
        }
        clansListener = Firestore.firestore().collection("clans")
            .order(by: "trophies", descending: true)
            .limit(to: 50)
            .addSnapshotListener { [weak self] snapshot, error in
                guard let self = self else {
                    DispatchQueue.main.async { finishOnce() }
                    return
                }
                let clans = (snapshot?.documents.compactMap { try? $0.data(as: Clan.self) } ?? [])
                    .filter { $0.fitrpgModerationStatus != "hidden" }
                    .sorted {
                        if $0.trophies != $1.trophies { return $0.trophies > $1.trophies }
                        if $0.level != $1.level { return $0.level > $1.level }
                        return $0.totalReps > $1.totalReps
                    }
                DispatchQueue.main.async {
                    self.searchResults = clans
                    self.leaderboardClans = clans
                    finishOnce()
                }
            }
    }
    
    private func checkWarEnd() {
        guard let clan = userClan else {
            // Left or disbanded clan — clear cached war without showing a stale war result popup.
            lastActiveWarSnapshot = nil
            return
        }
        if let war = clan.activeWar, war.phase == .active {
            lastActiveWarSnapshot = (clanId: clan.id, war: war)
            return
        }
        // Keep tracking score updates during preparation→active transition
        if let war = clan.activeWar, war.phase == .preparation {
            lastActiveWarSnapshot = nil
            return
        }
        guard clan.activeWar == nil,
              let snapshot = lastActiveWarSnapshot,
              snapshot.clanId == clan.id else {
            lastActiveWarSnapshot = nil
            return
        }
        let last = snapshot.war
        lastActiveWarSnapshot = nil

        let my = last.myClanScore
        let opp = last.opponentClanScore
        let won = my > opp
        let tied = my == opp
        // Clan trophies are applied by processClanWarPhases CF — do not invent member XP/loot.
        let trophies = won ? 50 : (tied ? 0 : -25)

        showWarResults = ClanWarResult(
            won: won,
            myScore: my,
            oppScore: opp,
            xpEarned: 0,
            trophiesChange: trophies,
            clanLeveledUp: false,
            lootRewarded: nil
        )
    }
}
