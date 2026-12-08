import FirebaseFunctions
import FirebaseAuth
import UIKit

import Foundation
import Combine
import FirebaseFirestore

enum MatchmakingStatus: String, Codable {
    case searchingTeammates = "searchingTeammates"
    case searchingOpponent = "searchingOpponent"
    case matched = "matched"
    case waitingForFriend = "waitingForFriend"
}

struct MatchmakingTicket: Codable, Identifiable {
    @DocumentID var id: String?
    var uid: String
    var playerClass: CharacterClass
    var playerLevel: Int
    var playerAvatar: String
    var playerName: String
    var status: MatchmakingStatus
    var battleId: String?
    var teamType: BattleType?
    var team: [BattlePlayer]?
    var targetUid: String?
    var pendingInvites: [String]?   // UIDs of friends invited to join 3v3 lobby
    @ServerTimestamp var createdAt: Date? = nil
}

enum TeamSlotState {
    case me
    case invited(uid: String, name: String)
    case joined(uid: String, name: String, cls: CharacterClass)
    case bot(name: String, cls: CharacterClass, avatarName: String)
}

struct TeamSlot: Identifiable {
    let id: String
    var state: TeamSlotState
    var displayName: String {
        switch state {
        case .me: return FirebaseService.shared.currentCharacter?.username ?? "You"
        case .invited(_, let name): return name
        case .joined(_, let name, _): return name
        case .bot(let name, _, _): return name
        }
    }
}

@MainActor
class MultiplayerService: ObservableObject {
    static let shared = MultiplayerService()
    
    @Published var activeBattle: Battle?
    @Published var isSearching: Bool = false
    @Published var incomingDuel: MatchmakingTicket?
    @Published var incomingTeamInvite: MatchmakingTicket?   // Incoming 3v3 team invite
    @Published var teamLobbyTicketId: String?               // Active 3v3 lobby ticket (host)
    @Published var teamLobbySlots: [TeamSlot] = []          // Visual lobby state
    @Published var friendDuelCountdown: Int? = nil          // 3→2→1 before friend battle shows
    @Published var isInTeamLobby: Bool = false               // True while 10s team assembly window is open
    @Published var matchmakingError: String? = nil           // Shown when CF matchmaking fails
    @Published var clanWarSettlementFailed: Bool = false     // True if recordClanWarAttack CF fails so overlay stops spinning "..."
    
    private var pendingFriendBattle: Battle? = nil           // Held until countdown ends
    private var countdownTimer: Timer?
    /// Energy held for queue/lobby; refunded if match never becomes active.
    private var pendingMatchEnergyCharge: Int = 0
    
    private var db: Firestore { Firestore.firestore() }
    private var matchmakingListener: ListenerRegistration?
    private var battleListener: ListenerRegistration?
    private var incomingDuelListener: ListenerRegistration?
    private var teamInviteListener: ListenerRegistration?
    private var teamLobbyListener: ListenerRegistration?
    
    private var teammateFallbackTimer: Timer?
    private var opponentFallbackTimer: Timer?
    private var transitionTimer: Timer?
    /// Drives NPC damage for bot opponents / bot teammates in 1v1 and 3v3.
    private var botCombatTimer: Timer?
    /// Host alone writes bot AI ticks (avoids double damage with multiple humans).
    private var isBattleHost: Bool = false
    private var currentTicketId: String?
    private var currentSearchType: BattleType = .duel1v1
    // Guard flag: prevents leaveMatch() from canceling a match that is in progress of being established
    @Published private(set) var isBattleStarting: Bool = false
    /// Prevents competing matchmaking snapshots or double-fired timers while `triggerOpponentBotFallback` is awaiting the CF.
    private var isBotFallbackInFlight: Bool = false
    /// Ticket ID for a 3v3 lobby joined as a guest (cancelled via `leaveTeamMatchmaking` CF).
    private var joinedTeamTicketId: String? = nil
    /// Prevents duplicate XP/gold grants when battle snapshots keep firing after completion.
    private var rewardsAwardedBattleIds = Set<String>()
    /// Local monotonic start timestamp per battleId so device clock skew never truncates or freezes PvP timers.
    private var battleLocalStartAt: [String: Date] = [:]
    /// Ensures `sendTeamInvite` awaits Firestore commit of `initTeamLobby`'s ticket before calling CF.
    private var teamLobbyReadyTask: Task<String?, Never>? = nil
    /// Cancellable timeout while a 3v3 guest waits for the host to start the match.
    private var guestWaitTimeoutTask: Task<Void, Never>? = nil
    private struct PendingOfflineSettlement {
        let battleId: String
        let surrenderPayload: [String: Any]?
        let isClanWar: Bool
    }
    /// Tracks a completed or surrendered battle whose Firestore write or CF settlement failed offline so reconnect retries it.
    private var pendingOfflineSettlement: PendingOfflineSettlement? = nil
    /// True while a 3v3 invite guest is waiting for the host to launch the match.
    @Published var isWaitingForTeamHost: Bool = false
    /// Live 60s countdown while waiting for a challenged friend to respond to a 1v1 duel.
    @Published var friendDuelWaitSecondsRemaining: Int? = nil
    @Published var pendingDuelTargetName: String? = nil
    private var friendDuelTimeoutTask: Task<Void, Never>? = nil

    func hasSettledBattle(_ battleId: String) -> Bool {
        rewardsAwardedBattleIds.contains(battleId)
    }

    func markPendingOfflineSettlement(battleId: String) {
        guard !battleId.isEmpty else { return }
        if let existing = pendingOfflineSettlement, existing.battleId == battleId {
            return
        }
        pendingOfflineSettlement = PendingOfflineSettlement(
            battleId: battleId,
            surrenderPayload: nil,
            isClanWar: false
        )
    }

    func retryPendingSettlementOnReconnect() {
        guard let pending = pendingOfflineSettlement else { return }
        pendingOfflineSettlement = nil
        if let payload = pending.surrenderPayload {
            Task {
                do {
                    try await db.collection("battles").document(pending.battleId).updateData(payload)
                } catch {
                    #if DEBUG
                    print("retryPendingSettlementOnReconnect surrender replay failed: \(error)")
                    #endif
                    TrackingManager.shared.recordError(error, context: "retrySurrender:\(pending.battleId)")
                    self.pendingOfflineSettlement = pending
                    return
                }
                if pending.isClanWar {
                    self.clanWarSettlementFailed = false
                    FirebaseService.shared.recordClanWarAttack(won: false, battleId: pending.battleId)
                } else {
                    FirebaseService.shared.resolvePvPBattle(battleId: pending.battleId)
                }
            }
        } else if pending.isClanWar {
            self.clanWarSettlementFailed = false
            FirebaseService.shared.recordClanWarAttack(won: false, battleId: pending.battleId)
        } else {
            FirebaseService.shared.resolvePvPBattle(battleId: pending.battleId)
        }
    }

    /// Delays host ticket deletion so 3v3 human guests reliably observe `status == .matched`.
    private func scheduleDelayedTicketDelete(_ ticketId: String, delaySeconds: Double = 10.0) {
        Task {
            try? await Task.sleep(nanoseconds: UInt64(delaySeconds * 1_000_000_000))
            try? await self.db.collection("matchmaking").document(ticketId).delete()
        }
    }
    
    /// Encodes a placeholder lobby/duel battle document with a server timestamp for `createdAt`
    /// so clock-skewed devices (> ±5m) never fail Firestore's `isWithinFiveMinutesOfNow` rule.
    nonisolated static func encodePlaceholderBattle(_ battle: Battle) throws -> [String: Any] {
        var data = try Firestore.Encoder().encode(battle)
        data["createdAt"] = FieldValue.serverTimestamp()
        return data
    }

    private init() {}
    
    // MARK: - Friend Duels
    
    func listenForIncomingDuels() {
        guard let myUid = FirebaseService.shared.currentCharacter?.id else { return }
        
        incomingDuelListener?.remove()
        incomingDuelListener = db.collection("matchmaking")
            .whereField("targetUid", isEqualTo: myUid)
            .whereField("status", isEqualTo: MatchmakingStatus.waitingForFriend.rawValue)
            .addSnapshotListener { [weak self] snapshot, error in
                guard let self = self else { return }
                let friendIds = Set(FirebaseService.shared.currentCharacter?.unwrappedFriends ?? [])
                let allowedTicket = snapshot?.documents
                    .compactMap { try? $0.data(as: MatchmakingTicket.self) }
                    .first { friendIds.contains($0.uid) && !BlockedUsersStore.isBlocked($0.uid) }
                if let ticket = allowedTicket {
                    // Show only if not already fighting
                    if self.activeBattle == nil && !self.isSearching {
                        self.incomingDuel = ticket
                    }
                } else {
                    self.incomingDuel = nil
                }
            }
        
        // Also listen for incoming 3v3 team invites (ticketId stored in pendingInvites)
        teamInviteListener?.remove()
        teamInviteListener = db.collection("matchmaking")
            .whereField("pendingInvites", arrayContains: myUid)
            .whereField("status", isEqualTo: MatchmakingStatus.searchingTeammates.rawValue)
            .addSnapshotListener { [weak self] snapshot, error in
                guard let self = self else { return }
                let friendIds = Set(FirebaseService.shared.currentCharacter?.unwrappedFriends ?? [])
                let allowedTicket = snapshot?.documents
                    .compactMap { try? $0.data(as: MatchmakingTicket.self) }
                    .first { friendIds.contains($0.uid) && !BlockedUsersStore.isBlocked($0.uid) }
                if let ticket = allowedTicket {
                    if self.activeBattle == nil && !self.isSearching {
                        self.incomingTeamInvite = ticket
                    }
                } else {
                    self.incomingTeamInvite = nil
                }
            }
    }
    
    // MARK: - Clan War Battle (server-stamped, 0 Arena energy, single recordClanWarAttack settlement)
    
