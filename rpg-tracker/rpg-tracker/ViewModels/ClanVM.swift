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
                self.leaderboardPlayers = dict[self.leaderboardType] ?? []
            }
            .store(in: &cancellables)

        firebaseService.$leaderboardClans
            .receive(on: DispatchQueue.main)
            .sink { [weak self] clans in
                guard let self = self, !clans.isEmpty else { return }
                self.leaderboardClans = clans
            }
            .store(in: &cancellables)
            
        $leaderboardType
            .receive(on: DispatchQueue.main)
            .sink { [weak self] lType in
                guard let self = self else { return }
                // Show cached data immediately if available
                if lType != "clans" {
                    self.leaderboardPlayers = self.firebaseService.leaderboards[lType] ?? []
                }
                // Fetch fresh data from server for this type
                self.firebaseService.fetchLeaderboards(for: [lType])
            }
            .store(in: &cancellables)
        fetchClans()
    }
    
    func createClan() {
        let cleanName = clanNameInput.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanDesc = clanDescriptionInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanName.isEmpty else { return }
        
        let desc = cleanDesc.isEmpty ? "A standard clan for RPG fitness enthusiasts." : cleanDesc
        firebaseService.createClan(name: cleanName, description: desc, emblem: clanEmblemInput)
        
        clanNameInput = ""
        clanDescriptionInput = ""
        clanEmblemInput = "shield.fill"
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
        firebaseService.startClanWar()
        // Clear in-flight when listener updates or after a short grace (CF may no-op locally).
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            self.isWarActionInFlight = false
        }
    }
    
    func cancelWarSearch() {
        guard !isWarActionInFlight else { return }
        isWarActionInFlight = true
        firebaseService.cancelClanWarSearch()
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            self.isWarActionInFlight = false
        }
    }

    func claimBotOpponentNow() {
        guard !isWarActionInFlight else { return }
        isWarActionInFlight = true
        firebaseService.claimClanWarBotOpponent()
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            self.isWarActionInFlight = false
        }
    }

    func forceActivatePreparation() {
        guard userClan?.activeWar?.phase == .preparation else { return }
        guard !isWarActionInFlight else { return }
        isWarActionInFlight = true
        firebaseService.startClanWar(acceptBot: true)
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            self.isWarActionInFlight = false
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
    
    func contributeWarScore() {
        // Server-authoritative score via recordClanWarAttack (+100 on win during active phase)
        firebaseService.contributeWarScore(points: 5)
    }
    
    nonisolated(unsafe) private var clansListener: ListenerRegistration?
    
    func fetchClans(completion: (() -> Void)? = nil) {
        clansListener?.remove()
        clansListener = Firestore.firestore().collection("clans")
            .order(by: "trophies", descending: true)
            .limit(to: 50)
            .addSnapshotListener { [weak self] snapshot, error in
                guard let self = self else {
                    DispatchQueue.main.async { completion?() }
                    return
                }
                let clans = (snapshot?.documents.compactMap { try? $0.data(as: Clan.self) } ?? [])
                    .filter { $0.fitrpgModerationStatus != "hidden" }
                DispatchQueue.main.async {
                    self.searchResults = clans
                    self.leaderboardClans = clans
                    completion?()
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
