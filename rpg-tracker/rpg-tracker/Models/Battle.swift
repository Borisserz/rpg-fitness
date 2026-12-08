import Foundation

enum BattleType: String, Codable, Equatable {
    case duel1v1 = "1v1 Duel"
    case team3v3 = "3v3 Team Battle"
    case bossRaid = "Boss Raid"
    case clanWar = "Clan War Battle"
    case worldBoss = "World Boss"
}

enum BattleStatus: String, Codable, Equatable {
    case searching = "Searching..."
    case active = "Active Combat"
    case completed = "Finished"
}

struct BattlePlayer: Codable, Identifiable, Equatable {
    var id: String
    var name: String
    var characterClass: CharacterClass
    var health: Int
    var maxHealth: Int
    var reps: Int = 0
    var shield: Int = 0
    var avatarName: String? = "avatar_knight"
    
    var isDead: Bool {
        health <= 0
    }
}

enum CombatActionType: String, Codable {
    case attack = "Attack"
    case heal = "Heal"
    case shield = "Shield"
    case debuff = "Debuff"
    case skill = "Skill"
}

struct CombatEvent: Codable, Identifiable {
    var id: String = UUID().uuidString
    var timestamp: Date = Date()
    var actorName: String
    var targetName: String
    var actionType: CombatActionType
    var value: Int
    var detailText: String
    var isCritical: Bool?
}

struct Battle: Codable, Identifiable, Equatable {
    var id: String
    var type: BattleType
    var status: BattleStatus
    var localTeam: [BattlePlayer]
    var opponentTeam: [BattlePlayer]
    var winnerId: String? = nil
    var surrenderedBy: String? = nil
    /// Stamped true by Cloud Functions for authoritative matches; nil on legacy/local battles.
    var createdByServer: Bool? = nil
    /// Uids allowed to write combat state (rules). Set on create; immutable for clients.
    var participantUids: [String] = []
    var createdAt: Date = Date()
    var secondsRemaining: Int = 60
    var combatLog: [CombatEvent] = []

    enum CodingKeys: String, CodingKey {
        case id, type, status, localTeam, opponentTeam, winnerId, surrenderedBy
        case createdByServer, participantUids, createdAt, secondsRemaining, combatLog
    }

    init(
        id: String,
        type: BattleType,
        status: BattleStatus,
        localTeam: [BattlePlayer],
        opponentTeam: [BattlePlayer],
        winnerId: String? = nil,
        surrenderedBy: String? = nil,
        createdByServer: Bool? = nil,
        participantUids: [String] = [],
        createdAt: Date = Date(),
        secondsRemaining: Int = 60,
        combatLog: [CombatEvent] = []
    ) {
        self.id = id
        self.type = type
        self.status = status
        self.localTeam = localTeam
        self.opponentTeam = opponentTeam
        self.winnerId = winnerId
        self.surrenderedBy = surrenderedBy
        self.createdByServer = createdByServer
        self.participantUids = participantUids
        self.createdAt = createdAt
        self.secondsRemaining = secondsRemaining
        self.combatLog = combatLog
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        type = try c.decode(BattleType.self, forKey: .type)
        status = try c.decode(BattleStatus.self, forKey: .status)
        localTeam = try c.decode([BattlePlayer].self, forKey: .localTeam)
        opponentTeam = try c.decode([BattlePlayer].self, forKey: .opponentTeam)
        winnerId = try c.decodeIfPresent(String.self, forKey: .winnerId)
        surrenderedBy = try c.decodeIfPresent(String.self, forKey: .surrenderedBy)
        createdByServer = try c.decodeIfPresent(Bool.self, forKey: .createdByServer)
        participantUids = (try? c.decodeIfPresent([String].self, forKey: .participantUids)) ?? []
        // Pending Firestore serverTimestamp snapshots may carry null/missing `createdAt` before server commit.
        createdAt = (try? c.decodeIfPresent(Date.self, forKey: .createdAt)) ?? Date()
        secondsRemaining = (try? c.decodeIfPresent(Int.self, forKey: .secondsRemaining)) ?? 60
        combatLog = (try? c.decodeIfPresent([CombatEvent].self, forKey: .combatLog)) ?? []
    }
    
    static func == (lhs: Battle, rhs: Battle) -> Bool {
        lhs.id == rhs.id
            && lhs.status == rhs.status
            && lhs.winnerId == rhs.winnerId
            && lhs.surrenderedBy == rhs.surrenderedBy
            && lhs.localTeam == rhs.localTeam
            && lhs.opponentTeam == rhs.opponentTeam
            && lhs.combatLog.count == rhs.combatLog.count
            && lhs.secondsRemaining == rhs.secondsRemaining
    }