    /// Starts a server-stamped Clan War battle (0 Arena energy, no 20s matchmaking queue).
    /// Score and rewards settle exclusively via `recordClanWarAttack` on completion.
    func startClanWarSkirmish() {
        guard let char = FirebaseService.shared.currentCharacter else { return }
        guard let clan = FirebaseService.shared.userClan,
              let war = clan.activeWar,
              war.phase == .active else {
            matchmakingError = "Clan war is not active yet."
            return
        }
        if let me = clan.members.first(where: { $0.id == char.id }), me.warAttacksUsed >= 3 {
            matchmakingError = "No war attacks left (3/3 used)."
            return
        }
        guard activeBattle == nil, !isSearching else {
            matchmakingError = "Finish your current battle first."
            return
        }

        leaveMatch()
        matchmakingError = nil
        currentSearchType = .clanWar
        isSearching = true

        Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                let result = try await Functions.functions().httpsCallable("startClanWarBattle").call([:])
                if let data = result.data as? [String: Any],
                   let success = data["success"] as? Bool, success,
                   let battleId = data["battleId"] as? String {
                    self.isBattleStarting = true
                    self.isBattleHost = true
                    self.listenToBattle(battleId: battleId)
                } else {
                    self.isSearching = false
                    self.matchmakingError = "Could not start Clan War battle."
                }
            } catch {
                self.isSearching = false
                self.matchmakingError = FirebaseService.userFacingCallableError(
                    error,
                    fallback: "Could not start Clan War battle."
                )
            }
        }
    }
    
    // MARK: - 3v3 Team Battle (Direct, no separate lobby step)
    
    /// Opens the team lobby, awaiting server energy deduction and Firestore ticket commit
    /// so immediate `sendTeamInvite` calls never race with ticket creation.
    func initTeamLobby() {
        guard let char = FirebaseService.shared.currentCharacter else { return }
        guard char.energy >= 10 else {
            matchmakingError = AppLanguageManager.shared.localized("Not enough energy for 3v3 (need 10).")
            return
        }

        self.currentSearchType = .team3v3
        self.isInTeamLobby = true
        self.matchmakingError = nil

        let myPlayer = BattlePlayer(
            id: char.id, name: char.username,
            characterClass: char.selectedClass,
            health: 100 + char.level * 10, maxHealth: 100 + char.level * 10,
            avatarName: char.avatarName
        )

        let battleId = "t3v3_\(UUID().uuidString)"
        let ticketDocRef = db.collection("matchmaking").document()
        let ticketId = ticketDocRef.documentID
        self.teamLobbyTicketId = ticketId
        self.currentTicketId = ticketId

        let allyA = BotRoster.makeAlly(index: 0, preferredClass: .healer)
        let allyB = BotRoster.makeAlly(index: 1, preferredClass: .mage)
        self.teamLobbySlots = [
            TeamSlot(id: char.id, state: .me),
            TeamSlot(id: "bot_slot_0", state: .bot(name: allyA.name, cls: allyA.characterClass, avatarName: allyA.avatarName)),
            TeamSlot(id: "bot_slot_1", state: .bot(name: allyB.name, cls: allyB.characterClass, avatarName: allyB.avatarName))
        ]

        let placeholder = Battle(
            id: battleId, type: .team3v3, status: .searching,
            localTeam: [myPlayer], opponentTeam: [], secondsRemaining: 60
        )
        var lobbyBattle = placeholder
        lobbyBattle.ensureParticipantUids()

        let ticket = MatchmakingTicket(
            uid: char.id, playerClass: char.selectedClass, playerLevel: char.level,
            playerAvatar: char.avatarName ?? "avatar_knight", playerName: char.username,
            status: .searchingTeammates, teamType: .team3v3, team: [myPlayer],
            pendingInvites: []
        )

        teamLobbyReadyTask?.cancel()
        teamLobbyReadyTask = Task { [weak self] () -> String? in
            guard let self else { return nil }
            let charged = await FirebaseService.shared.consumeEnergyAsync(amount: 10)
            guard charged else {
                self.isInTeamLobby = false
                self.teamLobbyTicketId = nil
                self.currentTicketId = nil
                self.matchmakingError = AppLanguageManager.shared.localized("Not enough energy for 3v3 (need 10).")
                return nil
            }
            // If user cancelled while consumeEnergyAsync was in-flight, refund immediately and abort.
            guard !Task.isCancelled, self.isInTeamLobby else {
                FirebaseService.shared.refundEnergy(amount: 10)
                return nil
            }
            self.pendingMatchEnergyCharge = 10

            do {
                let battleData = try Self.encodePlaceholderBattle(lobbyBattle)
                try await self.db.collection("battles").document(battleId).setData(battleData)
                var ticketData: [String: Any] = (try? Firestore.Encoder().encode(ticket)) ?? [:]
                ticketData["battleId"] = battleId
                ticketData["createdAt"] = FieldValue.serverTimestamp()
                try await ticketDocRef.setData(ticketData)
                self.listenToTeamLobby(docRef: ticketDocRef, battleId: battleId, hostPlayer: myPlayer)
                return ticketId
            } catch {
                #if DEBUG
                print("Failed to init team lobby: \(error)")
                #endif
                self.refundPendingMatchEnergy()
                self.matchmakingError = AppLanguageManager.shared.localized("Could not open 3v3 lobby. Check your connection.")
                self.isInTeamLobby = false
                self.teamLobbyTicketId = nil
                self.currentTicketId = nil
                return nil
            }
        }
    }
    
    /// Sends an invite to a specific friend from the open team lobby via server `inviteToTeam3v3` CF.
    func sendTeamInvite(uid: String, friendName: String? = nil) {
        guard FirebaseService.shared.currentCharacter != nil else { return }
        guard !BlockedUsersStore.isBlocked(uid) else { return }

        // Enforce 3-slot cap locally before calling CF
        guard let idx = teamLobbySlots.firstIndex(where: { if case .bot = $0.state { return true } else { return false } }) else {
            return
        }
        let previousSlot = teamLobbySlots[idx]
        teamLobbySlots[idx] = TeamSlot(id: uid, state: .invited(uid: uid, name: friendName ?? "Inviting..."))

        Task {
            let resolvedTicketId: String?
            if let readyTask = self.teamLobbyReadyTask {
                resolvedTicketId = await readyTask.value
            } else {
                resolvedTicketId = self.currentTicketId
            }
            guard let ticketId = resolvedTicketId, !ticketId.isEmpty else {
                await MainActor.run {
                    if idx < self.teamLobbySlots.count, self.teamLobbySlots[idx].id == uid {
                        self.teamLobbySlots[idx] = previousSlot
                    }
                }
                return
            }
            do {
                let res = try await Functions.functions().httpsCallable("inviteToTeam3v3").call([
                    "ticketId": ticketId,
                    "targetUid": uid
                ])
                let ok = (res.data as? [String: Any])?["success"] as? Bool ?? false
                if !ok {
                    await MainActor.run {
                        if idx < self.teamLobbySlots.count, self.teamLobbySlots[idx].id == uid {
                            self.teamLobbySlots[idx] = previousSlot
                        }
                    }
                    return
                }
                // Server `inviteToTeam3v3` CF writes the in-app notification via Admin SDK.
            } catch {
                await MainActor.run {
                    if idx < self.teamLobbySlots.count, self.teamLobbySlots[idx].id == uid {
                        self.teamLobbySlots[idx] = previousSlot
                    }
                    self.matchmakingError = FirebaseService.userFacingCallableError(
                        error,
                        fallback: AppLanguageManager.shared.localized("Could not send team invite. Try again.")
                    )
                }
            }
        }
    }
    
    private func listenToTeamLobby(docRef: DocumentReference, battleId: String, hostPlayer: BattlePlayer) {
        teamLobbyListener?.remove()
        teamLobbyListener = db.collection("battles").document(battleId)
            .addSnapshotListener { [weak self] snapshot, error in
                guard let self = self, let snapshot = snapshot, snapshot.exists else { return }
                guard let battle = try? snapshot.data(as: Battle.self) else { return }
                
                // Update slot states: anyone who joined appears in localTeam
                let joinedIds = Set(battle.localTeam.map { $0.id })
                self.teamLobbySlots = self.teamLobbySlots.map { slot in
                    var updated = slot
                    if case .invited(let uid, _) = slot.state, joinedIds.contains(uid) {
                        if let player = battle.localTeam.first(where: { $0.id == uid }) {
                            updated.state = .joined(uid: uid, name: player.name, cls: player.characterClass)
                        }
                    }
                    return updated
                }
                
                // If battle is now active (host triggered start), stop listening
                if battle.status == .active {
                    self.teamLobbyListener?.remove()
                }
            }
    }
    
    /// Opens the 3v3 lobby and awaits its Firestore readiness before returning the ticket ID.
    func initTeamLobbyAndWait() async -> String? {
        initTeamLobby()
        if let readyTask = teamLobbyReadyTask {
            return await readyTask.value
        }
        return currentTicketId
    }

    /// Called when host taps GO NOW: awaits lobby commit if still in flight, then starts battle immediately.
    func startTeamBattleFromLobby() {
        teamLobbyListener?.remove()
        teamLobbyTicketId = nil
        isInTeamLobby = false
        isSearching = true
        matchmakingError = nil

        Task { @MainActor [weak self] in
            guard let self else { return }
            let resolvedTicketId: String?
            if let readyTask = self.teamLobbyReadyTask {
                resolvedTicketId = await readyTask.value
            } else {
                resolvedTicketId = self.currentTicketId
            }
            guard let ticketId = resolvedTicketId, !ticketId.isEmpty else {
                self.isSearching = false
                return
            }
            if let ticketDoc = try? await self.db.collection("matchmaking").document(ticketId).getDocument(),
               let bId = ticketDoc.data()?["battleId"] as? String {
                self.startTeamBattle(battleId: bId)
            } else {
                self.leaveMatch()
                self.matchmakingError = AppLanguageManager.shared.localized("Could not open 3v3 lobby. Check your connection.")
            }
        }
    }
    
    /// Fills ally slots via Cloud Function, then enters real opponent matchmaking queue.
    private func startTeamBattle(battleId: String) {
        _ = battleId
        guard let ticketId = currentTicketId else { return }
        teamLobbyListener?.remove()
        teamLobbyTicketId = nil
        isInTeamLobby = false

        Task {
            self.isSearching = true
            self.matchmakingError = nil
            // Rely on transactional `joinTeam` + `fillTeammatesWithBots` CFs instead of client-side
            // team array overwrites that can clobber concurrent guest joins.
            let filled = await fillTeammatesWithBots(ticketId: ticketId)
            guard filled else { return }

            let docRef = db.collection("matchmaking").document(ticketId)
            self.listenToTicketAsHost(docRef: docRef, type: .team3v3)
        }
    }
    
    /// Acceptor joins the 3v3 lobby via `joinTeam` CF (updates ticket.team + battle.localTeam).
    func acceptTeamInvite(_ ticket: MatchmakingTicket) {
        guard let char = FirebaseService.shared.currentCharacter else { return }
        FirebaseService.shared.applyEnergyRegenIfNeeded()
        guard (FirebaseService.shared.currentCharacter?.energy ?? 0) >= 10 else {
            self.incomingTeamInvite = nil
            self.matchmakingError = AppLanguageManager.shared.localized("Not enough energy for 3v3 (need 10).")
            return
        }
        guard let ticketId = ticket.id else {
            #if DEBUG
            print("acceptTeamInvite: no ticket id")
            #endif
            self.incomingTeamInvite = nil
            matchmakingError = "Invite expired. Ask your teammate to invite again."
            return
        }
        guard ticket.battleId != nil else {
            #if DEBUG
            print("acceptTeamInvite: no battleId on ticket")
            #endif
            self.incomingTeamInvite = nil
            matchmakingError = "Invite is incomplete. Ask your teammate to invite again."
            return
        }
        
        self.incomingTeamInvite = nil
        self.isSearching = false
        
        let myPlayer = BattlePlayer(
            id: char.id, name: char.username,
            characterClass: char.selectedClass,
            health: 100 + char.level * 10, maxHealth: 100 + char.level * 10,
            avatarName: char.avatarName
        )
        
        Task {
            do {
                let guestsData = [try Firestore.Encoder().encode(myPlayer)]
                let result = try await Functions.functions().httpsCallable("joinTeam").call([
                    "ticketId": ticketId,
                    "guests": guestsData
                ])
                guard let data = result.data as? [String: Any],
                      data["success"] as? Bool == true,
                      ((data["battleId"] as? String) ?? ticket.battleId) != nil else {
                    await MainActor.run {
                        self.matchmakingError = "Could not join team. The invite may have expired."
                    }
                    return
                }
                
                // Listen on the host's matchmaking ticket so if the host matches against another
                // 3v3 lobby (switching to `opponentTicket.battleId`), guests follow the authoritative battleId.
                await MainActor.run {
                    self.joinedTeamTicketId = ticketId
                    self.isWaitingForTeamHost = true
                    self.isSearching = true
                    self.currentSearchType = .team3v3
                }
                self.matchmakingListener?.remove()
                self.matchmakingListener = db.collection("matchmaking").document(ticketId)
                    .addSnapshotListener { [weak self] snapshot, _ in
                        guard let self = self else { return }
                        guard let snap = snapshot, snap.exists else {
                            // Host closed or cancelled the lobby before launching — stop spinner cleanly.
                            if self.activeBattle == nil && !self.isBattleStarting {
                                self.matchmakingListener?.remove()
                                self.matchmakingListener = nil
                                self.guestWaitTimeoutTask?.cancel()
                                self.joinedTeamTicketId = nil
                                self.isWaitingForTeamHost = false
                                self.isSearching = false
                                self.matchmakingError = AppLanguageManager.shared.localized("The team lobby was closed by the host.")
                            }
                            return
                        }
                        guard let updatedTicket = try? snap.data(as: MatchmakingTicket.self) else { return }
                        guard updatedTicket.status == .matched,
                              let matchedBattleId = updatedTicket.battleId,
                              !matchedBattleId.isEmpty else { return }

                        self.matchmakingListener?.remove()
                        self.guestWaitTimeoutTask?.cancel()
                        self.joinedTeamTicketId = nil
                        self.isWaitingForTeamHost = false
                        self.isSearching = false
                        self.isBattleStarting = true
                        self.listenToBattle(battleId: matchedBattleId)
                    }
                
                // Cancellable 120s guest timeout (cancelled if user leaves or starts a new search).
                self.guestWaitTimeoutTask?.cancel()
                self.guestWaitTimeoutTask = Task { [weak self] in
                    try? await Task.sleep(nanoseconds: 120_000_000_000)
                    guard !Task.isCancelled, let self = self else { return }
                    guard self.isWaitingForTeamHost, self.activeBattle == nil, self.pendingFriendBattle == nil else { return }
                    let timedOutTicketId = self.joinedTeamTicketId ?? ticketId
                    self.matchmakingListener?.remove()
                    self.matchmakingListener = nil
                    self.joinedTeamTicketId = nil
                    self.isWaitingForTeamHost = false
                    self.isSearching = false
                    self.matchmakingError = AppLanguageManager.shared.localized("The team lobby timed out.")
                    _ = try? await Functions.functions().httpsCallable("leaveTeamMatchmaking").call([
                        "ticketId": timedOutTicketId
                    ])
                }
            } catch {
                #if DEBUG
                print("acceptTeamInvite failed: \(error)")
                #endif
                await MainActor.run {
                    self.matchmakingError = FirebaseService.userFacingCallableError(
                        error,
                        fallback: AppLanguageManager.shared.localized("Could not join team. Try again.")
                    )
                }
            }
        }
    }
    
    /// Decline a 3v3 team invite via server callable (matchmaking rules restrict invited updates).
    func declineTeamInvite(_ ticket: MatchmakingTicket) {
        self.incomingTeamInvite = nil
        guard let ticketId = ticket.id else { return }
        
        Task {
            do {
                _ = try await Functions.functions().httpsCallable("declineTeamInvite").call([
                    "ticketId": ticketId
                ])
            } catch {
                #if DEBUG
                print("declineTeamInvite failed: \(error.localizedDescription)")
                #endif
            }
        }
    }
    

    // MARK: - Friend Duels (Direct, no matchmaking queue)
    
    enum NotificationChallengeResolution: Equatable {
        case duel
        case teamInvite
        case expired
    }

    nonisolated static func evaluateNotificationChallenge(
        ticket: MatchmakingTicket?,
        myUid: String,
        expectedType: String,
        blockedUIDs: Set<String>
    ) -> NotificationChallengeResolution {
        guard !myUid.isEmpty, let ticket, !blockedUIDs.contains(ticket.uid) else {
            return .expired
        }
        if expectedType == "teamInvite" || ticket.status == .searchingTeammates {
            let isInvited = ticket.status == .searchingTeammates
                && (ticket.pendingInvites?.contains(myUid) == true)
            return isInvited ? .teamInvite : .expired
        }
        let isWaitingDuel = ticket.status == .waitingForFriend && ticket.targetUid == myUid
        return isWaitingDuel ? .duel : .expired
    }

    /// Validates an incoming duel/team invite tapped from a push or in-app notification,
    /// surfacing the challenge banner if still active or a clear expiry toast otherwise.
    func openChallengeFromNotification(ticketId: String?, expectedType: String) {
        guard activeBattle == nil else { return }
        if let ticketId, !ticketId.isEmpty {
            if let duel = incomingDuel, duel.id == ticketId {
                return
            }
            if let invite = incomingTeamInvite, invite.id == ticketId {
                return
            }
        } else if (expectedType == "duel" && incomingDuel != nil) || (expectedType == "teamInvite" && incomingTeamInvite != nil) {
            return
        }

        guard let ticketId, !ticketId.isEmpty else {
            self.matchmakingError = AppLanguageManager.shared.localized("This challenge has expired or was cancelled.")
            return
        }

        let myUid = FirebaseService.shared.currentCharacter?.id ?? Auth.auth().currentUser?.uid ?? ""
        guard !myUid.isEmpty else { return }

        Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                let snap = try await self.db.collection("matchmaking").document(ticketId).getDocument()
                let ticket = snap.exists ? (try? snap.data(as: MatchmakingTicket.self)) : nil
                let resolution = Self.evaluateNotificationChallenge(
                    ticket: ticket,
                    myUid: myUid,
                    expectedType: expectedType,
                    blockedUIDs: BlockedUsersStore.blockedUIDs
                )
                switch resolution {
                case .duel:
                    self.incomingDuel = ticket
                case .teamInvite:
                    self.incomingTeamInvite = ticket
                case .expired:
                    self.matchmakingError = AppLanguageManager.shared.localized("This challenge has expired or was cancelled.")
                }
            } catch {
                self.matchmakingError = AppLanguageManager.shared.localized("This challenge has expired or was cancelled.")
            }
        }
    }

    /// Challenger creates the battle document immediately and waits for acceptor to fill in their player.
    func challengeFriend(friendUid: String, friendName: String? = nil) {
        guard let char = FirebaseService.shared.currentCharacter else { return }
        guard activeBattle == nil && !isSearching else {
            matchmakingError = "Finish your current match search first."
            return
        }

        if BlockedUsersStore.isBlocked(friendUid) {
            matchmakingError = "You've blocked this player."
            return
        }
        
        FirebaseService.shared.applyEnergyRegenIfNeeded()
        guard (FirebaseService.shared.currentCharacter?.energy ?? 0) >= 10 else {
            matchmakingError = AppLanguageManager.shared.localized("Not enough energy for a duel (need 10).")
            return
        }
        
        self.currentSearchType = .duel1v1
        self.pendingDuelTargetName = friendName
        self.friendDuelWaitSecondsRemaining = 60
        isSearching = true
        matchmakingError = nil
        
        let myPlayer = BattlePlayer(
            id: char.id, name: char.username,
            characterClass: char.selectedClass,
            health: 100 + char.level * 10, maxHealth: 100 + char.level * 10,
            avatarName: char.avatarName
        )
        
        // Write a placeholder battle: localTeam = challenger, opponentTeam = empty (filled on accept)
        let battleId = "fduel_\(UUID().uuidString)"
        let placeholder = Battle(
            id: battleId, type: .duel1v1, status: .searching,
            localTeam: [myPlayer], opponentTeam: [], secondsRemaining: 60
        )
        var duelPlaceholder = placeholder
        duelPlaceholder.ensureParticipantUids()
        
        let ticket = MatchmakingTicket(
            uid: char.id, playerClass: char.selectedClass, playerLevel: char.level,
            playerAvatar: char.avatarName ?? "avatar_knight", playerName: char.username,
            status: .waitingForFriend, teamType: .duel1v1, team: [myPlayer], targetUid: friendUid
        )
        
        Task { [weak self] in
            guard let self else { return }
            let charged = await FirebaseService.shared.consumeEnergyAsync(amount: 10)
            guard charged else {
                self.isSearching = false
                self.friendDuelWaitSecondsRemaining = nil
                self.pendingDuelTargetName = nil
                self.matchmakingError = AppLanguageManager.shared.localized("Not enough energy for a duel (need 10).")
                return
            }
            // If user cancelled while consumeEnergyAsync was in-flight, refund immediately and abort.
            guard !Task.isCancelled, self.isSearching else {
                FirebaseService.shared.refundEnergy(amount: 10)
                return
            }
            self.pendingMatchEnergyCharge = 10

            do {
                let duelBattleData = try Self.encodePlaceholderBattle(duelPlaceholder)
                try await self.db.collection("battles").document(battleId).setData(duelBattleData)
                
                var ticketData: [String: Any] = (try? Firestore.Encoder().encode(ticket)) ?? [:]
                ticketData["battleId"] = battleId
                ticketData["createdAt"] = FieldValue.serverTimestamp()
                let docRef = self.db.collection("matchmaking").document()
                try await docRef.setData(ticketData)
                let ticketId = docRef.documentID
                self.currentTicketId = ticketId
                // Server `onMatchmakingTicketCreated` trigger writes the in-app duel notification via Admin SDK.
                
                // Listen for battle to become active OR declined
                self.matchmakingListener?.remove()
                self.matchmakingListener = self.db.collection("battles").document(battleId)
                    .addSnapshotListener { [weak self] snapshot, error in
                        guard let self = self, let snapshot = snapshot, snapshot.exists else { return }
                        guard let battle = try? snapshot.data(as: Battle.self) else { return }
                        if battle.status == .completed || battle.winnerId == "declined" {
                            self.leaveMatch()
                            self.matchmakingError = AppLanguageManager.shared.localized("Duel challenge was declined.")
                            return
                        }
                        guard battle.status == .active, !battle.opponentTeam.isEmpty else { return }
                        
                        self.friendDuelTimeoutTask?.cancel()
                        self.friendDuelTimeoutTask = nil
                        self.friendDuelWaitSecondsRemaining = nil
                        self.pendingDuelTargetName = nil
                        self.matchmakingListener?.remove()
                        self.currentTicketId = nil
                        self.pendingMatchEnergyCharge = 0
                        self.isSearching = false
                        
                        // Build challenger-perspective battle (challenger is localTeam)
                        var clientBattle = battle
                        clientBattle.localTeam = battle.localTeam
                        clientBattle.opponentTeam = battle.opponentTeam
                        self.startFriendBattleCountdown(battle: clientBattle)
                    }
                
                // Visible 60-second cancellable countdown
                self.friendDuelTimeoutTask?.cancel()
                self.friendDuelTimeoutTask = Task { @MainActor [weak self] in
                    for remaining in stride(from: 59, through: 0, by: -1) {
                        try? await Task.sleep(for: .seconds(1))
                        guard !Task.isCancelled, let self, self.currentTicketId == ticketId else { return }
                        self.friendDuelWaitSecondsRemaining = remaining
                    }
                    guard !Task.isCancelled, let self, self.currentTicketId == ticketId else { return }
                    self.leaveMatch()
                    self.matchmakingError = AppLanguageManager.shared.localized("Friend duel challenge expired without a response.")
                }
            } catch {
                #if DEBUG
                print("Failed to challenge friend: \(error)")
                #endif
                self.friendDuelTimeoutTask?.cancel()
                self.friendDuelTimeoutTask = nil
                self.friendDuelWaitSecondsRemaining = nil
                self.pendingDuelTargetName = nil
                self.isSearching = false
                self.refundPendingMatchEnergy()
                self.matchmakingError = AppLanguageManager.shared.localized("Could not send duel challenge. Check your connection.")
            }
        }
    }
    
    /// Acceptor fills in their player on the battle document, marking it active immediately.
    func acceptDuel(_ ticket: MatchmakingTicket) {
        guard FirebaseService.shared.currentCharacter != nil else { return }
        FirebaseService.shared.applyEnergyRegenIfNeeded()
        guard let char = FirebaseService.shared.currentCharacter else { return }
        guard char.energy >= 10 else {
            self.matchmakingError = AppLanguageManager.shared.localized("Not enough energy for a duel (need 10).")
            return
        }
        guard let ticketId = ticket.id else {
            #if DEBUG
            print("acceptDuel: no ticket id")
            #endif
            self.incomingDuel = nil
            return
        }
        
        self.incomingDuel = nil
        self.isSearching = false
        
        let acceptorPlayer = BattlePlayer(
            id: char.id, name: char.username,
            characterClass: char.selectedClass,
            health: 100 + char.level * 10, maxHealth: 100 + char.level * 10,
            avatarName: char.avatarName
        )
        
        Task {
            do {
                let functions = Functions.functions()
                let acceptorPayload: [String: Any] = [
                    "id": acceptorPlayer.id,
                    "name": acceptorPlayer.name,
                    "characterClass": acceptorPlayer.characterClass.rawValue,
                    "health": acceptorPlayer.health,
                    "maxHealth": acceptorPlayer.maxHealth,
                    "avatarName": acceptorPlayer.avatarName ?? "avatar_knight"
                ]
                let result = try await functions.httpsCallable("acceptFriendDuel").call([
                    "ticketId": ticketId,
                    "acceptor": acceptorPayload
                ])
                
                guard let data = result.data as? [String: Any],
                      let battleId = data["battleId"] as? String else {
                    throw NSError(domain: "FitRPG", code: 1, userInfo: [NSLocalizedDescriptionKey: "Bad accept response"])
                }
                
                let challengerPlayer: BattlePlayer
                if let challengerData = data["challenger"] as? [String: Any],
                   let decoded = try? Firestore.Decoder().decode(BattlePlayer.self, from: challengerData) {
                    challengerPlayer = decoded
                } else {
                    challengerPlayer = ticket.team?.first ?? BattlePlayer(
                        id: ticket.uid, name: ticket.playerName,
                        characterClass: ticket.playerClass,
                        health: 100 + ticket.playerLevel * 10, maxHealth: 100 + ticket.playerLevel * 10,
                        avatarName: ticket.playerAvatar
                    )
                }
                
                let clientBattle = Battle(
                    id: battleId, type: .duel1v1, status: .active,
                    localTeam: [acceptorPlayer], opponentTeam: [challengerPlayer],
                    createdByServer: true,
                    secondsRemaining: 60
                )
                self.startFriendBattleCountdown(battle: clientBattle)
            } catch {
                #if DEBUG
                print("acceptDuel failed: \(error)")
                #endif
                let ns = error as NSError
                let serverMsg = ns.localizedDescription.trimmingCharacters(in: .whitespacesAndNewlines)
                let message: String
                if ns.domain == FunctionsErrorDomain,
                   let code = FunctionsErrorCode(rawValue: ns.code),
                   (code == .failedPrecondition || code == .resourceExhausted || code == .invalidArgument || code == .notFound),
                   !serverMsg.isEmpty {
                    message = AppLanguageManager.localizedString(serverMsg)
                } else {
                    message = FirebaseService.userFacingCallableError(
                        error,
                        fallback: AppLanguageManager.shared.localized("Could not join duel. The challenge may have expired.")
                    )
                }
                matchmakingError = message
                FirebaseService.shared.lastActionError = message
            }
        }
    }
    
    /// Starts a 3-second countdown, then launches the friend battle.
    private func startFriendBattleCountdown(battle: Battle) {
        pendingMatchEnergyCharge = 0 // Match is on — keep the energy cost
        self.pendingFriendBattle = battle
        self.friendDuelCountdown = 3
        self.countdownTimer?.invalidate()
        
        let battleId = battle.id
        var remaining = 3
        self.countdownTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] timer in
            remaining -= 1
            let nextRemaining = remaining
            if nextRemaining <= 0 {
                timer.invalidate()
            }
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.friendDuelCountdown = nextRemaining
                if nextRemaining <= 0 {
                    self.countdownTimer = nil
                    self.friendDuelCountdown = nil
                    self.activeBattle = self.pendingFriendBattle
                    self.pendingFriendBattle = nil
                    self.listenToBattle(battleId: battleId)
                }
            }
        }
    }
    
    func declineDuel(_ ticket: MatchmakingTicket) {
        self.incomingDuel = nil
        guard let id = ticket.id else { return }
        Task {
            do {
                let functions = Functions.functions()
                _ = try await functions.httpsCallable("declineFriendDuel").call(["ticketId": id])
            } catch {
                #if DEBUG
                print("declineFriendDuel failed: \(error.localizedDescription)")
                #endif
            }
        }
    }
    
    private func refundPendingMatchEnergy() {
        guard pendingMatchEnergyCharge > 0 else { return }
        let amount = pendingMatchEnergyCharge
        pendingMatchEnergyCharge = 0
        FirebaseService.shared.refundEnergy(amount: amount)
    }
    
    // MARK: - Core Matchmaking
    
    func startMatchmaking(for characterClass: CharacterClass, type: BattleType = .duel1v1) {
        guard let char = FirebaseService.shared.currentCharacter else { return }

        // World Boss / raid MM is not a PvP queue — send players to Raid tab (avoids energy leak).
        if type == .worldBoss || type == .bossRaid {
            matchmakingError = type == .worldBoss
                ? "Open the Raids tab to attack the World Boss."
                : "Boss raids require an active World Boss in the Raids tab."
            return
        }
        
        // PVP costs 10 energy — pre-check locally, then await server spend before calling matchmaking CFs
        // so `pendingEnergyCharges` is guaranteed committed before `matchWithOpponent` runs (prevents 20-energy double spend).
        FirebaseService.shared.applyEnergyRegenIfNeeded()
        guard (FirebaseService.shared.currentCharacter?.energy ?? 0) >= 10 else {
            matchmakingError = AppLanguageManager.shared.localized("Not enough energy (need 10)")
            return
        }

        self.currentSearchType = type
        isSearching = true
        matchmakingError = nil

        let localTeam: [BattlePlayer] = [
            BattlePlayer(
                id: char.id,
                name: char.username,
                characterClass: characterClass,
                health: 100 + char.level * 10,
                maxHealth: 100 + char.level * 10,
                avatarName: char.avatarName
            )
        ]

        let initialStatus: MatchmakingStatus = (type == .team3v3) ? .searchingTeammates : .searchingOpponent

        Task {
            let spent = await FirebaseService.shared.consumeEnergyAsync(amount: 10)
            guard spent else {
                self.isSearching = false
                self.matchmakingError = AppLanguageManager.shared.localized("Not enough energy (need 10)")
                return
            }
            // If user cancelled while consumeEnergyAsync was in-flight, refund immediately so 10 EN is never leaked.
            guard !Task.isCancelled, self.isSearching else {
                FirebaseService.shared.refundEnergy(amount: 10)
                return
            }
            self.pendingMatchEnergyCharge = 10

            if initialStatus == .searchingTeammates {
                let snapshot = try? await db.collection("matchmaking")
                    .whereField("status", isEqualTo: MatchmakingStatus.searchingTeammates.rawValue)
                    .whereField("teamType", isEqualTo: type.rawValue)
                    .limit(to: 5)
                    .getDocuments()

                let blocked = BlockedUsersStore.blockedUIDs
                let potentialMatches = snapshot?.documents.compactMap { try? $0.data(as: MatchmakingTicket.self) }
                    .filter { ticket in
                        guard ticket.uid != char.id, !blocked.contains(ticket.uid) else { return false }
                        if let team = ticket.team, team.contains(where: { blocked.contains($0.id) }) { return false }
                        return (ticket.team?.count ?? 1) + localTeam.count <= 3
                    } ?? []
                
                if let opponentTicket = potentialMatches.first, let opponentTicketId = opponentTicket.id {
                    let success = try? await joinTeam(ticketId: opponentTicketId, guests: localTeam)
                    if success == true {
                        self.joinedTeamTicketId = opponentTicketId
                        self.listenToTicketAsGuest(ticketId: opponentTicketId)
                        return
                    }
                }
                await createOwnTicket(myChar: char, myClass: characterClass, type: type, myTeam: localTeam, initialStatus: initialStatus)
            } else if initialStatus == .searchingOpponent {
                // Always create our ticket first so matchWithOpponent always has myTicketId
                // (server rejects calls without it — the old pre-ticket fast path always failed).
                await createOwnTicket(myChar: char, myClass: characterClass, type: type, myTeam: localTeam, initialStatus: initialStatus)
                guard let myTicketId = self.currentTicketId, self.isSearching else { return }

                @MainActor
                func tryMatchWithExistingOpponent() async -> Bool {
                    let snapshot = try? await db.collection("matchmaking")
                        .whereField("status", isEqualTo: MatchmakingStatus.searchingOpponent.rawValue)
                        .whereField("teamType", isEqualTo: type.rawValue)
                        .limit(to: 5)
                        .getDocuments()
                    
                    let tickets = snapshot?.documents.compactMap { try? $0.data(as: MatchmakingTicket.self) } ?? []
                    let blocked = BlockedUsersStore.blockedUIDs
                    let potentialMatches = tickets.filter { ticket in
                        guard ticket.uid != char.id, ticket.id != myTicketId, !blocked.contains(ticket.uid) else { return false }
                        if let team = ticket.team, team.contains(where: { blocked.contains($0.id) }) { return false }
                        return true
                    }
                    
                    if let opponentTicket = potentialMatches.first, let opponentTicketId = opponentTicket.id {
                        let success = try? await matchWithOpponent(opponentTicketId: opponentTicketId, opponent: opponentTicket, myTeam: localTeam)
                        return success == true
                    }
                    return false
                }
                
                if await tryMatchWithExistingOpponent() {
                    self.opponentFallbackTimer?.invalidate()
                    self.opponentFallbackTimer = nil
                    self.matchmakingListener?.remove()
                    let ticketToDelete = myTicketId
                    self.currentTicketId = nil
                    self.scheduleDelayedTicketDelete(ticketToDelete)
                    return
                }
                
                let jitter = Double.random(in: 0.5...1.5)
                try? await Task.sleep(nanoseconds: UInt64(jitter * 1_000_000_000))
                guard self.isSearching, self.currentTicketId == myTicketId else { return }
                if await tryMatchWithExistingOpponent() {
                    self.opponentFallbackTimer?.invalidate()
                    self.opponentFallbackTimer = nil
                    self.matchmakingListener?.remove()
                    let ticketToDelete = myTicketId
                    self.currentTicketId = nil
                    self.scheduleDelayedTicketDelete(ticketToDelete)
                }
                // Host listener + bot fallback continue if still unmatched
            } else {
                await createOwnTicket(myChar: char, myClass: characterClass, type: type, myTeam: localTeam, initialStatus: initialStatus)
            }
        }
    }
    
    private func joinTeam(ticketId: String, guests: [BattlePlayer]) async throws -> Bool {
        let functions = Functions.functions()
        do {
            let guestsData = guests.compactMap { try? Firestore.Encoder().encode($0) }
            let result = try await functions.httpsCallable("joinTeam").call([
                "ticketId": ticketId,
                "guests": guestsData
            ])
            if let data = result.data as? [String: Any], let success = data["success"] as? Bool {
                return success
            }
        } catch {
            #if DEBUG
            print("Join team failed: \(error)")
            #endif
            await MainActor.run {
                self.matchmakingError = "Could not join team. Try again."
            }
        }
        return false
    }

    private func matchWithOpponent(opponentTicketId: String, opponent: MatchmakingTicket, myTeam: [BattlePlayer]) async throws -> Bool {
        let functions = Functions.functions()
        do {
            var payload: [String: Any] = ["opponentTicketId": opponentTicketId]
            if let myTicketId = currentTicketId {
                payload["myTicketId"] = myTicketId
            }
            let result = try await functions.httpsCallable("matchWithOpponent").call(payload)
            
            if let data = result.data as? [String: Any], 
               let success = data["success"] as? Bool, success,
               let newBattleId = data["battleId"] as? String {
                
                // Decode the actual opponent data returned by server
                var finalOpponent = opponent
                if let oppData = data["opponentData"] as? [String: Any],
                   let decodedOpponent = try? Firestore.Decoder().decode(MatchmakingTicket.self, from: oppData) {
                    finalOpponent = decodedOpponent
                }
                
                return await createBattleDocument(battleId: newBattleId, myTeam: myTeam, opponent: finalOpponent)
            }
        } catch {
            #if DEBUG
            print("Match with opponent failed: \(error)")
            #endif
            await MainActor.run {
                self.matchmakingError = FirebaseService.userFacingCallableError(
                    error,
                    fallback: "Match failed. Still searching…"
                )
            }
        }
        return false
    }

    private func createOwnTicket(myChar: Character, myClass: CharacterClass, type: BattleType, myTeam: [BattlePlayer], initialStatus: MatchmakingStatus) async {
        let ticket = MatchmakingTicket(
            uid: myChar.id, playerClass: myClass, playerLevel: myChar.level,
            playerAvatar: myChar.avatarName ?? "avatar_knight", playerName: myChar.username,
            status: initialStatus, teamType: type, team: myTeam
        )
        
        do {
            var ticketData = try Firestore.Encoder().encode(ticket)
            ticketData["createdAt"] = FieldValue.serverTimestamp()
            let docRef = db.collection("matchmaking").document()
            try await docRef.setData(ticketData)
            self.currentTicketId = docRef.documentID
            self.listenToTicketAsHost(docRef: docRef, type: type)
        } catch {
            #if DEBUG
            print("Failed to create ticket: \(error)")
            #endif
            isSearching = false
            refundPendingMatchEnergy()
            matchmakingError = AppLanguageManager.shared.localized("Could not enter matchmaking queue.")
        }
    }
    
    private func listenToTicketAsHost(docRef: DocumentReference, type: BattleType) {
        self.matchmakingListener?.remove()
        self.matchmakingListener = docRef.addSnapshotListener { [weak self] snapshot, error in
            guard let self = self, !self.isBotFallbackInFlight, let snapshot = snapshot, snapshot.exists else { return }
            guard let ticket = try? snapshot.data(as: MatchmakingTicket.self) else { return }
            
            if ticket.status == .searchingTeammates {
                if self.teammateFallbackTimer == nil {
                    let capturedTicketId = docRef.documentID
                    // Fast 6s teammate bot fill so 3v3 queues never feel stuck
                    self.teammateFallbackTimer = Timer.scheduledTimer(withTimeInterval: 6.0, repeats: false) { [weak self] _ in
                        Task { @MainActor [weak self] in
                            guard let self, self.currentTicketId == capturedTicketId, !self.isBattleStarting else { return }
                            _ = await self.fillTeammatesWithBots(ticketId: capturedTicketId)
                        }
                    }
                }
            } else if ticket.status == .searchingOpponent {
                self.teammateFallbackTimer?.invalidate()
                self.teammateFallbackTimer = nil
                if self.opponentFallbackTimer == nil {
                    let capturedTicketId = docRef.documentID
                    // 10s gives real players two scan windows (0s + 2.5s) while guaranteeing a fast bot match.
                    self.opponentFallbackTimer = Timer.scheduledTimer(withTimeInterval: 10.0, repeats: false) { [weak self] _ in
                        Task { @MainActor [weak self] in
                            guard let self,
                                  self.currentTicketId == capturedTicketId,
                                  !self.isBattleStarting,
                                  !self.isBotFallbackInFlight,
                                  self.isSearching else { return }
                            await self.triggerOpponentBotFallback(ticket: ticket, type: type)
                        }
                    }
                    
                    // Re-scan for opponents 2.5s after creating our own ticket.
                    // This catches players who created their ticket milliseconds after our initial scan,
                    // which is the most common race-condition scenario.
                    Task { @MainActor [weak self] in
                        guard let self = self else { return }
                        try? await Task.sleep(nanoseconds: 2_500_000_000)
                        guard self.currentTicketId == capturedTicketId,
                              !self.isBattleStarting,
                              !self.isBotFallbackInFlight,
                              self.isSearching else { return }
                        
                        guard let char = FirebaseService.shared.currentCharacter else { return }
                        let snapshot = try? await self.db.collection("matchmaking")
                            .whereField("status", isEqualTo: MatchmakingStatus.searchingOpponent.rawValue)
                            .whereField("teamType", isEqualTo: type.rawValue)
                            .limit(to: 5)
                            .getDocuments()
                        
                        let myTicketDoc = try? await docRef.getDocument()
                        guard self.currentTicketId == capturedTicketId,
                              !self.isBattleStarting,
                              !self.isBotFallbackInFlight,
                              self.isSearching else { return }
                        guard let myCurrentTicket = try? myTicketDoc?.data(as: MatchmakingTicket.self),
                              myCurrentTicket.status == .searchingOpponent else { return }
                        
                        let blocked = BlockedUsersStore.blockedUIDs
                        let potentialMatches = snapshot?.documents.compactMap { try? $0.data(as: MatchmakingTicket.self) }
                            .filter { $0.uid != char.id && !blocked.contains($0.uid) } ?? []
                        
                        if let opponentTicket = potentialMatches.first, let opponentTicketId = opponentTicket.id {
                            // Build local team from current ticket
                            let myTeam = myCurrentTicket.team ?? []
                            // matchWithOpponent calls createBattleDocument + listenToBattle internally
                            let matched = try? await self.matchWithOpponent(
                                opponentTicketId: opponentTicketId,
                                opponent: opponentTicket,
                                myTeam: myTeam
                            )
                            if matched == true {
                                // Successfully matched — cancel bot fallback timer and own listener
                                self.opponentFallbackTimer?.invalidate()
                                self.opponentFallbackTimer = nil
                                self.matchmakingListener?.remove()
                                self.currentTicketId = nil
                                // Delay deletion so 3v3 human guests reliably receive status == .matched
                                self.scheduleDelayedTicketDelete(docRef.documentID)
                            }
                        }
                    }
                }
            } else if ticket.status == .matched, let battleId = ticket.battleId {
                // Battle found — guard against leaveMatch race condition
                self.isBattleStarting = true
                self.matchmakingListener?.remove()
                self.teammateFallbackTimer?.invalidate()
                self.teammateFallbackTimer = nil
                self.opponentFallbackTimer?.invalidate()
                self.opponentFallbackTimer = nil
                self.scheduleDelayedTicketDelete(docRef.documentID)
                self.listenToBattle(battleId: battleId)
            }
        }
    }

    private func listenToTicketAsGuest(ticketId: String) {
        let docRef = db.collection("matchmaking").document(ticketId)
        self.matchmakingListener?.remove()
        self.matchmakingListener = docRef.addSnapshotListener { [weak self] snapshot, error in
            guard let self = self else { return }
            guard let snapshot = snapshot, snapshot.exists else {
                if self.activeBattle == nil && !self.isBattleStarting {
                    self.matchmakingListener?.remove()
                    self.matchmakingListener = nil
                    self.guestWaitTimeoutTask?.cancel()
                    self.guestWaitTimeoutTask = nil
                    self.joinedTeamTicketId = nil
                    self.isWaitingForTeamHost = false
                    self.isSearching = false
                    self.refundPendingMatchEnergy()
                    self.matchmakingError = AppLanguageManager.shared.localized("The team lobby was closed by the host.")
                }
                return
            }
            guard let ticket = try? snapshot.data(as: MatchmakingTicket.self) else { return }
            
            if ticket.status == .matched, let battleId = ticket.battleId {
                // Guard against leaveMatch race condition
                self.isBattleStarting = true
                self.matchmakingListener?.remove()
                self.guestWaitTimeoutTask?.cancel()
                self.guestWaitTimeoutTask = nil
                self.joinedTeamTicketId = nil
                self.listenToBattle(battleId: battleId)
            }
        }

        // Cancellable 120s timeout so open-queue 3v3 guests never hang indefinitely if the host disappears.
        self.guestWaitTimeoutTask?.cancel()
        self.guestWaitTimeoutTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 120_000_000_000)
            guard !Task.isCancelled, let self = self else { return }
            guard self.joinedTeamTicketId == ticketId,
                  self.activeBattle == nil,
                  !self.isBattleStarting else { return }
            self.matchmakingListener?.remove()
            self.matchmakingListener = nil
            self.joinedTeamTicketId = nil
            self.isWaitingForTeamHost = false
            self.isSearching = false
            self.refundPendingMatchEnergy()
            self.matchmakingError = AppLanguageManager.shared.localized("The team lobby timed out.")
            _ = try? await Functions.functions().httpsCallable("leaveTeamMatchmaking").call([
                "ticketId": ticketId
            ])
        }
    }


    @discardableResult
    private func fillTeammatesWithBots(ticketId: String) async -> Bool {
        let functions = Functions.functions()
        do {
            let result = try await functions.httpsCallable("fillTeammatesWithBots").call([
                "ticketId": ticketId
            ])
            if let data = result.data as? [String: Any], let success = data["success"] as? Bool, success {
                #if DEBUG
                print("Successfully filled teammates with bots via server")
                #endif
                return true
            }
            let message = AppLanguageManager.shared.localized("Could not assemble 3v3 team. Energy refunded — please try again.")
            self.leaveMatch()
            self.matchmakingError = message
            FirebaseService.shared.lastActionError = message
            return false
        } catch {
            #if DEBUG
            print("Failed to fill teammates with bots on server: \(error)")
            #endif
            // Never fall back to unstamped local team fills that would produce an unrewardable match.
            let message = FirebaseService.userFacingCallableError(
                error,
                fallback: AppLanguageManager.shared.localized("Could not assemble 3v3 team. Check your connection and try again.")
            )
            self.leaveMatch()
            self.matchmakingError = message
            FirebaseService.shared.lastActionError = message
            return false
        }
    }

    private static func decodeBattlePlayers(from rawArray: Any?) -> [BattlePlayer] {
        guard let list = rawArray as? [Any] else { return [] }
        return list.compactMap { item in
            guard let dict = item as? [String: Any],
                  let id = dict["id"] as? String,
                  let name = dict["name"] as? String,
                  let charClassStr = dict["characterClass"] as? String,
                  let charClass = CharacterClass(rawValue: charClassStr),
                  let health = dict["health"] as? Int,
                  let maxHealth = dict["maxHealth"] as? Int else {
                return nil
            }
            return BattlePlayer(
                id: id,
                name: name,
                characterClass: charClass,
                health: health,
                maxHealth: maxHealth,
                reps: dict["reps"] as? Int ?? 0,
                shield: dict["shield"] as? Int ?? 0,
                avatarName: dict["avatarName"] as? String
            )
        }
    }

    private func triggerOpponentBotFallback(ticket: MatchmakingTicket, type: BattleType) async {
        guard let ticketId = ticket.id else { return }
        guard !isBotFallbackInFlight, !isBattleStarting, isSearching, currentTicketId == ticketId else { return }
        isBotFallbackInFlight = true
        defer { isBotFallbackInFlight = false }
        
        let functions = Functions.functions()
        do {
            let result = try await functions.httpsCallable("triggerOpponentBotFallback").call([
                "ticketId": ticketId,
                "type": type.rawValue
            ])
            guard !self.isBattleStarting, self.isSearching, self.currentTicketId == ticketId else { return }
            if let data = result.data as? [String: Any], let success = data["success"] as? Bool, success {
                #if DEBUG
                print("Successfully triggered opponent bot fallback via server")
                #endif
                if let battleId = data["battleId"] as? String {
                    self.isBattleStarting = true
                    self.matchmakingListener?.remove()
                    if let battleDict = data["battleData"] as? [String: Any] {
                        var decodedOppTeam = Self.decodeBattlePlayers(from: battleDict["opponentTeam"])
                        
                        // If parsing failed for ANY reason, fallback to a locally generated bot
                        if decodedOppTeam.isEmpty {
                            #if DEBUG
                            print("Server returned empty or unparseable bot team. Generating bot locally.")
                            #endif
                            let identity = BotRoster.makeOpponent(index: 0, preferredClass: .swordsman)
                            decodedOppTeam.append(identity.asBattlePlayer(
                                id: "bot_fallback_\(UUID().uuidString)",
                                health: 100 + (ticket.playerLevel * 10)
                            ))
                        } else {
                            decodedOppTeam.normalizeBattleAvatars()
                        }
                        
                        var myTeam = Self.decodeBattlePlayers(from: battleDict["localTeam"])
                        if myTeam.isEmpty {
                            myTeam = ticket.team ?? []
                        }
                        myTeam.normalizeBattleAvatars()
                        if myTeam.isEmpty {
                            myTeam.append(BattlePlayer(
                                id: ticket.uid,
                                name: ticket.playerName,
                                characterClass: ticket.playerClass,
                                health: 100 + (ticket.playerLevel * 10),
                                maxHealth: 100 + (ticket.playerLevel * 10),
                                avatarName: ticket.playerAvatar
                            ))
                        }
                        
                        var clientBattle = Battle(
                            id: battleId,
                            type: type,
                            status: .active,
                            localTeam: myTeam,
                            opponentTeam: decodedOppTeam,
                            createdByServer: true,
                            secondsRemaining: 60
                        )
                        clientBattle.normalizeParticipantAvatars()
                        
                        self.battleLocalStartAt[battleId] = Date()
                        self.isBattleHost = true
                        self.activeBattle = clientBattle
                        self.startBotCombatIfNeeded(for: clientBattle)
                        self.currentTicketId = nil
                        self.isSearching = false
                    } else {
                        #if DEBUG
                        print("Failed to cast battleData to [String: Any]. Type was: \(String(describing: Swift.type(of: data["battleData"])))")
                        #endif
                    }    
                    self.listenToBattle(battleId: battleId)
                    return
                }
            }
            // Server returned success=false or omitted battleId: tear down cleanly instead of sticking on Searching.
            self.teardownFailedBotFallback(error: nil)
        } catch {
            #if DEBUG
            print("Failed to trigger opponent bot fallback on server: \(error)")
            #endif
            guard !self.isBattleStarting, self.isSearching, self.currentTicketId == ticketId else { return }
            self.teardownFailedBotFallback(error: error)
        }
    }

    private func teardownFailedBotFallback(error: Error?) {
        // Never launch an unstamped local battle that will fail `resolvePvPBattle` after 60s.
        // Tear down cleanly, refund energy, and surface a retryable error.
        self.matchmakingListener?.remove()
        self.matchmakingListener = nil
        self.opponentFallbackTimer?.invalidate()
        self.opponentFallbackTimer = nil
        self.teammateFallbackTimer?.invalidate()
        self.teammateFallbackTimer = nil
        if let tid = self.currentTicketId {
            self.currentTicketId = nil
            Task { try? await self.db.collection("matchmaking").document(tid).delete() }
        }
        self.isSearching = false
        self.isBattleStarting = false
        self.refundPendingMatchEnergy()
        let fallbackMsg = AppLanguageManager.shared.localized("Could not start match. Check your connection and try again.")
        if let error {
            self.matchmakingError = FirebaseService.userFacingCallableError(error, fallback: fallbackMsg)
        } else {
            self.matchmakingError = fallbackMsg
        }
    }

    private func createBattleDocument(battleId: String, myTeam: [BattlePlayer], opponent: MatchmakingTicket) async -> Bool {
        _ = (myTeam, opponent)
        do {
            let battleRef = db.collection("battles").document(battleId)
            var existing = try await battleRef.getDocument()
            if !(existing.exists && (existing.data()?["createdByServer"] as? Bool) == true) {
                // Brief retry in case Cloud Function battle creation is still replicating.
                try? await Task.sleep(nanoseconds: 300_000_000)
                existing = try await battleRef.getDocument()
            }
            guard existing.exists,
                  (existing.data()?["createdByServer"] as? Bool) == true else {
                // Never create an unstamped client battle document that server `resolvePvPBattle` will reject.
                let message = AppLanguageManager.shared.localized("Could not verify server battle. Energy refunded — please try again.")
                self.leaveMatch()
                self.matchmakingError = message
                FirebaseService.shared.lastActionError = message
                return false
            }
            self.matchmakingError = nil
            self.listenToBattle(battleId: battleId)
            return true
        } catch {
            #if DEBUG
            print("Failed to verify server-stamped battle document: \(error)")
            #endif
            let message = AppLanguageManager.shared.localized("Could not start battle. Check your connection and try again.")
            self.leaveMatch()
            self.matchmakingError = message
            FirebaseService.shared.lastActionError = message
            return false
        }
    }
    
    private func listenToBattle(battleId: String) {
        pendingMatchEnergyCharge = 0 // Match found — keep energy cost
        self.teammateFallbackTimer?.invalidate()
        self.teammateFallbackTimer = nil
        self.opponentFallbackTimer?.invalidate()
        self.opponentFallbackTimer = nil
        
        // Safety timeout to prevent infinite UI hangs if network drops, ONLY if we haven't already loaded the battle locally
        self.clanWarSettlementFailed = false
        self.transitionTimer?.invalidate()
        if self.activeBattle == nil {
            self.transitionTimer = Timer.scheduledTimer(withTimeInterval: 12.0, repeats: false) { [weak self] _ in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    #if DEBUG
                    print("Battle transition timed out due to network issues.")
                    #endif
                    self.isBattleStarting = false
                    self.isSearching = false
                    self.currentTicketId = nil
                    self.battleListener?.remove()
                    self.battleListener = nil
                    self.matchmakingError = AppLanguageManager.shared.localized("Connection timed out while joining battle. Check your connection.")
                }
            }
        }
        
        self.battleListener?.remove()
        self.battleListener = db.collection("battles").document(battleId).addSnapshotListener { [weak self] snapshot, error in
            Task { @MainActor in
                guard let self = self else { return }
                // If battleListener was removed by leaveMatch/endMatch, stop processing
                guard self.battleListener != nil else { return }
                
                if let error = error {
                    #if DEBUG
                    print("Error listening to battle: \(error)")
                    #endif
                    self.transitionTimer?.invalidate()
                    self.isBattleStarting = false
                    self.isSearching = false
                    self.currentTicketId = nil
                    return
                }
                
                guard let snapshot = snapshot, snapshot.exists else { return }
                guard var updatedBattle = try? snapshot.data(as: Battle.self) else { return }
                updatedBattle.normalizeParticipantAvatars()
                
                // Snapshot successfully received, invalidate transition guard
                self.transitionTimer?.invalidate()
                self.transitionTimer = nil
                
                let myUid = Auth.auth().currentUser?.uid
                    ?? FirebaseService.shared.currentCharacter?.id
                    ?? ""
                var clientBattle = updatedBattle
                let isHost = updatedBattle.localTeam.contains { $0.id == myUid }
                self.isBattleHost = isHost
                
                if !isHost {
                    clientBattle.opponentTeam = updatedBattle.localTeam
                    clientBattle.localTeam = updatedBattle.opponentTeam
                }
                
                // Anchor match timer to local monotonic clock on first snapshot with zero offset so
                // forward device clock skew (e.g. 10-50s ahead of server) never prematurely triggers
                // timeout settlement before server's 55s PVP_MIN_SETTLE_ELAPSED_MS gate.
                let now = Date()
                if self.battleLocalStartAt[battleId] == nil {
                    self.battleLocalStartAt[battleId] = now
                    TrackingManager.shared.track(.pvpMatchStarted(mode: updatedBattle.type.rawValue))
                }
                let localStart = self.battleLocalStartAt[battleId] ?? now
                let elapsed = max(0, Int(now.timeIntervalSince(localStart)))
                let remaining = max(0, 60 - elapsed)
                clientBattle.secondsRemaining = remaining
                
                let myTeamAlive = clientBattle.localTeam.contains { $0.health > 0 }
                let oppTeamAlive = clientBattle.opponentTeam.contains { $0.health > 0 }
                
                // Grace period: don't evaluate the end condition in the first 3 seconds after
                // battle creation. This prevents instant-win when the very first Firestore
                // snapshot arrives before all clients have synced (clock skew or delayed doc creation).
                let gracePeriodElapsed = elapsed >= 3
                
                var shouldSettleRewards = false
                
                if let surrenderedBy = clientBattle.surrenderedBy, !surrenderedBy.isEmpty,
                   clientBattle.status == .active {
                    // Peer/self surrendered before status flip landed — end locally.
                    clientBattle.applyLocalSurrender(by: surrenderedBy)
                    if isHost && clientBattle.createdByServer != true {
                        Task { try? await self.db.collection("battles").document(battleId).updateData([
                            "status": BattleStatus.completed.rawValue
                        ])}
                    }
                    shouldSettleRewards = true
                } else if clientBattle.status == .active && gracePeriodElapsed && (remaining <= 0 || !myTeamAlive || !oppTeamAlive) {
                    clientBattle.deriveClientWinnerId(preferringMyUid: myUid)
                    clientBattle.status = .completed
                    
                    if isHost && clientBattle.createdByServer != true {
                        // Legacy unstamped battle only — server-stamped battles settle via CF without client status write.
                        Task { try? await self.db.collection("battles").document(battleId).updateData([
                            "status": BattleStatus.completed.rawValue
                        ])}
                    }
                    
                    shouldSettleRewards = true
                } else if clientBattle.status == .completed {
                    // Peer/CF already finished the match — guests & surrender opponents must still settle.
                    if clientBattle.winnerId == nil || clientBattle.winnerId?.isEmpty == true {
                        clientBattle.deriveClientWinnerId(preferringMyUid: myUid)
                    }
                    shouldSettleRewards = true
                }
                
                if shouldSettleRewards {
                    self.stopBotCombat()
                    // Clan War battles settle exclusively via BattleVM -> recordClanWarAttack (prevents double rewards).
                    if clientBattle.type != .clanWar && !self.rewardsAwardedBattleIds.contains(battleId) {
                        self.rewardsAwardedBattleIds.insert(battleId)
                        FirebaseService.shared.resolvePvPBattle(battleId: battleId)
                    }
                } else if clientBattle.status == .active {
                    self.startBotCombatIfNeeded(for: clientBattle)
                }
                
                self.isBattleStarting = false
                self.activeBattle = clientBattle
                
                // Always clear searching state once we have a live battle object —
                // previously this was gated on currentTicketId != nil, but listenToTicketAsHost
                // already nil-ed it before calling listenToBattle, causing the simulator to
                // stay stuck on the "Searching" screen forever until cancel was tapped.
                self.isSearching = false
                if self.currentTicketId != nil {
                    self.currentTicketId = nil
                }
            }
        }
    }
    
    func remainingSeconds(for battleId: String, now: Date = Date()) -> Int? {
        guard let start = battleLocalStartAt[battleId] else { return nil }
        let elapsed = max(0, Int(now.timeIntervalSince(start)))
        return max(0, 60 - elapsed)
    }

    @discardableResult
    func forceEndBattleTimeout() -> Bool {
        guard var clientBattle = activeBattle else { return true }
        if clientBattle.status == .completed { return true }
        guard clientBattle.status == .active else { return false }

        let localStart = battleLocalStartAt[clientBattle.id] ?? clientBattle.createdAt
        let elapsed = Int(Date().timeIntervalSince(localStart))
        if elapsed < 59 { return false } // Ensure server's 55s PVP_MIN_SETTLE_ELAPSED_MS gate has passed despite create latency
        
        stopBotCombat()
        
        let myUid = Auth.auth().currentUser?.uid
            ?? FirebaseService.shared.currentCharacter?.id
            ?? ""
        let isHost = isBattleHost || clientBattle.localTeam.contains { $0.id == myUid }
        
        clientBattle.deriveClientWinnerId(preferringMyUid: myUid)
        clientBattle.status = .completed
        
        if isHost && clientBattle.createdByServer != true {
            Task { try? await self.db.collection("battles").document(clientBattle.id).updateData([
                "status": BattleStatus.completed.rawValue
            ])}
        }
        
        if clientBattle.type != .clanWar && !rewardsAwardedBattleIds.contains(clientBattle.id) {
            rewardsAwardedBattleIds.insert(clientBattle.id)
            FirebaseService.shared.resolvePvPBattle(battleId: clientBattle.id)
        }
        
        self.isBattleStarting = false
        self.activeBattle = clientBattle
        return true
    }

    func registerRepetition(isCorrectForm: Bool = true, isCritical: Bool = false) {
        guard let battle = activeBattle, battle.status == .active else { return }
        let battleId = battle.id
        let correctForm = isCorrectForm
        let critical = isCritical
        Task {
            do {
                let result = try await Functions.functions().httpsCallable("recordBattleRep").call([
                    "battleId": battleId,
                    "correctForm": correctForm
                ])
                let reason = (result.data as? [String: Any])?["reason"] as? String
                if reason == "unstamped" {
                    await MainActor.run { self.applyUnstampedRep(battleId: battleId, isCorrectForm: correctForm, isCritical: critical) }
                }
            } catch {
                if FirebaseService.isMissingCallable(error) {
                    await MainActor.run { self.applyUnstampedRep(battleId: battleId, isCorrectForm: correctForm, isCritical: critical) }
                } else {
                    #if DEBUG
                    print("recordBattleRep failed: \(error)")
                    #endif
                }
            }
        }
    }

    private func applyUnstampedRep(battleId: String, isCorrectForm: Bool, isCritical: Bool) {
        guard let char = FirebaseService.shared.currentCharacter else { return }
        let myUid = Auth.auth().currentUser?.uid ?? char.id
        let serverBattleRef = db.collection("battles").document(battleId)
        
        db.runTransaction({ (transaction, errorPointer) -> Any? in
            let doc: DocumentSnapshot
            do {
                doc = try transaction.getDocument(serverBattleRef)
            } catch let fetchError as NSError {
                errorPointer?.pointee = fetchError
                return nil
            }
            
            guard var serverBattle = try? doc.data(as: Battle.self) else { return nil }
            // Do not clobber surrender / completed state with a stale rep write.
            guard serverBattle.status == .active else { return nil }
            if let surrenderedBy = serverBattle.surrenderedBy, !surrenderedBy.isEmpty { return nil }
            
            let isHost = serverBattle.localTeam.contains { $0.id == myUid }
            var myTeamRef = isHost ? serverBattle.localTeam : serverBattle.opponentTeam
            var oppTeamRef = isHost ? serverBattle.opponentTeam : serverBattle.localTeam
            
            if let myIdx = myTeamRef.firstIndex(where: { $0.id == myUid }) {
                myTeamRef[myIdx].reps += 1
            }
            
            var damage = Int(Double(char.combatPower) * 0.15)
            if !isCorrectForm { damage = max(1, damage / 2) }
            
            let aliveOpponents = oppTeamRef.enumerated().filter { $0.element.health > 0 }
            let selectedTarget = aliveOpponents.randomElement()
            if let target = selectedTarget {
                oppTeamRef[target.offset].health = max(0, target.element.health - damage)
            }
            
            let formText = isCorrectForm ? "" : "[BAD FORM] "
            let critText = isCritical ? "[CRIT] " : ""
            let targetName = selectedTarget?.element.name ?? "Enemy"
            let event = CombatEvent(
                actorName: char.username,
                targetName: targetName,
                actionType: .attack,
                value: damage,
                detailText: "\(formText)\(critText)\(char.username) scores a hit! (\(damage) DMG)",
                isCritical: isCritical
            )
            serverBattle.combatLog.append(event)
            
            if isHost {
                serverBattle.localTeam = myTeamRef
                serverBattle.opponentTeam = oppTeamRef
            } else {
                serverBattle.opponentTeam = myTeamRef
                serverBattle.localTeam = oppTeamRef
            }
            
            do {
                try transaction.setData(from: serverBattle, forDocument: serverBattleRef, merge: true)
            } catch let error as NSError {
                errorPointer?.pointee = error
            }
            return nil
        }) { (object, error) in
            if let error = error {
                #if DEBUG
                print("Transaction failed: \(error)")
                #endif
            }
        }
    }
    
    // MARK: - Bot combat AI (1v1 / 3v3 NPC damage)
    
    private func startBotCombatIfNeeded(for battle: Battle) {
        guard isBattleHost, battle.status == .active, battle.hasBotCombatants else {
            if !battle.hasBotCombatants { stopBotCombat() }
            return
        }
        guard botCombatTimer == nil else { return }
        // Start bot attacks ONLY after the 3.6s "3-2-1-FIGHT!" pre-fight countdown finishes
        // so players never lose HP while input is paused.
        let scheduledBattleId = battle.id
        botCombatTimer = Timer.scheduledTimer(withTimeInterval: 2.8, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, let start = self.battleLocalStartAt[scheduledBattleId],
                      Date().timeIntervalSince(start) >= 4.0 else { return }
                self.tickBotCombat()
            }
        }
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 4_200_000_000)
            guard let self, self.activeBattle?.id == scheduledBattleId else { return }
            self.tickBotCombat()
        }
    }
    
    private func stopBotCombat() {
        botCombatTimer?.invalidate()
        botCombatTimer = nil
    }
    
    private func tickBotCombat() {
        guard isBattleHost,
              let battle = activeBattle,
              battle.status == .active,
              battle.hasBotCombatants else {
            stopBotCombat()
            return
        }
        
        let battleId = battle.id
        Task {
            do {
                let result = try await Functions.functions().httpsCallable("tickBotCombat").call([
                    "battleId": battleId
                ])
                let reason = (result.data as? [String: Any])?["reason"] as? String
                if reason == "unstamped" {
                    await MainActor.run { self.applyUnstampedBotTick(battleId: battleId) }
                }
            } catch {
                if FirebaseService.isMissingCallable(error) {
                    await MainActor.run { self.applyUnstampedBotTick(battleId: battleId) }
                } else {
                    #if DEBUG
                    print("tickBotCombat failed: \(error)")
                    #endif
                }
            }
        }
    }

    private func applyUnstampedBotTick(battleId: String) {
        guard let battle = activeBattle, battle.id == battleId, battle.status == .active else { return }
        let level = FirebaseService.shared.currentCharacter?.level ?? 1
        // Scale near player hit power so bots feel like a real opponent.
        let damagePerHit = max(6, Int(Double(100 + level * 10) * 0.12))
        let serverBattleRef = db.collection("battles").document(battleId)
        
        db.runTransaction({ (transaction, errorPointer) -> Any? in
            let doc: DocumentSnapshot
            do {
                doc = try transaction.getDocument(serverBattleRef)
            } catch let fetchError as NSError {
                errorPointer?.pointee = fetchError
                return nil
            }
            
            guard var serverBattle = try? doc.data(as: Battle.self) else { return nil }
            guard serverBattle.status == .active else { return nil }
            if let surrenderedBy = serverBattle.surrenderedBy, !surrenderedBy.isEmpty { return nil }
            
            // Apply on server orientation (host localTeam).
            guard serverBattle.applyBotCombatTick(damagePerHit: damagePerHit) else { return nil }
            
            do {
                try transaction.setData(from: serverBattle, forDocument: serverBattleRef, merge: true)
            } catch let error as NSError {
                errorPointer?.pointee = error
            }
            return nil
        }) { _, error in
            if let error = error {
                #if DEBUG
                print("Bot combat tick failed: \(error)")
                #endif
            }
        }
    }
    
    func leaveMatch() {
        // Don't cancel while transitioning into a match that hasn't attached `activeBattle` yet.
        guard !(isBattleStarting && activeBattle == nil) else {
            isSearching = false
            return
        }

        // Refund energy if we never entered an active battle
        if activeBattle == nil {
            refundPendingMatchEnergy()
        } else {
            pendingMatchEnergyCharge = 0
        }

        self.isSearching = false
        self.isBattleStarting = false
        self.isInTeamLobby = false
        self.isWaitingForTeamHost = false
        self.matchmakingError = nil
        self.battleLocalStartAt.removeAll()
        self.teamLobbyReadyTask?.cancel()
        self.teamLobbyReadyTask = nil
        self.guestWaitTimeoutTask?.cancel()
        self.guestWaitTimeoutTask = nil
        self.friendDuelTimeoutTask?.cancel()
        self.friendDuelTimeoutTask = nil
        self.friendDuelWaitSecondsRemaining = nil
        self.pendingDuelTargetName = nil
        self.transitionTimer?.invalidate()
        self.transitionTimer = nil
        self.teammateFallbackTimer?.invalidate()
        self.teammateFallbackTimer = nil
        self.opponentFallbackTimer?.invalidate()
        self.opponentFallbackTimer = nil
        self.stopBotCombat()
        self.matchmakingListener?.remove()
        self.matchmakingListener = nil
        self.battleListener?.remove()
        self.battleListener = nil
        self.teamLobbyListener?.remove()
        self.teamLobbyListener = nil
        
        // Cancel any pending friend-duel countdown
        self.countdownTimer?.invalidate()
        self.countdownTimer = nil
        self.friendDuelCountdown = nil
        self.pendingFriendBattle = nil
        
        if let ticketId = currentTicketId {
            self.currentTicketId = nil
            Task { try? await self.db.collection("matchmaking").document(ticketId).delete() }
        }
        if let joinedTicketId = joinedTeamTicketId {
            self.joinedTeamTicketId = nil
            Task {
                _ = try? await Functions.functions().httpsCallable("leaveTeamMatchmaking").call([
                    "ticketId": joinedTicketId
                ])
            }
        }
        
        self.activeBattle = nil
    }

    /// Tears down every Firestore listener and timer on sign-out / account switch.
    func stopAllListenersForSignOut() {
        incomingDuelListener?.remove()
        incomingDuelListener = nil
        teamInviteListener?.remove()
        teamInviteListener = nil
        incomingDuel = nil
        incomingTeamInvite = nil
        transitionTimer?.invalidate()
        transitionTimer = nil
        rewardsAwardedBattleIds.removeAll()
        pendingOfflineSettlement = nil
        clanWarSettlementFailed = false
        isBattleStarting = false
        isBotFallbackInFlight = false
        leaveMatch()
    }

    /// Builds the Firestore surrender update compliant with `firestore.rules`:
    /// server-stamped battles allow ONLY `surrenderedBy` (Cloud Functions finalize `status: "Finished"`).
    static func surrenderUpdatePayload(for battle: Battle, uid: String) -> [String: Any] {
        if battle.createdByServer == true {
            return ["surrenderedBy": uid]
        }
        return [
            "status": BattleStatus.completed.rawValue,
            "surrenderedBy": uid
        ]
    }

    /// Clan War skirmishes settle exclusively via `recordClanWarAttack`, never `resolvePvPBattle`.
    static func shouldSettlePvPOnSurrender(for battle: Battle) -> Bool {
        battle.type != .clanWar
    }
    
    func surrenderMatch() {
        guard var battle = activeBattle, battle.status == .active else { return }
        let myUid = Auth.auth().currentUser?.uid
            ?? FirebaseService.shared.currentCharacter?.id
            ?? ""
        guard !myUid.isEmpty else {
            #if DEBUG
            print("surrenderMatch: missing auth uid")
            #endif
            return
        }
        
        let battleId = battle.id
        let isClanWar = battle.type == .clanWar
        let payload = Self.surrenderUpdatePayload(for: battle, uid: myUid)
        let shouldSettlePvP = Self.shouldSettlePvPOnSurrender(for: battle)
        stopBotCombat()
        // Mark battleId BEFORE setting `activeBattle` so BattleVM's Combine sink never fires a duplicate
        // `recordClanWarAttack` while the Firestore surrender write is still in flight.
        let claimedHere = rewardsAwardedBattleIds.insert(battleId).inserted
        battle.applyLocalSurrender(by: myUid)
        activeBattle = battle
        TrackingManager.shared.track(.pvpMatchCompleted(mode: battle.type.rawValue, outcome: "loss", surrendered: true))

        var bgTaskId: UIBackgroundTaskIdentifier = .invalid
        bgTaskId = UIApplication.shared.beginBackgroundTask(withName: "FitRPGSurrenderMatch") {
            if bgTaskId != .invalid {
                UIApplication.shared.endBackgroundTask(bgTaskId)
                bgTaskId = .invalid
            }
        }

        Task {
            defer {
                if bgTaskId != .invalid {
                    UIApplication.shared.endBackgroundTask(bgTaskId)
                    bgTaskId = .invalid
                }
            }
            var persistedSurrender = false
            do {
                try await db.collection("battles").document(battleId).updateData(payload)
                persistedSurrender = true
            } catch {
                #if DEBUG
                print("surrenderMatch Firestore update failed: \(error)")
                #endif
                TrackingManager.shared.recordError(error, context: "surrenderMatch:\(battleId)")
            }
            guard claimedHere else { return }
            if shouldSettlePvP {
                if !persistedSurrender || !NetworkMonitor.shared.isConnected {
                    self.pendingOfflineSettlement = PendingOfflineSettlement(
                        battleId: battleId,
                        surrenderPayload: persistedSurrender ? nil : payload,
                        isClanWar: false
                    )
                } else {
                    FirebaseService.shared.resolvePvPBattle(battleId: battleId)
                }
            } else if isClanWar {
                if persistedSurrender {
                    if !NetworkMonitor.shared.isConnected {
                        self.pendingOfflineSettlement = PendingOfflineSettlement(
                            battleId: battleId,
                            surrenderPayload: nil,
                            isClanWar: true
                        )
                        self.clanWarSettlementFailed = true
                    } else {
                        // Close Clan War forfeit free-retry exploit: record the surrendered war attack immediately
                        // after `surrenderedBy` has been persisted to Firestore.
                        FirebaseService.shared.recordClanWarAttack(won: false, battleId: battleId)
                    }
                } else {
                    self.pendingOfflineSettlement = PendingOfflineSettlement(
                        battleId: battleId,
                        surrenderPayload: payload,
                        isClanWar: true
                    )
                    self.clanWarSettlementFailed = true
                }
            }
        }
    }
}
