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
    let effectName: String         // Unique passive combat effect
    let weaknessClass: CharacterClass // Strictly from our real tracked catalog (Squats, Push-ups, Pull-ups, Dips)
    var maxHP: Int
    var currentHP: Int

    struct Blueprint {
        let id: String
        let name: String
        let role: String
        let imageName: String
        let colorHex: String
        let attackInterval: TimeInterval
        let baseAttackDmg: Int
        let baseRepDmg: Int
        let hpMultiplier: Double
        let effectName: String
        let weaknessClass: CharacterClass
        let tier: Int // 1 = Wave 1, 2 = Wave 2, 3 = Final Boss Wave 3
    }

    /// 18 Unique Handcrafted Dungeon Bosses (6 per Wave Tier) using strictly tracked exercises.
    static let roster: [Blueprint] = [
        // TIER 1 — DUNGEON GUARDIANS (Wave 1)
        Blueprint(id: "goblin_brute", name: "Goblin Brute", role: "DUNGEON GUARDIAN", imageName: "boss_goblin_brute", colorHex: "34D399", attackInterval: 3.2, baseAttackDmg: 8, baseRepDmg: 15, hpMultiplier: 10.0, effectName: "Wild Club Slam", weaknessClass: .archer, tier: 1),
        Blueprint(id: "cinder_hound", name: "Cinder Hound", role: "ASH STALKER", imageName: "boss_volcanic_peak", colorHex: "F97316", attackInterval: 2.9, baseAttackDmg: 9, baseRepDmg: 15, hpMultiplier: 10.5, effectName: "Ember Bleed", weaknessClass: .mage, tier: 1),
        Blueprint(id: "crypt_stalker", name: "Crypt Stalker", role: "SHADOW SCOUT", imageName: "boss_shadow_reaper", colorHex: "A78BFA", attackInterval: 2.8, baseAttackDmg: 10, baseRepDmg: 16, hpMultiplier: 10.5, effectName: "Dusk Chill", weaknessClass: .healer, tier: 1),
        Blueprint(id: "mire_gorgon", name: "Mire Gorgon", role: "STONE SENTRY", imageName: "boss_gorgon_behemoth", colorHex: "D97706", attackInterval: 3.4, baseAttackDmg: 9, baseRepDmg: 15, hpMultiplier: 11.2, effectName: "Granite Shell", weaknessClass: .swordsman, tier: 1),
        Blueprint(id: "frost_sentinel", name: "Frost Sentinel", role: "GLACIER GUARD", imageName: "boss_ice_colossus", colorHex: "38BDF8", attackInterval: 3.1, baseAttackDmg: 9, baseRepDmg: 15, hpMultiplier: 11.0, effectName: "Frostbite Aura", weaknessClass: .mage, tier: 1),
        Blueprint(id: "iron_acolyte", name: "Forge Acolyte", role: "MOLTEN SENTRY", imageName: "boss_iron_juggernaut", colorHex: "EA580C", attackInterval: 3.3, baseAttackDmg: 10, baseRepDmg: 16, hpMultiplier: 11.5, effectName: "Heated Plating", weaknessClass: .archer, tier: 1),

        // TIER 2 — ELITE WARDENS (Wave 2)
        Blueprint(id: "shadow_reaper", name: "Shadow Reaper", role: "UNDEAD SENTINEL", imageName: "boss_shadow_reaper", colorHex: "A78BFA", attackInterval: 2.5, baseAttackDmg: 15, baseRepDmg: 20, hpMultiplier: 16.0, effectName: "Soul Siphon", weaknessClass: .healer, tier: 2),
        Blueprint(id: "crimson_vampire", name: "Lord Malakor", role: "BLOOD SOVEREIGN", imageName: "boss_crimson_vampire", colorHex: "E11D48", attackInterval: 2.4, baseAttackDmg: 16, baseRepDmg: 20, hpMultiplier: 16.5, effectName: "Crimson Drain", weaknessClass: .healer, tier: 2),
        Blueprint(id: "storm_leviathan", name: "Tempestus", role: "STORM LEVIATHAN", imageName: "boss_storm_leviathan", colorHex: "06B6D4", attackInterval: 2.5, baseAttackDmg: 17, baseRepDmg: 21, hpMultiplier: 16.8, effectName: "Chain Lightning", weaknessClass: .swordsman, tier: 2),
        Blueprint(id: "venom_hydra", name: "Vexara Hydra", role: "TOXIC WARDEN", imageName: "boss_goblin_brute", colorHex: "10B981", attackInterval: 2.7, baseAttackDmg: 14, baseRepDmg: 20, hpMultiplier: 17.2, effectName: "Venom Spores", weaknessClass: .archer, tier: 2),
        Blueprint(id: "frost_valkyrie", name: "Glacier Empress", role: "FROST WARDEN", imageName: "boss_ice_colossus", colorHex: "67E8F9", attackInterval: 2.6, baseAttackDmg: 16, baseRepDmg: 20, hpMultiplier: 16.4, effectName: "Permafrost Nova", weaknessClass: .mage, tier: 2),
        Blueprint(id: "obsidian_sentinel", name: "Obsidian Warden", role: "DARK KNIGHT", imageName: "boss_dark_lord", colorHex: "C026D3", attackInterval: 2.6, baseAttackDmg: 17, baseRepDmg: 21, hpMultiplier: 17.0, effectName: "Void Counter", weaknessClass: .swordsman, tier: 2),

        // TIER 3 — FINAL DUNGEON OVERLORDS (Wave 3)
        Blueprint(id: "ancient_dragon", name: "Ancient Dragon", role: "ETERNAL FLAME", imageName: "boss_ancient_dragon", colorHex: "F97316", attackInterval: 2.1, baseAttackDmg: 25, baseRepDmg: 25, hpMultiplier: 24.0, effectName: "Hellfire Breath", weaknessClass: .archer, tier: 3),
        Blueprint(id: "iron_juggernaut", name: "Forgemaster Krag", role: "MOLTEN COLOSSUS", imageName: "boss_iron_juggernaut", colorHex: "EA580C", attackInterval: 2.3, baseAttackDmg: 26, baseRepDmg: 25, hpMultiplier: 25.0, effectName: "Anvil Quake", weaknessClass: .mage, tier: 3),
        Blueprint(id: "blood_baron", name: "Archon Sanguis", role: "SCARLET TYRANT", imageName: "boss_crimson_vampire", colorHex: "BE123C", attackInterval: 2.0, baseAttackDmg: 27, baseRepDmg: 26, hpMultiplier: 24.5, effectName: "Blood Frenzy", weaknessClass: .healer, tier: 3),
        Blueprint(id: "thunder_drake", name: "Valkor Tempest", role: "SKY CALAMITY", imageName: "boss_storm_leviathan", colorHex: "0EA5E9", attackInterval: 2.0, baseAttackDmg: 26, baseRepDmg: 26, hpMultiplier: 24.5, effectName: "Storm Overload", weaknessClass: .swordsman, tier: 3),
        Blueprint(id: "void_architect", name: "Void Emperor", role: "ABYSS SOVEREIGN", imageName: "boss_dark_lord", colorHex: "8B5CF6", attackInterval: 2.1, baseAttackDmg: 28, baseRepDmg: 26, hpMultiplier: 25.5, effectName: "Gravity Crush", weaknessClass: .mage, tier: 3),
        Blueprint(id: "abyssal_emperor", name: "Abyssal Devourer", role: "FINAL CALAMITY", imageName: "boss_abyssal_world_eater", colorHex: "EF4444", attackInterval: 1.95, baseAttackDmg: 29, baseRepDmg: 27, hpMultiplier: 26.5, effectName: "Cosmic Rift", weaknessClass: .archer, tier: 3)
    ]

    static func wave(_ wave: Int, charLevel: Int, combatPower: Int = 100, runSeed: Int = 0) -> DungeonBoss {
        let powerMult = max(1.0, Double(max(100, combatPower)) / 100.0)
        let tier = min(3, max(1, wave))
        let tierPool = roster.filter { $0.tier == tier }
        let pickIndex = abs(runSeed + wave * 3) % max(1, tierPool.count)
        let bp = tierPool[pickIndex]

        let expectedRepDmg = max(12.0, Double(bp.baseRepDmg) * powerMult)
        let minHP = (tier == 1 ? 180 : (tier == 2 ? 420 : 900)) + charLevel * (tier == 1 ? 8 : (tier == 2 ? 14 : 20))
        let hp = max(minHP, Int((expectedRepDmg * bp.hpMultiplier).rounded()))
        let dmg = bp.baseAttackDmg + charLevel * (tier == 3 ? 2 : 1)

        return DungeonBoss(
            id: bp.id,
            name: bp.name,
            subtitle: "WAVE \(tier) · \(bp.role)",
            imageName: bp.imageName,
            color: Color(hex: bp.colorHex),
            attackInterval: bp.attackInterval,
            attackDamage: dmg,
            repDamage: bp.baseRepDmg,
            effectName: bp.effectName,
            weaknessClass: bp.weaknessClass,
            maxHP: hp,
            currentHP: hp
        )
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
    private var startSessionTask: Task<String?, Never>? = nil
    private var startSessionGeneration: Int = 0
    @Published var lastHitWasCrit: Bool = false
    @Published var lastDamageDealt: Int = 0
    @Published var lastHitWasWeakness: Bool = false
    @Published var bossHitTrigger: Int = 0
    @Published var bossAttackTrigger: Int = 0
    private var currentRunSeed: Int = Int.random(in: 0...9999)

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
        startError = nil
        if let char = FirebaseService.shared.currentCharacter, char.energy < 10 {
            let msg = AppLanguageManager.shared.localized("Not enough energy (need 10 EN).")
            startError = msg
            completion?(false, msg)
            return
        }

        // Enter combat immediately (0ms perceived latency) while stamping the server session in parallel.
        startSessionGeneration += 1
        let myGen = startSessionGeneration
        startSessionTask?.cancel()
        activeSessionId = nil

        let cls = FirebaseService.shared.currentCharacter?.selectedClass
        let previousEnergy = FirebaseService.shared.currentCharacter?.energy
        if var live = FirebaseService.shared.currentCharacter {
            live.energy = max(0, live.energy - 10)
            FirebaseService.shared.currentCharacter = live
        }

        startDungeon()
        completion?(true, nil)

        startSessionTask = Task { @MainActor [weak self] in
            guard let self else { return nil }
            let result: Result<String, Error> = await withCheckedContinuation { cont in
                FirebaseService.shared.startPvEBattle(mode: "dungeon", bossId: "dungeon", exerciseClass: cls) { res in
                    cont.resume(returning: res)
                }
            }
            guard !Task.isCancelled, self.startSessionGeneration == myGen else { return nil }
            switch result {
            case .success(let sessionId):
                self.activeSessionId = sessionId
                return sessionId
            case .failure(let error):
                if let previousEnergy, var live = FirebaseService.shared.currentCharacter {
                    live.energy = previousEnergy
                    FirebaseService.shared.currentCharacter = live
                }
                self.stopTimers()
                self.startError = error.localizedDescription
                self.phase = .intro
                return nil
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
        startSessionGeneration += 1
        startSessionTask?.cancel()
        startSessionTask = nil
        stopTimers()
        recordSessionRepsIfNeeded(syncStatsLocally: Self.shouldSyncLifetimeStatsLocally(forServerSettledVictory: false))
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
        let isWeakness = char?.selectedClass == b.weaknessClass
        lastHitWasWeakness = isWeakness
        let weaknessMult = isWeakness ? 1.25 : 1.0
        let dmg = max(1, Int(Double(b.repDamage) * powerMult * clanDmgMult * starMult * critMult * weaknessMult * max(1.0, combo)))
        lastDamageDealt = dmg
        bossHitTrigger += 1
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
        if wave == 1 {
            currentRunSeed = Int.random(in: 0...9999)
        }
        let b = DungeonBoss.wave(wave, charLevel: char.level, combatPower: char.combatPower, runSeed: currentRunSeed)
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

        // Visual flash + boss lunge trigger
        bossAttackTrigger += 1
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
        Task { @MainActor [weak self] in
            guard let self else { return }
            var sessionId = self.activeSessionId
            if sessionId == nil, let pending = self.startSessionTask {
                sessionId = await pending.value
            }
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
                    self.startSessionTask = nil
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
