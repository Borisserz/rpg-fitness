import Foundation
import Combine
import SwiftUI

// MARK: – Dungeon state

enum DungeonPhase: Equatable {
    case intro
    case combat(wave: Int)
    case waveClear(wave: Int)
    case settlingVictory
    case settlementFailed(message: String)
    case victory
    case defeat
}

// MARK: – Boss definition

struct DungeonBoss {
    let id: String
    let name: String
    let subtitle: String
    let imageName: String          // Asset catalog name
    let color: Color               // Accent color
    let attackInterval: TimeInterval  // How often boss attacks (seconds)
    let attackDamage: Int          // Damage per attack when player is idle
    let repDamage: Int             // Damage player deals per rep
    var maxHP: Int
    var currentHP: Int

    static func wave(_ wave: Int, charLevel: Int, combatPower: Int = 100) -> DungeonBoss {
        let powerMult = max(1.0, Double(max(100, combatPower)) / 100.0)
        switch wave {
        case 1:
            let baseRepDmg = 15
            let expectedRepDmg = max(12.0, Double(baseRepDmg) * powerMult)
            let hp = max(180 + charLevel * 8, Int((expectedRepDmg * 10.0).rounded()))
            return DungeonBoss(
                id: "goblin_brute",
                name: "Goblin Brute",
                subtitle: "WAVE 1 · DUNGEON GUARDIAN",
                imageName: "boss_goblin_brute",
                color: Color(hex: "34D399"),
                attackInterval: 3.0,
                attackDamage: 8 + charLevel,
                repDamage: baseRepDmg,
                maxHP: hp,
                currentHP: hp
            )
        case 2:
            let baseRepDmg = 20
            let expectedRepDmg = max(18.0, Double(baseRepDmg) * powerMult)
            let hp = max(420 + charLevel * 14, Int((expectedRepDmg * 16.0).rounded()))
            return DungeonBoss(
                id: "shadow_reaper",
                name: "Shadow Reaper",
                subtitle: "WAVE 2 · UNDEAD SENTINEL",
                imageName: "boss_shadow_reaper",
                color: Color(hex: "A78BFA"),
                attackInterval: 2.5,
                attackDamage: 15 + charLevel,
                repDamage: baseRepDmg,
                maxHP: hp,
                currentHP: hp
            )
        default:
            let baseRepDmg = 25
            let expectedRepDmg = max(25.0, Double(baseRepDmg) * powerMult)
            let hp = max(900 + charLevel * 20, Int((expectedRepDmg * 24.0).rounded()))
            return DungeonBoss(
                id: "ancient_dragon",
                name: "Ancient Dragon",
                subtitle: "WAVE 3 · FINAL BOSS",
                imageName: "boss_ancient_dragon",
                color: Color(hex: "F97316"),
                attackInterval: 2.0,
                attackDamage: 25 + charLevel * 2,
                repDamage: baseRepDmg,
                maxHP: hp,
                currentHP: hp
            )
        }
    }
}

// MARK: – ViewModel

@MainActor
class DungeonVM: ObservableObject {
    // Phase
    @Published var phase: DungeonPhase = .intro

    // Combat state
    @Published var boss: DungeonBoss?
    @Published var playerHP: Int = 100
    @Published var playerMaxHP: Int = 100
    @Published var repCount: Int = 0
    @Published var totalSessionReps: Int = 0
    @Published var hasDetectedPlayerInWave: Bool = false
    @Published var isCombatPaused: Bool = false

    // Visual feedback
    @Published var bossShake: Bool = false
    @Published var playerFlash: Bool = false       // Red flash when player takes damage
    @Published var bossHPPercent: Double = 1.0
    @Published var playerHPPercent: Double = 1.0
    @Published var damageNumbers: [DamageNumber] = []
    @Published var lastCombo: Double = 1.0
    @Published var idleWarning: Bool = false        // Boss is about to attack

    // Loot
    @Published var droppedLoot: EquipmentItem?
    @Published var xpEarned: Int = 0
    @Published var goldEarned: Int = 0