    mutating func ensureParticipantUids() {
        if participantUids.isEmpty {
            participantUids = Array(Set(localTeam.map(\.id) + opponentTeam.map(\.id)))
                .filter { !Self.isBotPlayerId($0) }
        }
    }

    /// Bot / NPC combatants created by CF or client fallback (`bot_…`, `bot_fallback_…`, `bot_cwar_…`).
    static func isBotPlayerId(_ id: String) -> Bool {
        let lower = id.lowercased()
        return lower.hasPrefix("bot") || lower.contains("_bot_")
    }

    var hasBotCombatants: Bool {
        localTeam.contains { Self.isBotPlayerId($0.id) }
            || opponentTeam.contains { Self.isBotPlayerId($0.id) }
    }

    /// One AI pulse: one random alive opponent bot hits a local, one ally bot hits an opponent.
    /// Returns whether any damage was applied (server-orientation teams: host localTeam).
    @discardableResult
    mutating func applyBotCombatTick(damagePerHit: Int) -> Bool {
        let dmg = max(1, damagePerHit)
        var didHit = false

        let oppBotIndices = opponentTeam.indices.filter {
            !opponentTeam[$0].isDead && Self.isBotPlayerId(opponentTeam[$0].id)
        }
        if let oi = oppBotIndices.randomElement() {
            let aliveLocals = localTeam.enumerated().filter { !$0.element.isDead }
            if let target = aliveLocals.randomElement() {
                let before = localTeam[target.offset].health
                localTeam[target.offset].health = max(0, before - dmg)
                opponentTeam[oi].reps += 1
                combatLog.append(CombatEvent(
                    actorName: opponentTeam[oi].name,
                    targetName: localTeam[target.offset].name,
                    actionType: .attack,
                    value: dmg,
                    detailText: "\(opponentTeam[oi].name) strikes for \(dmg) DMG!"
                ))
                didHit = true
            }
        }

        let allyBotIndices = localTeam.indices.filter {
            !localTeam[$0].isDead && Self.isBotPlayerId(localTeam[$0].id)
        }
        if let li = allyBotIndices.randomElement() {
            let aliveOpps = opponentTeam.enumerated().filter { !$0.element.isDead }
            if let target = aliveOpps.randomElement() {
                let before = opponentTeam[target.offset].health
                opponentTeam[target.offset].health = max(0, before - dmg)
                localTeam[li].reps += 1
                combatLog.append(CombatEvent(
                    actorName: localTeam[li].name,
                    targetName: opponentTeam[target.offset].name,
                    actionType: .attack,
                    value: dmg,
                    detailText: "\(localTeam[li].name) strikes for \(dmg) DMG!"
                ))
                didHit = true
            }
        }

        return didHit
    }

    /// Local forfeit: mark completed and set winner to the opposing side.
    mutating func applyLocalSurrender(by uid: String) {
        status = .completed
        surrenderedBy = uid
        let onLocal = localTeam.contains { $0.id == uid }
        if onLocal {
            winnerId = opponentTeam.first?.id ?? "opp"
        } else if opponentTeam.contains(where: { $0.id == uid }) {
            winnerId = localTeam.first?.id ?? "opp"
        } else {
            winnerId = opponentTeam.first?.id ?? "opp"
        }
    }

    /// Client-side winner when CF has not stamped winnerId yet (honors surrenderedBy).
    mutating func deriveClientWinnerId(preferringMyUid myUid: String) {
        if let surrenderedBy, !surrenderedBy.isEmpty {
            applyLocalSurrender(by: surrenderedBy)
            return
        }
        let myTeamOnOpponentSide = !myUid.isEmpty
            && opponentTeam.contains { $0.id == myUid }
            && !localTeam.contains { $0.id == myUid }
        let myTeam = myTeamOnOpponentSide ? opponentTeam : localTeam
        let otherTeam = myTeamOnOpponentSide ? localTeam : opponentTeam

        let myAlive = myTeam.contains { $0.health > 0 }
        let oppAlive = otherTeam.contains { $0.health > 0 }
        let myReps = myTeam.map(\.reps).reduce(0, +)
        let oppReps = otherTeam.map(\.reps).reduce(0, +)
        let myHP = myTeam.map(\.health).reduce(0, +)
        let oppHP = otherTeam.map(\.health).reduce(0, +)
        let myWinnerId = myUid.isEmpty ? (myTeam.first?.id ?? "local") : myUid
        let otherWinnerId = otherTeam.first?.id ?? "opp"

        if !oppAlive && myAlive { winnerId = myWinnerId }
        else if !myAlive && oppAlive { winnerId = otherWinnerId }
        else if myReps > oppReps { winnerId = myWinnerId }
        else if oppReps > myReps { winnerId = otherWinnerId }
        else if myHP > oppHP { winnerId = myWinnerId }
        else if oppHP > myHP { winnerId = otherWinnerId }
        else { winnerId = "draw" }
    }
}
