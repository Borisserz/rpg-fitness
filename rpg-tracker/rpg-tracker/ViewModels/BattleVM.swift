import Foundation
import Combine

@MainActor
class BattleVM: ObservableObject {
    @Published var isSearching: Bool = false
    @Published var isInTeamLobby: Bool = false
    @Published var activeBattle: Battle?
    @Published var duelFinished: Bool = false
    @Published var winnerName: String = ""
    @Published var showCameraTracker: Bool = false
    // PvP selector additions
    @Published var selectedPvPType: BattleType = .duel1v1
    @Published var invitedFriends: [String] = []
    
    private let firebaseService = FirebaseService.shared
    private var cancellables = Set<AnyCancellable>()
    private var recordedClanWarBattleIds = Set<String>()

    nonisolated deinit {}
    
    init() {
        // Bind to BattleEngine activeBattle state for Boss Raids
        BattleEngine.shared.$activeBattle
            .receive(on: DispatchQueue.main)
            .sink { [weak self] battle in
                guard let self = self else { return }
                if battle == nil {
                    if self.activeBattle?.type == .bossRaid {
                        self.activeBattle = nil
                        self.duelFinished = false
                        self.showCameraTracker = false
                    }
                    return
                }
                // Only process if it's a bossRaid
                if battle?.type == .bossRaid {
                    let oldBattle = self.activeBattle
                    self.activeBattle = battle
                    
                    if oldBattle == nil && battle != nil && battle?.status == .active {
                        self.showCameraTracker = true
                    }
                    
                    if let battle = battle, battle.status == .completed {
                        self.duelFinished = true
                        if let winnerId = battle.winnerId {
                            if winnerId == self.firebaseService.currentCharacter?.id {
                                self.winnerName = "VICTORY!"
                            } else {
                                self.winnerName = "DEFEAT!"
                            }
                        } else {
                            self.winnerName = "DRAW!"
                        }
                    }
                }
            }
            .store(in: &cancellables)
            
        // Bind to MultiplayerService activeBattle state for real 1v1, team3v3, clanWar PvP
        MultiplayerService.shared.$activeBattle
            .receive(on: DispatchQueue.main)
            .sink { [weak self] battle in
                guard let self = self else { return }
                
                // CRITICAL: when leaveMatch()/endMatch() clears the battle, battle == nil.
                // nil?.type matches nothing in the type-check below, so BattleVM.activeBattle
                // would never be cleared → battle screen would stay visible forever.
                // Handle nil explicitly first.
                if battle == nil {
                    // Never clobber a solo Boss Raid driven by BattleEngine.shared.
                    if self.activeBattle?.type != .bossRaid {
                        self.activeBattle = nil
                        self.duelFinished = false
                        self.showCameraTracker = false
                    }
                    return
                }
                
                // Only process if it's a known battle type
                if battle?.type == .bossRaid || battle?.type == .worldBoss || battle?.type == .duel1v1 || battle?.type == .clanWar || battle?.type == .team3v3 {
                    let oldBattle = self.activeBattle
                    self.activeBattle = battle
                    
                    // showCameraTracker opens CameraTrackingView as a fullScreenCover.
                    // For PvP (duel1v1, team3v3, clanWar) the camera is embedded inside
                    // CombatArenaView — do NOT set this flag or a duplicate "ARCHER CAMP"
                    // screen opens on top of the arena UI.
                    let isPvP = battle?.type == .duel1v1 || battle?.type == .team3v3 || battle?.type == .clanWar
                    if oldBattle == nil && battle != nil && battle?.status == .active && !isPvP {
                        self.showCameraTracker = true
                    }

                    
                    if let battle = battle, battle.status == .completed {
                        self.duelFinished = true
                        
                        if battle.type == .bossRaid || battle.type == .worldBoss {
                            // Calculate total damage dealt to the boss
                            if let bossPlayer = battle.opponentTeam.first {
                                let damageDealt = bossPlayer.maxHealth - bossPlayer.health
                                self.winnerName = "\(damageDealt) DMG!"
                            }
                        } else {
                            if let winnerId = battle.winnerId {
                                let myId = self.firebaseService.currentCharacter?.id
                                let won: Bool = {
                                    guard let myId else { return false }
                                    if winnerId == myId { return true }
                                    if winnerId == "draw" { return false }
                                    // 3v3: winnerId is a team representative — share outcome with teammates
                                    let onLocal = battle.localTeam.contains { $0.id == myId }
                                    let winOnLocal = battle.localTeam.contains { $0.id == winnerId }
                                    let onOpp = battle.opponentTeam.contains { $0.id == myId }
                                    let winOnOpp = battle.opponentTeam.contains { $0.id == winnerId }
                                    if onLocal && winOnLocal { return true }
                                    if onOpp && winOnOpp { return true }
                                    return false
                                }()
                                if winnerId == "draw" {
                                    self.winnerName = "DRAW!"
                                    if battle.type == .clanWar
                                        && !MultiplayerService.shared.hasSettledBattle(battle.id)
                                        && self.recordedClanWarBattleIds.insert(battle.id).inserted {
                                        self.firebaseService.recordClanWarBattle(won: false, battleId: battle.id)
                                    }
                                } else if won {
                                    self.winnerName = "VICTORY!"
                                    if battle.type == .clanWar
                                        && !MultiplayerService.shared.hasSettledBattle(battle.id)
                                        && self.recordedClanWarBattleIds.insert(battle.id).inserted {
                                        self.firebaseService.recordClanWarBattle(won: true, battleId: battle.id)
                                    }
                                } else {
                                    self.winnerName = "DEFEAT!"
                                    if battle.type == .clanWar
                                        && !MultiplayerService.shared.hasSettledBattle(battle.id)
                                        && self.recordedClanWarBattleIds.insert(battle.id).inserted {
                                        self.firebaseService.recordClanWarBattle(won: false, battleId: battle.id)
                                    }
                                }
                            } else {
                                self.winnerName = "DRAW!"
                                if battle.type == .clanWar
                                    && !MultiplayerService.shared.hasSettledBattle(battle.id)
                                    && self.recordedClanWarBattleIds.insert(battle.id).inserted {
                                    self.firebaseService.recordClanWarBattle(won: false, battleId: battle.id)
                                }
                            }
                        }
                    }
                }
            }
            .store(in: &cancellables)
            
        MultiplayerService.shared.$isSearching
            .receive(on: DispatchQueue.main)
            .sink { [weak self] searching in
                // Always forward isSearching state — the old guard on selectedPvPType
                // caused the matchmaking queue view to never appear if the type
                // hadn't been set yet when the update arrived.
                self?.isSearching = searching
            }
            .store(in: &cancellables)

        MultiplayerService.shared.$isInTeamLobby
            .receive(on: DispatchQueue.main)
            .sink { [weak self] inLobby in
                self?.isInTeamLobby = inLobby
            }
            .store(in: &cancellables)
    }
    