    // Server-stamped PvE session & energy
    @Published var activeSessionId: String? = nil
    @Published var isStartingSession: Bool = false
    @Published var startError: String? = nil
    @Published var lastHitWasCrit: Bool = false

    nonisolated(unsafe) private var bossAttackTimer: AnyCancellable?
    nonisolated(unsafe) private var idleWarningTimer: AnyCancellable?
    private var lastRepTime: Date = .distantPast
    private var cancellables = Set<AnyCancellable>()
    private var hasRecordedSessionReps: Bool = false

    nonisolated deinit {
        bossAttackTimer?.cancel()
        idleWarningTimer?.cancel()
    }

    var currentWave: Int {
        switch phase {
        case .combat(let w): return w
        default: return 0
        }
    }

    init() {
        if let char = FirebaseService.shared.currentCharacter {
            let clanHP = FirebaseService.shared.userClan?.bonusRaidHP ?? 0
            let starHP = char.constellationBonuses.bonusMaxHP
            let hp = 100 + char.level * 15 + clanHP + starHP
            playerMaxHP = hp
            playerHP = hp
            playerHPPercent = 1.0
        }
    }

    // MARK: – Public API

    func notifyPersonDetected(_ detected: Bool) {
        if detected && !hasDetectedPlayerInWave {
            hasDetectedPlayerInWave = true
            lastRepTime = Date()
        }
    }

    func startDungeonSession(completion: ((Bool, String?) -> Void)? = nil) {
        guard !isStartingSession else { return }
        isStartingSession = true
        startError = nil
        let cls = FirebaseService.shared.currentCharacter?.selectedClass
        FirebaseService.shared.startPvEBattle(mode: "dungeon", bossId: "dungeon", exerciseClass: cls) { [weak self] result in
            guard let self else { return }
            self.isStartingSession = false
            switch result {
            case .success(let sessionId):
                self.activeSessionId = sessionId
                self.startDungeon()
                completion?(true, nil)
            case .failure(let error):
                self.startError = error.localizedDescription
                completion?(false, error.localizedDescription)
            }
        }
    }

    func startDungeon() {
        totalSessionReps = 0
        hasRecordedSessionReps = false
        if let char = FirebaseService.shared.currentCharacter {
            let clanHP = FirebaseService.shared.userClan?.bonusRaidHP ?? 0
            let starHP = char.constellationBonuses.bonusMaxHP
            playerMaxHP = 100 + char.level * 15 + clanHP + starHP
        }
        playerHP = playerMaxHP
        playerHPPercent = 1.0
        droppedLoot = nil
        xpEarned = 0
        goldEarned = 0
        phase = .combat(wave: 1)
        startWave(wave: 1)
    }

    func advanceWave() {
        guard case .waveClear(let w) = phase else { return }
        // Apply promised +25% heal between waves
        let healAmount = max(1, playerMaxHP / 4)
        playerHP = min(playerMaxHP, playerHP + healAmount)
        playerHPPercent = Double(playerHP) / Double(max(1, playerMaxHP))
        let next = w + 1
        phase = .combat(wave: next)
        startWave(wave: next)
    }

    func exitDungeon() {
        stopTimers()
        recordSessionRepsIfNeeded(syncStatsLocally: Self.shouldSyncLifetimeStatsLocally(forServerSettledVictory: false))
        BattleEngine.shared.activeBattle = nil
        BattleEngine.shared.activeBoss = nil
    }

    /// Called by CameraTrackingVM / rep detection callback
    func onRepPerformed(combo: Double = 1.0) {
        guard case .combat = phase, var b = boss else { return }
        hasDetectedPlayerInWave = true
        lastRepTime = Date()
        lastCombo = combo
        idleWarning = false

        // Player damages boss (scaled by hero combat power, clan War Cry, constellation bonuses & combo)
        let char = FirebaseService.shared.currentCharacter
        let powerMult = max(1.0, Double(char?.combatPower ?? 100) / 100.0)
        let clanDmgMult = FirebaseService.shared.userClan?.damageMultiplier ?? 1.0
        let bonuses = char?.constellationBonuses ?? .zero
        let starMult = 1.0 + bonuses.damageBonus + bonuses.bossDamageBonus
        let didCrit = bonuses.critChance > 0 && Double.random(in: 0..<1) < bonuses.critChance
        lastHitWasCrit = didCrit
        let critMult = didCrit ? 1.45 : 1.0
        let dmg = max(1, Int(Double(b.repDamage) * powerMult * clanDmgMult * starMult * critMult * max(1.0, combo)))
        b.currentHP = max(0, b.currentHP - dmg)
        repCount += 1
        totalSessionReps += 1
        boss = b
        bossHPPercent = Double(b.currentHP) / Double(b.maxHP)

        // Damage number
        spawnDamageNumber(-dmg, isBossDmg: true)

        // Boss shake
        bossShake = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
            self?.bossShake = false
        }