    var currentClass: CharacterClass {
        firebaseService.currentCharacter?.selectedClass ?? .swordsman
    }
    
    func startQueue(type: BattleType? = nil) {
        let queueType = type ?? selectedPvPType
        if queueType == .bossRaid {
            // Boss raids usually start their own queue through BossRaidView
            MultiplayerService.shared.startMatchmaking(for: currentClass, type: queueType, invitedFriends: invitedFriends)
        } else {
            MultiplayerService.shared.startMatchmaking(for: currentClass, type: queueType, invitedFriends: invitedFriends)
        }
    }
    
    func cancelQueue() {
        isSearching = false
        MultiplayerService.shared.leaveMatch()
    }
    
    func endMatch() {
        BattleEngine.shared.endBattle()
        MultiplayerService.shared.leaveMatch()
        duelFinished = false
        showCameraTracker = false
        invitedFriends.removeAll() // Clear invited friends after match
    }
    
    // Friend slot manager
    func inviteFriend(_ name: String) {
        guard invitedFriends.count < 2 else { return }
        if !invitedFriends.contains(name) {
            invitedFriends.append(name)
        }
    }
    
    func removeFriend(_ name: String) {
        if let idx = invitedFriends.firstIndex(of: name) {
            invitedFriends.remove(at: idx)
        }
    }
}