        // Check boss dead
        if b.currentHP <= 0 {
            handleWaveCleared()
        }
    }

    // MARK: – Private

    private func startWave(wave: Int) {
        guard let char = FirebaseService.shared.currentCharacter else { return }
        repCount = 0
        hasDetectedPlayerInWave = false
        isCombatPaused = false
        let b = DungeonBoss.wave(wave, charLevel: char.level, combatPower: char.combatPower)
        boss = b
        bossHPPercent = 1.0
        lastRepTime = .distantPast
        idleWarning = false

        // Boss attack timer
        stopTimers()
        startBossAttackTimer(boss: b)
    }

    func setCombatPaused(_ paused: Bool) {
        isCombatPaused = paused
        if paused {
            idleWarning = false
        } else {
            // Reset idle clock so boss never strikes immediately upon resuming combat or dismissing Flee dialog.
            lastRepTime = Date()
        }
    }

    func setPaused(_ paused: Bool) {
        setCombatPaused(paused)
    }

    private func startBossAttackTimer(boss: DungeonBoss) {
        let interval = boss.attackInterval
        let damage = boss.attackDamage

        // Warning fires 1 second before boss attacks
        let warningInterval = max(0.5, interval - 1.0)

        bossAttackTimer = Timer.publish(every: interval, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in
                guard let self = self, !self.isCombatPaused, case .combat = self.phase, self.hasDetectedPlayerInWave else { return }
                let timeSinceLastRep = Date().timeIntervalSince(self.lastRepTime)
                // Attack if player hasn't done a rep in the last `interval` seconds
                if timeSinceLastRep >= interval * 0.9 {
                    self.bossAttacksPlayer(damage: damage)
                }
                self.idleWarning = false
            }

        idleWarningTimer = Timer.publish(every: warningInterval, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in
                guard let self = self, !self.isCombatPaused, case .combat = self.phase, self.hasDetectedPlayerInWave else { return }
                let timeSinceLastRep = Date().timeIntervalSince(self.lastRepTime)
                if timeSinceLastRep >= warningInterval * 0.9 {
                    self.idleWarning = true
                }
            }
    }

    private func bossAttacksPlayer(damage: Int) {
        let char = FirebaseService.shared.currentCharacter
        let defenseMitigation = (char?.totalDefense ?? 0) / 10
        let starDR = char?.constellationBonuses.damageReduction ?? 0
        let afterDefense = Double(max(3, damage - defenseMitigation))
        let mitigatedDamage = max(2, Int((afterDefense * (1.0 - starDR)).rounded()))
        playerHP = max(0, playerHP - mitigatedDamage)
        playerHPPercent = Double(playerHP) / Double(max(1, playerMaxHP))

        // Visual flash
        playerFlash = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            self?.playerFlash = false
        }

        spawnDamageNumber(-mitigatedDamage, isBossDmg: false)

        if playerHP <= 0 {
            stopTimers()
            recordSessionRepsIfNeeded(syncStatsLocally: Self.shouldSyncLifetimeStatsLocally(forServerSettledVictory: false))
            TrackingManager.shared.track(.pveBattleCompleted(mode: "dungeon", bossId: "dungeon", won: false))
            phase = .defeat
        }
    }

    private func handleWaveCleared() {
        stopTimers()
        guard case .combat(let w) = phase else { return }

        if w >= 3 {
            // Immediately leave `.combat` so extra camera reps cannot trigger duplicate `resolvePvEBattle` calls.
            phase = .settlingVictory
            grantVictoryRewards()
        } else {
            phase = .waveClear(wave: w)
        }
    }

    func retryVictorySettlement() {
        guard case .settlementFailed = phase else { return }
        phase = .settlingVictory
        grantVictoryRewards()
    }

    static func shouldSyncLifetimeStatsLocally(forServerSettledVictory: Bool) -> Bool {
        !forServerSettledVictory
    }

    private func grantVictoryRewards() {
        // Server `resolvePvEBattle` atomically increments `stats.total*` and `progressions[cls].totalReps`.
        // Skip local `syncCharacter` on victory to prevent double-counting lifetime reps.
        recordSessionRepsIfNeeded(syncStatsLocally: Self.shouldSyncLifetimeStatsLocally(forServerSettledVictory: true))
        let cls = FirebaseService.shared.currentCharacter?.selectedClass
        let reps = totalSessionReps
        let sessionId = activeSessionId
        FirebaseService.shared.resolvePvEBattle(
            won: true,
            bossId: "dungeon",
            sessionId: sessionId,
            reps: reps,
            exerciseClass: cls
        ) { [weak self] result in
            DispatchQueue.main.async {
                guard let self else { return }
                guard result.success else {
                    // Keep the cleared run recoverable via Retry instead of discarding all 3 waves to `.intro`.
                    self.xpEarned = 0
                    self.goldEarned = 0
                    self.droppedLoot = nil
                    let msg = FirebaseService.shared.lastActionError ?? "Couldn't save dungeon rewards. Check your connection and retry."
                    self.phase = .settlementFailed(message: msg)
                    return
                }
                self.activeSessionId = nil
                self.xpEarned = result.xp
                self.goldEarned = result.gold
                if let id = result.droppedItemId,
                   let item = EquipmentItem.findItem(by: id) {
                    self.droppedLoot = item
                }
                DailyQuestProgressStore.record(.dungeonRun)
                if result.gold > 0 {
                    DailyQuestProgressStore.record(.goldEarned, amount: result.gold)
                }
                TrackingManager.shared.track(.pveBattleCompleted(mode: "dungeon", bossId: "dungeon", won: true))
                self.phase = .victory
            }
        }
    }

    static let maxLocalStatsRepDelta = 200

    static func clampedLocalStatsRepDelta(_ reps: Int) -> Int {
        min(max(0, reps), maxLocalStatsRepDelta)
    }

    private func recordSessionRepsIfNeeded(syncStatsLocally: Bool) {
        guard !hasRecordedSessionReps, totalSessionReps > 0 else { return }
        hasRecordedSessionReps = true
        guard let char = FirebaseService.shared.currentCharacter else { return }
        let reps = totalSessionReps
        if syncStatsLocally {
            let repsToSync = Self.clampedLocalStatsRepDelta(reps)
            let exercise = char.selectedClass
            if repsToSync > 0 {
                Task {
                    await FirebaseService.shared.logExerciseReps(exercise: exercise, reps: repsToSync)
                }
            }
        }
        DailyQuestProgressStore.recordExercise(for: char.selectedClass, amount: reps)
        FirebaseService.shared.addClanReps(reps)
    }

    private func stopTimers() {
        bossAttackTimer?.cancel()
        idleWarningTimer?.cancel()
        bossAttackTimer = nil
        idleWarningTimer = nil
    }

    private func spawnDamageNumber(_ value: Int, isBossDmg: Bool) {
        let id = UUID()
        let num = DamageNumber(id: id, value: value, isBossDamage: isBossDmg)
        damageNumbers.append(num)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
            self?.damageNumbers.removeAll { $0.id == id }
        }
    }
}

struct DamageNumber: Identifiable {
    let id: UUID
    let value: Int          // negative = damage dealt
    let isBossDamage: Bool  // true = player hits boss, false = boss hits player
}
