import SwiftUI
import Vision

// ─────────────────────────────────────────────────────────────────────────────
// MARK: - Boss Raid Entry Point
// ─────────────────────────────────────────────────────────────────────────────

struct BossRaidView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var phase: BossRaidPhase = .selection
    @State private var selectedBoss: RaidBoss = RaidBoss.all[0]
    @State private var selectedClass: CharacterClass = FirebaseService.shared.currentCharacter?.selectedClass ?? .archer
    @State private var raidResult: BossRaidResult? = nil
    @State private var activeSessionId: String? = nil
    @State private var isStartingRaid: Bool = false
    @State private var startErrorMessage: String? = nil

    var body: some View {
        ZStack {
            switch phase {
            case .selection:
                BossSelectionScreen(
                    selectedBoss: $selectedBoss,
                    selectedClass: $selectedClass,
                    isStarting: isStartingRaid,
                    startError: startErrorMessage,
                    onStart: {
                        guard !isStartingRaid else { return }
                        isStartingRaid = true
                        startErrorMessage = nil
                        FirebaseService.shared.startPvEBattle(
                            mode: "boss_raid",
                            bossId: selectedBoss.id,
                            exerciseClass: selectedClass
                        ) { result in
                            isStartingRaid = false
                            switch result {
                            case .success(let sessionId):
                                activeSessionId = sessionId
                                withAnimation(.easeInOut(duration: 0.4)) {
                                    phase = .fighting
                                }
                            case .failure(let error):
                                HapticManager.warning()
        FitRPGAudioEngine.shared.play(.combatDefeatToll)
                                startErrorMessage = error.localizedDescription
                            }
                        }
                    },
                    onBack: { dismiss() }
                )
                .transition(.opacity)

            case .fighting:
                BossRaidCameraView(
                    boss: selectedBoss,
                    characterClass: selectedClass,
                    sessionId: activeSessionId,
                    onComplete: { result in
                        activeSessionId = nil
                        withAnimation(.easeInOut(duration: 0.4)) {
                            raidResult = result
                            phase = .result
                        }
                    },
                    onExit: { _ in
                        activeSessionId = nil
                        withAnimation { phase = .selection }
                    }
                )
                .transition(.opacity)

            case .result:
                if let result = raidResult {
                    BossRaidResultScreen(
                        result: result,
                        boss: selectedBoss,
                        characterClass: selectedClass,
                        onPlayAgain: {
                            withAnimation(.easeInOut(duration: 0.4)) {
                                raidResult = nil
                                phase = .selection
                            }
                        },
                        onExit: { dismiss() }
                    )
                    .transition(.opacity)
                }
            }
        }
        .hideNavigationBar()
    }
}

// ─────────────────────────────────────────────────────────────────────────────
// MARK: - Phase / Model
// ─────────────────────────────────────────────────────────────────────────────

enum BossRaidPhase { case selection, fighting, result }

struct BossRaidResult {
    let victory: Bool
    let repsCompleted: Int
    let damageDealt: Int
    let bossMaxHP: Int
    let xpEarned: Int
    let goldEarned: Int
    var droppedItemId: String? = nil
    var graceWindow: Bool = false
}

struct RaidBoss: Identifiable {
    let id: String
    let name: String
    let title: String
    let imageName: String
    let maxHP: Int
    let attackPower: Int
    let attackInterval: TimeInterval
    let element: BossElement
    let xpReward: Int
    let goldReward: Int
    let description: String
    var effectName: String = "Enraged Cleave"
    var effectDetail: String = "Strikes harder when below 40% HP."
    var weaknessClass: CharacterClass = .swordsman
    var customAccentHex: String? = nil

    var displayColor: Color {
        if let hex = customAccentHex { return Color(hex: hex) }
        return element.color
    }

    enum BossElement: String {
        case fire = "Fire"
        case ice = "Ice"
        case shadow = "Shadow"
        case earth = "Earth"
        case dark = "Dark"
        case volcanic = "Volcanic"
        case nature = "Nature"

        var color: Color {
            switch self {
            case .fire: return Color(red: 1.0, green: 0.35, blue: 0.1)
            case .ice: return Color(red: 0.3, green: 0.75, blue: 1.0)
            case .shadow: return Color(red: 0.65, green: 0.42, blue: 0.96)
            case .earth: return Color(red: 0.65, green: 0.50, blue: 0.25)
            case .dark: return Color(red: 0.85, green: 0.25, blue: 0.45)
            case .volcanic: return Color(red: 1.0, green: 0.55, blue: 0.1)
            case .nature: return Theme.mossBright
            }
        }

        var icon: String {
            switch self {
            case .fire: return "flame.fill"
            case .ice: return "snowflake"
            case .shadow: return "moon.fill"
            case .earth: return "mountain.2.fill"
            case .dark: return "eye.trianglebadge.exclamationmark"
            case .volcanic: return "tropicalstorm"
            case .nature: return "leaf.fill"
            }
        }
    }

    static let all: [RaidBoss] = [
        // ── Original 7 Raid Bosses (Enhanced with Passive Effects & Catalog Weaknesses) ──
        RaidBoss(
            id: "goblin_brute",
            name: "Goblin Warchief",
            title: "THE BRUTE KING",
            imageName: "boss_goblin_brute",
            maxHP: 350,
            attackPower: 12,
            attackInterval: 6.5,
            element: .nature,
            xpReward: 300,
            goldReward: 100,
            description: "The largest goblin ever seen. A mindless engine of destruction.",
            effectName: "Reckless Smash",
            effectDetail: "Heavy club swings with slow recovery; Squats stagger his stance.",
            weaknessClass: .archer,
            customAccentHex: "34D399"
        ),
        RaidBoss(
            id: "cinder_hound",
            name: "Cinder Hound",
            title: "ASH-PIT STALKER",
            imageName: "boss_volcanic_peak",
            maxHP: 420,
            attackPower: 14,
            attackInterval: 5.2,
            element: .fire,
            xpReward: 340,
            goldReward: 125,
            description: "A molten-fang beast that leaps through smoking ruins.",
            effectName: "Searing Bite",
            effectDetail: "Applies burning ember pressure on missed rhythm; Push-ups extinguish his charge.",
            weaknessClass: .mage,
            customAccentHex: "FB923C"
        ),
        RaidBoss(
            id: "gorgon_behemoth",
            name: "Gorgon Behemoth",
            title: "THE STONE BREAKER",
            imageName: "boss_gorgon_behemoth",
            maxHP: 480,
            attackPower: 16,
            attackInterval: 6.0,
            element: .earth,
            xpReward: 350,
            goldReward: 140,
            description: "A primordial colossus of stone and fury. Its gaze turns heroes to statues.",
            effectName: "Granite Carapace",
            effectDetail: "Thick stone armor cracks wide open under explosive Pull-ups.",
            weaknessClass: .swordsman,
            customAccentHex: "D97706"
        ),
        RaidBoss(
            id: "blight_colossus",
            name: "Thornheart Titan",
            title: "BLIGHTED ROOT MONARCH",
            imageName: "boss_goblin_brute",
            maxHP: 510,
            attackPower: 17,
            attackInterval: 5.6,
            element: .nature,
            xpReward: 440,
            goldReward: 180,
            description: "An ancient moss-choked guardian corrupted by dungeon spores.",
            effectName: "Spore Cloud",
            effectDetail: "Releases toxic mist every cycle; radiant Dips purify his aura.",
            weaknessClass: .healer,
            customAccentHex: "10B981"
        ),
        RaidBoss(
            id: "ice_colossus",
            name: "Ice Colossus",
            title: "THE FROZEN TITAN",
            imageName: "boss_ice_colossus",
            maxHP: 540,
            attackPower: 18,
            attackInterval: 5.5,
            element: .ice,
            xpReward: 400,
            goldReward: 160,
            description: "A colossal behemoth born from glacial depths. Its touch freezes all.",
            effectName: "Glacial Chill",
            effectDetail: "Slows hesitant heroes; rhythmic Push-ups shatter his frost shell.",
            weaknessClass: .mage,
            customAccentHex: "38BDF8"
        ),
        RaidBoss(
            id: "volcanic_peak",
            name: "Volcanic Titan",
            title: "THE MAGMA LORD",
            imageName: "boss_volcanic_peak",
            maxHP: 580,
            attackPower: 19,
            attackInterval: 5.0,
            element: .volcanic,
            xpReward: 420,
            goldReward: 170,
            description: "Born in the heart of the volcano. Lava is its lifeblood.",
            effectName: "Magma Eruption",
            effectDetail: "Erupts in glowing cinder waves below 50% HP; deep Squats break balance.",
            weaknessClass: .archer,
            customAccentHex: "FF5A1F"
        ),
        RaidBoss(
            id: "ember_warden",
            name: "Pyre Sentinel",
            title: "KEEPER OF THE CINDER GATE",
            imageName: "boss_ancient_dragon",
            maxHP: 610,
            attackPower: 20,
            attackInterval: 4.8,
            element: .fire,
            xpReward: 460,
            goldReward: 195,
            description: "Sworn protector of the obsidian vault wielding twin flame blades.",
            effectName: "Cinder Shield",
            effectDetail: "Ignites his armor on impact; relentless Pull-ups pierce straight through.",
            weaknessClass: .swordsman,
            customAccentHex: "F97316"
        ),
        RaidBoss(
            id: "shadow_reaper",
            name: "Shadow Reaper",
            title: "THE SOUL HARVESTER",
            imageName: "boss_shadow_reaper",
            maxHP: 640,
            attackPower: 22,
            attackInterval: 4.2,
            element: .shadow,
            xpReward: 450,
            goldReward: 185,
            description: "A phantom that feeds on mortal fear. Darkness is its domain.",
            effectName: "Phantom Scythe",
            effectDetail: "Rapid spectral slashes punish long rests; clean Dips dispel the dark.",
            weaknessClass: .healer,
            customAccentHex: "A855F7"
        ),
        RaidBoss(
            id: "obsidian_sentinel",
            name: "Obsidian Knight",
            title: "CURSED CITADEL CHAMPION",
            imageName: "boss_iron_juggernaut",
            maxHP: 690,
            attackPower: 23,
            attackInterval: 4.7,
            element: .earth,
            xpReward: 480,
            goldReward: 210,
            description: "An undefeated black-steel knight fused into cursed plate armor.",
            effectName: "Iron Bulwark",
            effectDetail: "High physical guard; arcane Push-ups overload his forged seams.",
            weaknessClass: .mage,
            customAccentHex: "F59E0B"
        ),
        RaidBoss(
            id: "frost_valkyrie",
            name: "Freya, Glacier Empress",
            title: "CROWN OF PERMAFROST",
            imageName: "boss_ice_colossus",
            maxHP: 740,
            attackPower: 24,
            attackInterval: 4.4,
            element: .ice,
            xpReward: 490,
            goldReward: 215,
            description: "Empress of the northern spire who rains razor icicles across the floor.",
            effectName: "Hailstorm Volley",
            effectDetail: "Fast frost bursts; explosive Squats keep your momentum unbroken.",
            weaknessClass: .archer,
            customAccentHex: "67E8F9"
        ),
        RaidBoss(
            id: "ancient_dragon",
            name: "Ancient Dragon",
            title: "THE ETERNAL FLAME",
            imageName: "boss_ancient_dragon",
            maxHP: 790,
            attackPower: 25,
            attackInterval: 4.6,
            element: .fire,
            xpReward: 500,
            goldReward: 220,
            description: "A legend brought to life. Its fire consumes all who dare challenge it.",
            effectName: "Dragonfire Roar",
            effectDetail: "Enrages at 35% HP with scorching breath; Pull-ups stagger its wings.",
            weaknessClass: .swordsman,
            customAccentHex: "EF4444"
        ),
        RaidBoss(
            id: "venom_hydra",
            name: "Vexara, Venom Hydra",
            title: "THREE-HEADED PLAGUE",
            imageName: "boss_gorgon_behemoth",
            maxHP: 840,
            attackPower: 26,
            attackInterval: 4.5,
            element: .nature,
            xpReward: FitRPGEconomyCaps.pveXP,
            goldReward: 240,
            description: "A multi-headed swamp monstrosity dripping luminous acid.",
            effectName: "Toxic Regeneration",
            effectDetail: "Corrosive bites wear down shields; radiant Dips neutralize the venom.",
            weaknessClass: .healer,
            customAccentHex: "22C55E"
        ),
        RaidBoss(
            id: "crimson_vampire",
            name: "Lord Malakor",
            title: "CRIMSON BLOOD SOVEREIGN",
            imageName: "boss_crimson_vampire",
            maxHP: 910,
            attackPower: 28,
            attackInterval: 4.1,
            element: .dark,
            xpReward: FitRPGEconomyCaps.pveXP,
            goldReward: FitRPGEconomyCaps.pveGold,
            description: "Aristocratic horned vampire sovereign wrapped in swirling blood-crimson energy.",
            effectName: "Crimson Siphon",
            effectDetail: "Fast nocturnal lunges punish pauses; solar Dips shatter his crimson wards.",
            weaknessClass: .healer,
            customAccentHex: "E11D48"
        ),
        RaidBoss(
            id: "blood_baron",
            name: "Baron Sanguis",
            title: "SCARLET EXECUTIONER",
            imageName: "boss_crimson_vampire",
            maxHP: 960,
            attackPower: 30,
            attackInterval: 4.0,
            element: .dark,
            xpReward: FitRPGEconomyCaps.pveXP,
            goldReward: FitRPGEconomyCaps.pveGold,
            description: "Master of the Crimson Crypt whose twin blades hunger for high-combo fighters.",
            effectName: "Blood Frenzy",
            effectDetail: "Attack speed accelerates every 10 seconds; Push-ups break his focus.",
            weaknessClass: .mage,
            customAccentHex: "BE123C"
        ),
        RaidBoss(
            id: "bone_sovereign",
            name: "Ossuary Lich King",
            title: "MONARCH OF THE CRYPT",
            imageName: "boss_shadow_reaper",
            maxHP: 1020,
            attackPower: 31,
            attackInterval: 4.3,
            element: .shadow,
            xpReward: FitRPGEconomyCaps.pveXP,
            goldReward: FitRPGEconomyCaps.pveGold,
            description: "A crowned skeletal overlord commanding swirling teal soul-fire.",
            effectName: "Soul Chains",
            effectDetail: "Hexes weak tempo with necrotic bursts; explosive Squats snap his chains.",
            weaknessClass: .archer,
            customAccentHex: "818CF8"
        ),
        RaidBoss(
            id: "storm_leviathan",
            name: "Tempestus Leviathan",
            title: "ABYSSAL THUNDER SERPENT",
            imageName: "boss_storm_leviathan",
            maxHP: 1120,
            attackPower: 33,
            attackInterval: 3.9,
            element: .ice,
            xpReward: FitRPGEconomyCaps.pveXP,
            goldReward: FitRPGEconomyCaps.pveGold,
            description: "Colossal ocean-storm dragon crackling with cyan lightning horns.",
            effectName: "Chain Lightning",
            effectDetail: "Electrifies the arena with sudden arcs; Pull-ups ground his surge.",
            weaknessClass: .swordsman,
            customAccentHex: "06B6D4"
        ),
        RaidBoss(
            id: "thunder_drake",
            name: "Valkor Storm-Drake",
            title: "SKY-SHATTER WYRM",
            imageName: "boss_storm_leviathan",
            maxHP: 1200,
            attackPower: 35,
            attackInterval: 3.8,
            element: .ice,
            xpReward: FitRPGEconomyCaps.pveXP,
            goldReward: FitRPGEconomyCaps.pveGold,
            description: "A winged thunder titan diving out of storm-black clouds.",
            effectName: "Static Overload",
            effectDetail: "Builds charge into mega-bolts; high-cadence Squats disrupt his storm.",
            weaknessClass: .archer,
            customAccentHex: "0EA5E9"
        ),
        RaidBoss(
            id: "iron_juggernaut",
            name: "Forgemaster Krag",
            title: "MOLTEN IRON JUGGERNAUT",
            imageName: "boss_iron_juggernaut",
            maxHP: 1280,
            attackPower: 36,
            attackInterval: 4.4,
            element: .volcanic,
            xpReward: FitRPGEconomyCaps.pveXP,
            goldReward: FitRPGEconomyCaps.pveGold,
            description: "Massive obsidian-and-iron furnace golem burning with molten magma cracks.",
            effectName: "Furnace Overheat",
            effectDetail: "Heavy molten slams shake the floor; rapid Push-ups crack his core.",
            weaknessClass: .mage,
            customAccentHex: "EA580C"
        ),
        RaidBoss(
            id: "dark_lord",
            name: "Dark Lord",
            title: "THE VOID EMPEROR",
            imageName: "boss_dark_lord",
            maxHP: 1350,
            attackPower: 38,
            attackInterval: 4.0,
            element: .dark,
            xpReward: FitRPGEconomyCaps.pveXP,
            goldReward: FitRPGEconomyCaps.pveGold,
            description: "Emperor of the abyss. His power warps reality itself.",
            effectName: "Eclipse Pressure",
            effectDetail: "Crushing void slams test endurance; crisp Dips pierce his shadow cloak.",
            weaknessClass: .healer,
            customAccentHex: "C026D3"
        ),
        RaidBoss(
            id: "glacier_wyrm",
            name: "Niflheimr Wyrm",
            title: "ABSOLUTE ZERO SOVEREIGN",
            imageName: "boss_ice_colossus",
            maxHP: 1460,
            attackPower: 40,
            attackInterval: 3.9,
            element: .ice,
            xpReward: FitRPGEconomyCaps.pveXP,
            goldReward: FitRPGEconomyCaps.pveGold,
            description: "An apex frost wyrm whose roar freezes molten steel mid-air.",
            effectName: "Deep Freeze",
            effectDetail: "Punishes broken combos with shatter blasts; Pull-ups melt his guard.",
            weaknessClass: .swordsman,
            customAccentHex: "22D3EE"
        ),
        RaidBoss(
            id: "void_architect",
            name: "Xylaroth, Void Weaver",
            title: "ASTRAL RIFT ARCHITECT",
            imageName: "boss_abyssal_world_eater",
            maxHP: 1580,
            attackPower: 44,
            attackInterval: 3.7,
            element: .shadow,
            xpReward: FitRPGEconomyCaps.pveXP,
            goldReward: FitRPGEconomyCaps.pveGold,
            description: "Eldritch cosmic weaver surrounded by orbiting violet-indigo galaxy rings.",
            effectName: "Gravity Collapse",
            effectDetail: "Twists time between attacks; explosive Push-ups shatter his astral rings.",
            weaknessClass: .mage,
            customAccentHex: "8B5CF6"
        ),
        RaidBoss(
            id: "forge_colossus",
            name: "Vulcanos Dreadnought",
            title: "SIEGE ENGINE OF ASH",
            imageName: "boss_iron_juggernaut",
            maxHP: 1700,
            attackPower: 48,
            attackInterval: 3.8,
            element: .volcanic,
            xpReward: FitRPGEconomyCaps.pveXP,
            goldReward: FitRPGEconomyCaps.pveGold,
            description: "Towering siege titan forged from volcanic iron and shattered crowns.",
            effectName: "Seismic Anvil",
            effectDetail: "Earth-shaking heavy blows; deep Squats break his armored kneecaps.",
            weaknessClass: .archer,
            customAccentHex: "F59E0B"
        ),
        RaidBoss(
            id: "abyssal_emperor",
            name: "Apophis Abyssal",
            title: "SUPREME DUNGEON OVERLORD",
            imageName: "boss_abyssal_world_eater",
            maxHP: 1850,
            attackPower: 54,
            attackInterval: 3.4,
            element: .dark,
            xpReward: FitRPGEconomyCaps.pveXP,
            goldReward: FitRPGEconomyCaps.pveGold,
            description: "The ultimate dungeon calamity uniting flame, void, and lightning fury.",
            effectName: "Ragnarok Surge",
            effectDetail: "Escalating omni-strikes below 40% HP; master-level Pull-ups claim victory.",
            weaknessClass: .swordsman,
            customAccentHex: "EF4444"
        )
    ]
}

// ─────────────────────────────────────────────────────────────────────────────
// MARK: - Boss Selection Screen
// ─────────────────────────────────────────────────────────────────────────────

struct BossSelectionScreen: View {
    @Binding var selectedBoss: RaidBoss
    @Binding var selectedClass: CharacterClass
    var isStarting: Bool = false
    var startError: String? = nil
    let onStart: () -> Void
    let onBack: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var scrollPage: Int = 0

    var body: some View {
        ZStack {
            AnimatedBackgroundView(backgroundType: .arena, isAnimated: false)
                .ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 16) {
                    // Top bar
                    HStack {
                        RPGCloseButton(action: onBack, biome: .tavernMoss)
                        Spacer()
                        VStack(spacing: 2) {
                            Text("BOSS RAID")
                                .font(.system(size: 16, weight: .black, design: .monospaced))
                                .foregroundStyle(Theme.kingdomGoldBright)
                                .tracking(2)
                            Text("Select your challenge")
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(Theme.textSecondary)
                        }
                        Spacer()
                        Color.clear.frame(width: 44, height: 44)
                    }
                    .padding(.horizontal)
                    .padding(.top, 12)

                    // Boss carousel
                    TabView(selection: $scrollPage) {
                        ForEach(Array(RaidBoss.all.enumerated()), id: \.element.id) { index, boss in
                            Button {
                                withAnimation(reduceMotion ? nil : Theme.Motion.snappy) {
                                    selectedBoss = boss
                                    scrollPage = index
                                }
                            } label: {
                                BossCard(boss: boss, isSelected: selectedBoss.id == boss.id)
                            }
                            .buttonStyle(.plain)
                            .tag(index)
                        }
                    }
                    .tabViewStyle(.page(indexDisplayMode: .never))
                    .frame(height: 290)
                    .onChange(of: scrollPage) { _, newVal in
                        guard RaidBoss.all.indices.contains(newVal) else { return }
                        withAnimation(reduceMotion ? nil : Theme.Motion.snappy) {
                            selectedBoss = RaidBoss.all[newVal]
                        }
                    }

                    // Compact Boss Counter & Pager Pill (Clean for 23 Bosses!)
                    HStack(spacing: 10) {
                        Button {
                            guard scrollPage > 0 else { return }
                            HapticManager.selection()
                            withAnimation(reduceMotion ? nil : Theme.Motion.snappy) {
                                scrollPage -= 1
                            }
                        } label: {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 12, weight: .black))
                                .foregroundStyle(scrollPage > 0 ? Theme.kingdomGoldBright : Theme.textMuted.opacity(0.4))
                                .frame(width: 28, height: 28)
                                .background(Circle().fill(Color.white.opacity(0.08)))
                        }
                        .disabled(scrollPage == 0)

                        Text("BOSS \(scrollPage + 1) / \(RaidBoss.all.count)")
                            .font(.system(size: 11, weight: .black, design: .monospaced))
                            .foregroundStyle(Theme.kingdomGoldBright)
                            .monospacedDigit()
                            .padding(.horizontal, 12)
                            .padding(.vertical, 5)
                            .background(Capsule().fill(Color.black.opacity(0.45)))
                            .overlay(Capsule().stroke(selectedBoss.displayColor.opacity(0.55), lineWidth: 1))

                        Button {
                            guard scrollPage < RaidBoss.all.count - 1 else { return }
                            HapticManager.selection()
                            withAnimation(reduceMotion ? nil : Theme.Motion.snappy) {
                                scrollPage += 1
                            }
                        } label: {
                            Image(systemName: "chevron.right")
                                .font(.system(size: 12, weight: .black))
                                .foregroundStyle(scrollPage < RaidBoss.all.count - 1 ? Theme.kingdomGoldBright : Theme.textMuted.opacity(0.4))
                                .frame(width: 28, height: 28)
                                .background(Circle().fill(Color.white.opacity(0.08)))
                        }
                        .disabled(scrollPage >= RaidBoss.all.count - 1)
                    }

                    // Boss Passive Effect & Counter Exercise Banner
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 5) {
                                Image(systemName: "sparkles")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(selectedBoss.displayColor)
                                Text(selectedBoss.effectName.uppercased())
                                    .font(.system(size: 10, weight: .black, design: .monospaced))
                                    .foregroundStyle(selectedBoss.displayColor)
                            }
                            Text(selectedBoss.effectDetail)
                                .font(.system(size: 11, weight: .medium, design: .rounded))
                                .foregroundStyle(Theme.textSecondary)
                                .lineLimit(2)
                        }
                        Spacer(minLength: 6)
                        VStack(alignment: .trailing, spacing: 2) {
                            Text("WEAKNESS +25%")
                                .font(.system(size: 8, weight: .black, design: .monospaced))
                                .foregroundStyle(Theme.mossBright)
                            HStack(spacing: 4) {
                                CharacterClassGlyph(charClass: selectedBoss.weaknessClass, size: 12)
                                Text(LocalizedStringKey(selectedBoss.weaknessClass.primaryExercise))
                                    .textCase(.uppercase)
                                    .font(.system(size: 11, weight: .black, design: .rounded))
                                    .foregroundStyle(selectedBoss.weaknessClass.themeColor)
                            }
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 6)
                        .background(selectedBoss.weaknessClass.themeColor.opacity(0.14))
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(selectedBoss.weaknessClass.themeColor.opacity(0.45), lineWidth: 1)
                        )
                    }
                    .tavernCard(cornerRadius: 14, padding: 12, accentColor: selectedBoss.displayColor, showMoss: false)
                    .padding(.horizontal)

                    // Boss stats plaque
                    HStack(spacing: 16) {
                        VStack(spacing: 4) {
                            Text("BOSS HP")
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .foregroundStyle(Theme.textMuted)
                            Text("\(selectedBoss.maxHP)")
                                .font(.system(size: 20, weight: .black, design: .monospaced))
                                .foregroundStyle(.white)
                                .monospacedDigit()
                        }
                        .frame(maxWidth: .infinity)

                        Rectangle().fill(Theme.border).frame(width: 1, height: 32)

                        VStack(spacing: 4) {
                            Text("ATK PWR")
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .foregroundStyle(Theme.textMuted)
                            Text("\(selectedBoss.attackPower)")
                                .font(.system(size: 20, weight: .black, design: .monospaced))
                                .foregroundStyle(selectedBoss.element.color)
                                .monospacedDigit()
                        }
                        .frame(maxWidth: .infinity)

                        Rectangle().fill(Theme.border).frame(width: 1, height: 32)

                        VStack(spacing: 4) {
                            Text("REWARDS")
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .foregroundStyle(Theme.textMuted)
                            HStack(spacing: 4) {
                                Image(systemName: "star.fill")
                                    .font(.system(size: 11))
                                    .foregroundStyle(Theme.kingdomGoldBright)
                                Text("\(selectedBoss.xpReward)")
                                    .font(.system(size: 15, weight: .black, design: .monospaced))
                                    .foregroundStyle(.white)
                                    .monospacedDigit()
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .tavernCard(cornerRadius: 16, padding: 14, accentColor: selectedBoss.element.color, showMoss: false)
                    .padding(.horizontal)

                    // Class selector
                    VStack(spacing: 10) {
                        Text("CHOOSE YOUR CLASS")
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundStyle(Theme.textSecondary)
                            .tracking(2)

                        HStack(spacing: 10) {
                            ForEach(CharacterClass.allCases) { cls in
                                let isChosen = selectedClass == cls
                                Button(action: {
                                    HapticManager.selection()
                                    withAnimation(reduceMotion ? nil : Theme.Motion.snappy) { selectedClass = cls }
                                }) {
                                    VStack(spacing: 6) {
                                        CharacterClassGlyph(
                                            charClass: cls,
                                            size: 20,
                                            tint: isChosen ? cls.themeColor : Theme.textMuted
                                        )
                                        Text(LocalizedStringKey(cls.primaryExercise))
                                            .textCase(.uppercase)
                                            .font(.system(size: 10, weight: .black, design: .monospaced))
                                            .foregroundStyle(isChosen ? Theme.textPrimary : Theme.textMuted)
                                            .lineLimit(1)
                                            .minimumScaleFactor(0.75)
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                                    .tavernCard(
                                        cornerRadius: 12,
                                        padding: 4,
                                        accentColor: isChosen ? cls.themeColor : nil,
                                        showMoss: isChosen
                                    )
                                }
                                .buttonStyle(TactileButtonStyle())
                            }
                        }
                        .padding(.horizontal)
                    }

                    if let startError {
                        Text(LocalizedStringKey(startError))
                            .font(.system(.caption, design: .rounded).weight(.semibold))
                            .foregroundStyle(Theme.danger)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal)
                    }

                    Button(action: {
                        HapticManager.medium()
                        onStart()
                    }) {
                        HStack(spacing: 10) {
                            if isStarting {
                                ProgressView()
                                    .tint(.black)
                            } else {
                                Image(systemName: "bolt.fill")
                                Text("\(AppLanguageManager.shared.localized("RAID")) \(AppLanguageManager.shared.localized(selectedBoss.name).uppercased()) · 10 EN")
                                    .tracking(1.0)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.8)
                            }
                        }
                    }
                    .disabled(isStarting)
                    .buttonStyle(KingdomGoldButtonStyle())
                    .padding(.horizontal)
                    .padding(.bottom, 32)
                }
                .readableContainer()
            }
        }
    }
}

// ─────────────────────────────────────────────────────────────────────────────
// MARK: - Boss Card
// ─────────────────────────────────────────────────────────────────────────────

struct BossCard: View {
    let boss: RaidBoss
    let isSelected: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            RadialGradient(
                colors: [boss.displayColor.opacity(isSelected ? 0.34 : 0.16), Color.clear],
                center: UnitPoint(x: 0.5, y: 0.38),
                startRadius: 4,
                endRadius: 155
            )
            .frame(width: 280, height: 260)

            Image(boss.imageName)
                .resizable()
                .scaledToFill()
                .frame(width: 235, height: 210)
                .clipped()
                .mask(
                    RadialGradient(
                        stops: [
                            .init(color: .white, location: 0.0),
                            .init(color: .white, location: 0.54),
                            .init(color: .white.opacity(0.55), location: 0.78),
                            .init(color: .clear, location: 1.0)
                        ],
                        center: UnitPoint(x: 0.5, y: 0.42),
                        startRadius: 8,
                        endRadius: 122
                    )
                )
                .shadow(color: boss.displayColor.opacity(0.5), radius: 18)
                .scaleEffect(isSelected ? 1.04 : 0.92)
                .offset(y: -26)
                .animation(reduceMotion ? nil : Theme.Motion.snappy, value: isSelected)
        }
        .frame(maxWidth: .infinity)
        .overlay(alignment: .bottom) {
            VStack(spacing: 4) {
                HStack(spacing: 6) {
                    Image(systemName: boss.element.icon)
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(boss.displayColor)
                    Text(LocalizedStringKey(boss.element.rawValue))
                        .textCase(.uppercase)
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundStyle(boss.displayColor)
                }
                Text(LocalizedStringKey(boss.name))
                    .textCase(.uppercase)
                    .font(.system(size: 18, weight: .black, design: .monospaced))
                    .foregroundStyle(.white)
                Text(LocalizedStringKey(boss.title))
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.65))
                Text(LocalizedStringKey(boss.description))
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.textSecondary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .padding(.horizontal, 26)
            }
            .padding(.bottom, 6)
        }
    }
}

// ─────────────────────────────────────────────────────────────────────────────
// MARK: - Boss Raid Camera View
// ─────────────────────────────────────────────────────────────────────────────

struct BossRaidCameraView: View {
    let boss: RaidBoss
    let characterClass: CharacterClass
    var isWorldBoss: Bool = false
    var sessionId: String? = nil
    let onComplete: (BossRaidResult) -> Void
    let onExit: (Int) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var vm: CameraTrackingVM
    @State private var playerHP: Int
    @State private var bossAttackTimer: Timer? = nil
    @State private var showDamageFlash: Bool = false
    @State private var damageFlashText: String = ""
    @State private var playerDamageFlash: Bool = false
    @State private var bossDefeated: Bool = false
    @State private var playerDefeated: Bool = false
    @State private var bossAttackFlash: Bool = false
    @State private var bossHitTrigger: Int = 0
    @State private var bossAttackTrigger: Int = 0
    @State private var lastHitDamage: Int = 0
    @State private var lastHitWasCrit: Bool = false
    @State private var lastRepCount: Int = 0
    @State private var hasLockedPlayerOnce: Bool = false
    @State private var showFleeConfirm: Bool = false
    @State private var bossAttackTelegraph: Bool = false
    @State private var worldBossSecondsRemaining: Int = 60
    @State private var hasRecordedSessionReps: Bool = false
    @State private var isSettlingVictory: Bool = false
    @State private var settlementFailedMessage: String? = nil
    @State private var didPlayEnrageRoar: Bool = false
    @State private var lastComboTier: Int = 0
    @StateObject private var vfxFeed = ORFXStrikeFeed()

    private let playerMaxHP: Int

    /// Level-scaled player raid HP (independent of current arena energy so low energy never cripples raids).
    static func computePlayerMaxHP(level: Int, clanBonusHP: Int, constellationBonusHP: Int = 0) -> Int {
        100 + max(1, level) * 15 + max(0, clanBonusHP) + max(0, constellationBonusHP)
    }

    init(
        boss: RaidBoss,
        characterClass: CharacterClass,
        isWorldBoss: Bool = false,
        sessionId: String? = nil,
        onComplete: @escaping (BossRaidResult) -> Void,
        onExit: @escaping (Int) -> Void
    ) {
        self.boss = boss
        self.characterClass = characterClass
        self.isWorldBoss = isWorldBoss
        self.sessionId = sessionId
        self.onComplete = onComplete
        self.onExit = onExit

        let char = FirebaseService.shared.currentCharacter
        let bonusHP = FirebaseService.shared.userClan?.bonusRaidHP ?? 0
        let starBonuses = char?.constellationBonuses ?? .zero
        let level = char?.level ?? 1
        let charHP = Self.computePlayerMaxHP(level: level, clanBonusHP: bonusHP, constellationBonusHP: starBonuses.bonusMaxHP)
        self.playerMaxHP = charHP
        self._playerHP = State(initialValue: charHP)

        let power = char?.combatPower ?? 100
        let starMult = 1.0 + starBonuses.damageBonus + starBonuses.bossDamageBonus
        let dmgPerRep: Int
        if isWorldBoss {
            // Mirrors server `attackWorldBoss`: floor(power * 0.15) * (1 + damageBonus + bossDamageBonus)
            dmgPerRep = max(1, Int(Double(max(1, Int(Double(power) * 0.15))) * starMult))
        } else {
            let clanDmgMult = FirebaseService.shared.userClan?.damageMultiplier ?? 1.0
            let weaknessMult = (characterClass == boss.weaknessClass) ? 1.25 : 1.0
            dmgPerRep = max(10, Int(Double(power) * 0.18 * clanDmgMult * starMult * weaknessMult))
        }

        self._vm = StateObject(wrappedValue: CameraTrackingVM(
            selectedClass: characterClass,
            bossMaxHP: boss.maxHP,
            damagePerRep: dmgPerRep,
            bossName: boss.name,
            bossImage: boss.imageName,
            isDungeonMode: true,
            onComplete: nil
        ))
    }

    private var isRaidCombatPaused: Bool {
        showFleeConfirm || !vm.isPersonDetected || scenePhase != .active
    }

    var playerHPFraction: Double {
        guard playerMaxHP > 0 else { return 1.0 }
        return Double(max(0, playerHP)) / Double(playerMaxHP)
    }

    var body: some View {
        GeometryReader { safeGeo in
            let safeInsets = safeGeo.safeAreaInsets
            let fullWidth = safeGeo.size.width + safeInsets.leading + safeInsets.trailing
            let fullHeight = safeGeo.size.height + safeInsets.top + safeInsets.bottom
            let isLandscape = fullWidth > fullHeight
            let splitLength = max(0, (isLandscape ? fullWidth : fullHeight) - 3)
            ZStack {
                Color.black.ignoresSafeArea()

                Group {
                    if isLandscape {
                        HStack(spacing: 0) {
                            bossArenaHalf(geo: safeGeo, safeInsets: safeInsets, isLandscape: true)
                                .frame(width: splitLength * 0.46, height: fullHeight)
                            hammeredGoldDivider(isLandscape: true)
                            cameraArenaHalf(geo: safeGeo, safeInsets: safeInsets, isLandscape: true)
                                .frame(width: splitLength * 0.54, height: fullHeight)
                                .clipped()
                        }
                    } else {
                        VStack(spacing: 0) {
                            bossArenaHalf(geo: safeGeo, safeInsets: safeInsets, isLandscape: false)
                                .frame(height: splitLength * 0.48)
                            hammeredGoldDivider(isLandscape: false)
                            cameraArenaHalf(geo: safeGeo, safeInsets: safeInsets, isLandscape: false)
                                .frame(height: splitLength * 0.52)
                                .clipped()
                        }
                    }
                }

                ORFXCombatOverlay(strikes: vfxFeed.strikes)

                if playerDefeated {
                    LinearGradient(colors: [Theme.danger.opacity(0.75), Color.black], startPoint: .top, endPoint: .bottom)
                        .ignoresSafeArea()
                    VStack(spacing: 16) {
                        Image(systemName: "heart.slash.fill")
                            .font(.system(size: 56, weight: .bold))
                            .foregroundStyle(.white)
                        Text("DEFEATED")
                            .font(.system(size: 34, weight: .black, design: .monospaced))
                            .foregroundStyle(.white)
                    }
                }

                if bossDefeated && !isWorldBoss {
                    LinearGradient(colors: [Theme.kingdomGold.opacity(0.65), Color.black], startPoint: .top, endPoint: .bottom)
                        .ignoresSafeArea()
                    if let failMsg = settlementFailedMessage {
                        VStack(spacing: 16) {
                            Image(systemName: "wifi.exclamationmark")
                                .font(.system(size: 44, weight: .bold))
                                .foregroundStyle(Theme.warning)
                            Text("REWARD SYNC FAILED")
                                .font(.system(size: 20, weight: .black, design: .monospaced))
                                .foregroundStyle(Theme.textPrimary)
                            Text(LocalizedStringKey(failMsg))
                                .font(.subheadline)
                                .foregroundStyle(Theme.textSecondary)
                                .multilineTextAlignment(.center)
                            Button("RETRY CLAIM") {
                                HapticManager.medium()
                                settleBossVictory()
                            }
                            .buttonStyle(KingdomGoldButtonStyle())
                            .disabled(isSettlingVictory)
                            Button("Exit") {
                                vm.endWorkoutLiveActivity()
                                onExit(vm.repCount)
                            }
                            .buttonStyle(RPGSecondaryButtonStyle(accentColor: Theme.danger, biome: .tavernMoss))
                        }
                        .padding(24)
                        .royalCard(cornerRadius: 20, padding: 0, accentColor: Theme.warning)
                        .padding(.horizontal, 24)
                        .readableContainer(maxWidth: 440)
                    } else {
                        VStack(spacing: 16) {
                            if isSettlingVictory {
                                ProgressView()
                                    .tint(Theme.kingdomGoldBright)
                                    .scaleEffect(1.3)
                            } else {
                                Image(systemName: "trophy.fill")
                                    .font(.system(size: 56, weight: .bold))
                                    .foregroundStyle(Theme.kingdomGoldBright)
                            }
                            Text("VICTORY!")
                                .font(.system(size: 34, weight: .black, design: .monospaced))
                                .foregroundStyle(.white)
                        }
                    }
                }
            }
            .frame(width: fullWidth, height: fullHeight)
            .ignoresSafeArea()
        }
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
            vfxFeed.warmUp(for: characterClass, extra: [ORFXEffectCode.forBossElement(boss.element)])
            vm.cameraManager.checkPermission()
            FitRPGAudioEngine.shared.playBossVoice(bossId: boss.id, imageName: boss.imageName, cue: .intro)
        }
        .task(id: hasLockedPlayerOnce) {
            guard hasLockedPlayerOnce else { return }
            if isWorldBoss {
                // World Boss raids run a crisp 60-second timed strike window and auto-submit on finish.
                while !Task.isCancelled && !bossDefeated && !playerDefeated && worldBossSecondsRemaining > 0 {
                    try? await Task.sleep(for: .seconds(1))
                    guard !Task.isCancelled && !bossDefeated && !playerDefeated else { break }
                    guard !isRaidCombatPaused else { continue }
                    worldBossSecondsRemaining = max(0, worldBossSecondsRemaining - 1)
                }
                if !Task.isCancelled && !bossDefeated && !playerDefeated && worldBossSecondsRemaining == 0 {
                    showFleeConfirm = false
                    vm.isRepRegistrationPaused = true
                    vm.endWorkoutLiveActivity()
                    if vm.repCount == 0 {
                        onComplete(BossRaidResult(
                            victory: false,
                            repsCompleted: 0,
                            damageDealt: 0,
                            bossMaxHP: boss.maxHP,
                            xpEarned: 0,
                            goldEarned: 0
                        ))
                    } else {
                        bossDefeated = true
                        triggerVictory()
                    }
                }
                return
            }
            let leadTime: TimeInterval = 0.92
            let waitBeforeTelegraph = max(0.6, boss.attackInterval - leadTime)
            while !Task.isCancelled && !bossDefeated && !playerDefeated {
                var waited: TimeInterval = 0
                while waited < waitBeforeTelegraph && !Task.isCancelled && !bossDefeated && !playerDefeated {
                    try? await Task.sleep(for: .milliseconds(200))
                    if !isRaidCombatPaused {
                        waited += 0.2
                    }
                }
                guard !Task.isCancelled && !bossDefeated && !playerDefeated else { break }
                if isRaidCombatPaused { continue }
                withAnimation(reduceMotion ? nil : Theme.Motion.snappy) {
                    bossAttackTelegraph = true
                }
                FitRPGAudioEngine.shared.playBossVoice(bossId: boss.id, imageName: boss.imageName, cue: .telegraph)
                var telegraphElapsed: TimeInterval = 0
                while telegraphElapsed < leadTime && !Task.isCancelled && !bossDefeated && !playerDefeated {
                    try? await Task.sleep(for: .milliseconds(100))
                    if isRaidCombatPaused {
                        bossAttackTelegraph = false
                        break
                    }
                    telegraphElapsed += 0.1
                }
                guard !Task.isCancelled && !bossDefeated && !playerDefeated else { break }
                if isRaidCombatPaused { continue }
                bossAttackTelegraph = false
                performBossStrike()
            }
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            bossAttackTimer?.invalidate()
            bossAttackTimer = nil
            vm.cameraManager.stopSession()
            vm.endWorkoutLiveActivity()
            ORFXAssetStore.shared.clearTransientCaches()
        }
        .onChange(of: vm.isPersonDetected) { _, detected in
            if detected {
                hasLockedPlayerOnce = true
            }
        }
        .onChange(of: vm.bossCurrentHP) { _, hp in
            if !isWorldBoss, !didPlayEnrageRoar, hp > 0,
               Double(hp) / Double(max(1, boss.maxHP)) <= 0.40 {
                didPlayEnrageRoar = true
                FitRPGAudioEngine.shared.playBossVoice(bossId: boss.id, imageName: boss.imageName, cue: .enrage)
            }
            if hp <= 0 && !bossDefeated && !playerDefeated {
                showFleeConfirm = false
                vm.isRepRegistrationPaused = true
                bossDefeated = true
                bossAttackTimer?.invalidate()
                triggerVictory()
            }
        }
        .onChange(of: playerHP) { _, hp in
            if hp <= 0 && !playerDefeated && !bossDefeated {
                showFleeConfirm = false
                vm.isRepRegistrationPaused = true
                playerDefeated = true
                bossAttackTimer?.invalidate()
                triggerDefeat()
            }
        }
        .onChange(of: vm.repCount) { _, newCount in
            if newCount > lastRepCount {
                lastRepCount = newCount
                hasLockedPlayerOnce = true
                bossHitTrigger += 1
                spawnHitNumber()
                let isCrit = (newCount % 5) == 0 || vm.activeCombo >= 1.5
                vfxFeed.firePlayerAttack(characterClass: characterClass, isCritical: isCrit, seed: newCount)
                if isCrit {
                    FitRPGAudioEngine.shared.play(.combatCritLayer, volumeMultiplier: 0.85)
                }
                if !isWorldBoss && characterClass == boss.weaknessClass && (isCrit || (newCount % 2 == 0)) {
                    FitRPGAudioEngine.shared.play(.combatWeaknessCrack, volumeMultiplier: 0.85)
                }
                let comboTier = vm.activeCombo >= 2.0 ? 2 : (vm.activeCombo >= 1.5 ? 1 : 0)
                if comboTier > lastComboTier {
                    FitRPGAudioEngine.shared.play(.combatComboUp)
                }
                lastComboTier = comboTier
            }
        }
        .sensoryFeedback(.increase, trigger: vm.repCount)
        .confirmationDialog(
            LocalizedStringKey(isWorldBoss ? "Finish World Boss Strike?" : "Flee Boss Raid?"),
            isPresented: $showFleeConfirm,
            titleVisibility: .visible
        ) {
            Button(
                LocalizedStringKey(isWorldBoss ? "Finish & Log Damage" : "Retreat"),
                role: isWorldBoss ? nil : .destructive
            ) {
                vm.isRepRegistrationPaused = true
                bossAttackTimer?.invalidate()
                vm.cameraManager.stopSession()
                vm.endWorkoutLiveActivity()
                recordSessionRepsIfNeeded(syncStatsLocally: true)
                onExit(vm.repCount)
            }
            Button("Keep Fighting", role: .cancel) {}
        } message: {
            Text(LocalizedStringKey(isWorldBoss ? "Your reps so far will be logged against the World Boss." : "Leaving now ends this raid challenge."))
        }
    }

    @ViewBuilder
    private func hammeredGoldDivider(isLandscape: Bool) -> some View {
        Rectangle()
            .fill(
                LinearGradient(
                    colors: [Theme.kingdomBronze, Theme.kingdomGoldBright, Theme.kingdomBronze],
                    startPoint: isLandscape ? .top : .leading,
                    endPoint: isLandscape ? .bottom : .trailing
                )
            )
            .frame(width: isLandscape ? 3 : nil, height: isLandscape ? nil : 3)
    }

    @ViewBuilder
    private func bossArenaHalf(geo: GeometryProxy, safeInsets: EdgeInsets, isLandscape: Bool) -> some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color.black,
                    boss.element.color.opacity(0.14),
                    Color(red: 0.07, green: 0.05, blue: 0.08)
                ],
                startPoint: .top,
                endPoint: .bottom
            )

            RadialGradient(
                colors: [boss.element.color.opacity(0.32), Color.clear],
                center: UnitPoint(x: 0.5, y: 0.0),
                startRadius: 0,
                endRadius: 280
            )

            if bossAttackFlash {
                boss.element.color.opacity(0.22)
                    .allowsHitTesting(false)
                    .transition(.opacity)
            }

            VStack(spacing: 0) {
                HStack {
                    Button(action: { showFleeConfirm = true }) {
                        Image(systemName: "arrow.left")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 44, height: 44)
                            .background(.black.opacity(0.58))
                            .clipShape(Circle())
                            .overlay(Circle().stroke(Theme.kingdomGold.opacity(0.42), lineWidth: 1))
                    }
                    .buttonStyle(TactileButtonStyle())
                    .accessibilityLabel("Retreat from raid")

                    Spacer(minLength: 6)

                    VStack(spacing: 2) {
                        HStack(spacing: 5) {
                            Image(systemName: boss.element.icon)
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(boss.element.color)
                            Text(LocalizedStringKey(boss.element.rawValue))
                        .textCase(.uppercase)
                                .font(.system(size: 10, weight: .black, design: .monospaced))
                                .foregroundStyle(boss.element.color)
                                .tracking(1.1)
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                        }
                        if isWorldBoss {
                            Text("\(worldBossSecondsRemaining)s")
                                .font(.system(size: 20, weight: .black, design: .monospaced))
                                .foregroundStyle(worldBossSecondsRemaining <= 10 ? Theme.danger : Theme.kingdomGoldBright)
                                .monospacedDigit()
                        } else {
                            Text("BOSS RAID")
                                .font(.system(size: 10, weight: .black, design: .monospaced))
                                .foregroundStyle(.white.opacity(0.78))
                                .tracking(1.2)
                                .lineLimit(1)
                                .minimumScaleFactor(0.72)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(.black.opacity(0.62))
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(boss.element.color.opacity(0.4), lineWidth: 1))

                    Spacer(minLength: 6)

                    HStack(spacing: 5) {
                        Image(systemName: "flame.fill")
                            .font(.system(size: 10))
                            .foregroundStyle(characterClass.themeColor)
                        Text(LocalizedStringKey(characterClass.primaryExercise))
                            .textCase(.uppercase)
                            .font(.system(size: 10, weight: .black, design: .monospaced))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.72)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(.black.opacity(0.55))
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(characterClass.themeColor.opacity(0.35), lineWidth: 1))
                }
                .padding(.leading, max(safeInsets.leading + 8, 16))
                .padding(.trailing, 16)
                .padding(.top, max(safeInsets.top + 8, 18))

                Spacer(minLength: 2)

                let isRu = AppLanguageManager.shared.selectedOption.languageCode == "ru"
                let weakLabel = isRu ? "СЛАБ" : "WEAK"
                let weakExercise = AppLanguageManager.shared.localized(boss.weaknessClass.primaryExercise)
                let stageHeight = min(geo.size.height, geo.size.width) * (isLandscape ? 0.42 : 0.48)
                BossBattleStageView(
                    bossImageName: boss.imageName,
                    bossName: boss.name,
                    bossSubtitle: boss.title,
                    elementColor: boss.displayColor,
                    currentHP: vm.bossCurrentHP,
                    maxHP: max(1, vm.bossMaxHP),
                    attackClass: characterClass,
                    hitTrigger: bossHitTrigger,
                    lastDamageDealt: lastHitDamage,
                    lastHitWasCrit: lastHitWasCrit,
                    lastCombo: vm.activeCombo,
                    isWeaknessHit: !isWorldBoss && characterClass == boss.weaknessClass,
                    bossAttackTelegraph: bossAttackTelegraph,
                    bossAttackTrigger: bossAttackTrigger,
                    passiveBadgeText: isWorldBoss ? "GLOBAL TITAN · \(boss.effectName)" : "\(boss.effectName) · \(weakLabel): \(weakExercise)",
                    bossHeight: max(145, min(204, stageHeight))
                )

                Spacer(minLength: 4)

                VStack(spacing: 5) {
                    HStack(spacing: 8) {
                        Text(LocalizedStringKey(boss.name))
                            .textCase(.uppercase)
                            .font(.system(size: 14, weight: .black, design: .monospaced))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                        if let badge = vm.floatingComboBadge {
                            Text(badge)
                                .font(.system(size: 11, weight: .black, design: .monospaced))
                                .foregroundStyle(Theme.kingdomGoldBright)
                        }
                    }

                    VStack(spacing: 4) {
                        HStack {
                            Text("BOSS HP")
                                .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                                .foregroundStyle(vm.hpBarBurn ? Theme.kingdomGoldBright : boss.displayColor)
                            Spacer()
                            Text("\(vm.bossCurrentHP) / \(vm.bossMaxHP)")
                                .font(.system(size: 11, weight: .black, design: .monospaced))
                                .foregroundStyle(.white)
                                .monospacedDigit()
                        }

                        KineticBossHPBar(
                            currentHP: vm.bossCurrentHP,
                            maxHP: max(1, vm.bossMaxHP),
                            accentColor: vm.hpBarBurn ? Theme.danger : boss.displayColor,
                            height: 9
                        )
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .tavernCard(cornerRadius: 11, padding: 0, accentColor: boss.displayColor, showMoss: false)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, isLandscape ? max(safeInsets.bottom + 10, 14) : 10)
            }
        }
    }

    @ViewBuilder
    private func cameraArenaHalf(geo: GeometryProxy, safeInsets: EdgeInsets, isLandscape: Bool) -> some View {
        ZStack(alignment: .bottom) {
            RPGTacticalCameraSurface(
                cameraManager: vm.cameraManager,
                characterClass: characterClass,
                rawJoints: vm.rawJoints,
                isPersonDetected: vm.isPersonDetected,
                isCorrectForm: vm.isCorrectForm,
                repCount: vm.repCount,
                movementAmplitude: vm.repAmplitude,
                comboMultiplier: vm.activeCombo,
                showReticle: false,
                showReticleStatusPill: false,
                isSessionPausedForOverlay: bossDefeated || playerDefeated
            )

            if playerDamageFlash {
                Color.red.opacity(0.32)
                    .allowsHitTesting(false)
                    .transition(.opacity)
            }

            VStack(spacing: 0) {
                HStack(spacing: 6) {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(characterClass.themeColor)
                    Text(AppLanguageManager.shared.localizedFormat("%@ = ATTACK", AppLanguageManager.shared.localized(characterClass.primaryExercise).uppercased()))
                        .font(.system(size: 11, weight: .black, design: .monospaced))
                        .tracking(0.6)
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(.ultraThinMaterial.opacity(0.85))
                .background(Color.black.opacity(0.45))
                .clipShape(Capsule())
                .overlay(Capsule().stroke(characterClass.themeColor.opacity(0.55), lineWidth: 1))
                .shadow(color: .black.opacity(0.45), radius: 8, y: 3)
                .padding(.horizontal, 68)
                .padding(.top, 14)

                Spacer()

                HStack(alignment: .lastTextBaseline, spacing: 6) {
                    Text("\(vm.repCount)")
                        .font(.system(size: 68, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                        .monospacedDigit()
                        .shadow(color: .black.opacity(0.85), radius: 10, y: 3)
                        .contentTransition(.numericText())
                    Text("REPS")
                        .font(.system(size: 15, weight: .black, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.88))
                        .shadow(color: .black.opacity(0.85), radius: 6, y: 2)
                }
                .overlay(alignment: .top) {
                    if showDamageFlash {
                        Text(damageFlashText)
                            .font(.system(size: 24, weight: .black, design: .monospaced))
                            .foregroundStyle(Theme.danger)
                            .shadow(color: .black, radius: 4)
                            .offset(y: -34)
                            .allowsHitTesting(false)
                            .transition(.opacity)
                    }
                }

                Spacer()

                VStack(spacing: 5) {
                    HStack {
                        Text("YOUR HP")
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundStyle(playerHPFraction < 0.25 ? Theme.danger : .white.opacity(0.88))
                        Spacer()
                        Text("\(max(0, playerHP)) / \(playerMaxHP)")
                            .font(.system(size: 13, weight: .black, design: .monospaced))
                            .foregroundStyle(.white)
                            .monospacedDigit()
                    }

                    CombatHealthBarView(
                        currentHP: max(0, playerHP),
                        maxHP: max(1, playerMaxHP),
                        colors: playerHPFraction < 0.25
                            ? [Theme.danger, Theme.warning]
                            : [characterClass.themeColor, Theme.mossBright],
                        height: 11,
                        showCriticalPulse: playerHPFraction < 0.25
                    )
                }
                .padding(.leading, 16)
                .padding(.trailing, max(safeInsets.trailing + 8, 16))
                .padding(.top, 14)
                .padding(.bottom, max(safeInsets.bottom + 8, 16))
                .background(
                    LinearGradient(
                        colors: [.clear, Color.black.opacity(0.88)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
            }
            .allowsHitTesting(false)
        }
    }

    private func spawnHitNumber() {
        let char = FirebaseService.shared.currentCharacter
        let power = char?.combatPower ?? 100
        let starBonuses = char?.constellationBonuses ?? .zero
        let starMult = 1.0 + starBonuses.damageBonus + starBonuses.bossDamageBonus
        let actualDmg: Int
        if isWorldBoss {
            // Mirrors server `attackWorldBoss` per-rep formula
            actualDmg = max(1, Int(Double(max(1, Int(Double(power) * 0.15))) * starMult))
        } else {
            let clanDmgMult = FirebaseService.shared.userClan?.damageMultiplier ?? 1.0
            let weaknessMult = (characterClass == boss.weaknessClass) ? 1.25 : 1.0
            let baseDmg = max(10, Int(Double(power) * 0.18 * clanDmgMult * starMult * weaknessMult))
            actualDmg = max(1, Int(Double(baseDmg) * vm.activeCombo))
        }
        let isCrit = !isWorldBoss && ((vm.repCount % 5) == 0 || vm.activeCombo >= 1.5)
        lastHitDamage = actualDmg
        lastHitWasCrit = isCrit
    }

    private func startBossAttackTimer() {}

    private func performBossStrike() {
        guard !bossDefeated && !playerDefeated && hasLockedPlayerOnce else { return }
        let char = FirebaseService.shared.currentCharacter
        let defenseReduction = (char?.totalDefense ?? 0) / 10
        let starDR = char?.constellationBonuses.damageReduction ?? 0
        let raw = boss.attackPower + Int.random(in: -2...4)
        let afterDefense = Double(max(3, raw - defenseReduction))
        let dmg = max(2, Int((afterDefense * (1.0 - starDR)).rounded()))
        playerHP = max(0, playerHP - dmg)
        bossAttackTrigger += 1
        HapticManager.heavy()
        FitRPGAudioEngine.shared.play(.combatPlayerHit)
        if Double(playerHP) / Double(max(1, playerMaxHP)) < 0.25 {
            FitRPGAudioEngine.shared.play(.combatLowHPPulse)
        }
        vfxFeed.fireBossAttack(element: boss.element)

        withAnimation(.easeOut(duration: 0.15)) {
            playerDamageFlash = true
            bossAttackFlash = true
            damageFlashText = "-\(dmg)"
            showDamageFlash = true
        }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(650))
            withAnimation {
                playerDamageFlash = false
                bossAttackFlash = false
            }
            try? await Task.sleep(for: .milliseconds(450))
            withAnimation {
                showDamageFlash = false
            }
        }
    }

    private func recordSessionRepsIfNeeded(syncStatsLocally: Bool) {
        guard !isWorldBoss, !hasRecordedSessionReps, vm.repCount > 0 else { return }
        hasRecordedSessionReps = true
        let reps = min(vm.repCount, 200)
        if syncStatsLocally {
            let exerciseClass = characterClass
            Task {
                await FirebaseService.shared.logExerciseReps(exercise: exerciseClass, reps: reps)
            }
        }
        DailyQuestProgressStore.recordExercise(for: characterClass, amount: reps)
        if FirebaseService.shared.currentCharacter?.clanId != nil {
            FirebaseService.shared.addClanReps(reps)
        }
    }

    private func triggerVictory() {
        vm.endWorkoutLiveActivity()
        let damageDealt = max(0, boss.maxHP - max(0, vm.bossCurrentHP))
        HapticManager.success()
        FitRPGAudioEngine.shared.playBossVoice(bossId: boss.id, imageName: boss.imageName, cue: .death)

        if isWorldBoss {
            onComplete(BossRaidResult(
                victory: true,
                repsCompleted: vm.repCount,
                damageDealt: damageDealt,
                bossMaxHP: boss.maxHP,
                xpEarned: 0,
                goldEarned: 0
            ))
            return
        }

        // Server `resolvePvEBattle` atomically increments `stats.total*` and class reps;
        // only record daily quests & guild reps locally to avoid double-counting.
        recordSessionRepsIfNeeded(syncStatsLocally: false)
        settleBossVictory()
    }

    private func settleBossVictory() {
        guard !isSettlingVictory else { return }
        let damageDealt = max(0, boss.maxHP - max(0, vm.bossCurrentHP))
        isSettlingVictory = true
        settlementFailedMessage = nil

        // Server-authoritative PvE boss settlement via resolvePvEBattle CF
        FirebaseService.shared.resolvePvEBattle(
            won: true,
            bossId: boss.id,
            sessionId: sessionId,
            reps: vm.repCount,
            exerciseClass: characterClass
        ) { result in
            isSettlingVictory = false
            if result.success {
                TrackingManager.shared.track(.pveBattleCompleted(mode: "solo_raid", bossId: boss.id, won: true))
                if result.gold > 0 {
                    DailyQuestProgressStore.record(.goldEarned, amount: result.gold)
                }
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(600))
                    AppReviewManager.shared.recordPositiveMilestone()
                    onComplete(BossRaidResult(
                        victory: true,
                        repsCompleted: vm.repCount,
                        damageDealt: damageDealt,
                        bossMaxHP: boss.maxHP,
                        xpEarned: result.xp,
                        goldEarned: result.gold,
                        droppedItemId: result.droppedItemId
                    ))
                }
            } else {
                TrackingManager.shared.track(.errorOccurred(errorType: "resolvePvEBattle", screen: "BossRaidView"))
                HapticManager.warning()
                settlementFailedMessage = FirebaseService.shared.lastActionError
                    ?? AppLanguageManager.shared.localized("Couldn't save boss raid rewards. Check your connection and retry.")
            }
        }
    }

    private func triggerDefeat() {
        vm.endWorkoutLiveActivity()
        let damageDealt = max(0, boss.maxHP - max(0, vm.bossCurrentHP))
        HapticManager.warning()
        FitRPGAudioEngine.shared.play(.combatDefeatToll)

        recordSessionRepsIfNeeded(syncStatsLocally: true)
        if !isWorldBoss {
            TrackingManager.shared.track(.pveBattleCompleted(mode: "solo_raid", bossId: boss.id, won: false))
        }

        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(900))
            onComplete(BossRaidResult(
                victory: false,
                repsCompleted: vm.repCount,
                damageDealt: damageDealt,
                bossMaxHP: boss.maxHP,
                xpEarned: 0,
                goldEarned: 0
            ))
        }
    }
}

// ─────────────────────────────────────────────────────────────────────────────
// MARK: - Boss Raid Result Screen
// ─────────────────────────────────────────────────────────────────────────────

struct BossRaidResultScreen: View {
    let result: BossRaidResult
    let boss: RaidBoss
    let characterClass: CharacterClass
    var isWorldBoss: Bool = false
    let onPlayAgain: () -> Void
    let onExit: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appear = false
    @State private var sharePayload: RPGShareCardPayload? = nil
    @State private var showLootChestModal: Bool = false
    @State private var didShowChestOnce: Bool = false

    var body: some View {
        ZStack {
            AnimatedBackgroundView(backgroundType: .arena, isAnimated: false)
                .ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 22) {
                    VStack(spacing: 8) {
                        if isWorldBoss {
                            Text(LocalizedStringKey(result.repsCompleted > 0 ? "STRIKE RECORDED!" : "RAID ENDED"))
                                .font(.system(size: 28, weight: .black, design: .monospaced))
                                .foregroundStyle(result.repsCompleted > 0 ? Theme.kingdomGoldBright : Theme.warning)

                            Text(LocalizedStringKey(result.repsCompleted > 0 ? "YOUR DAMAGE WAS LOGGED ON THE GLOBAL LEADERBOARD" : "COMPLETE REPS TO STRIKE THE WORLD TITAN"))
                                .font(.system(size: 12, design: .monospaced))
                                .foregroundStyle(Theme.textSecondary)
                                .multilineTextAlignment(.center)
                        } else {
                            Text(LocalizedStringKey(result.victory ? "BOSS DEFEATED!" : "DEFEATED!"))
                                .font(.system(size: 28, weight: .black, design: .monospaced))
                                .foregroundStyle(result.victory ? Theme.kingdomGoldBright : Theme.danger)

                            let localizedBoss = AppLanguageManager.shared.localized(boss.name).uppercased()
                            Text(result.victory
                                 ? AppLanguageManager.shared.localizedFormat("%@ HAS FALLEN", localizedBoss)
                                 : AppLanguageManager.shared.localizedFormat("YOU WERE SLAIN BY %@", localizedBoss))
                                .font(.system(size: 12, design: .monospaced))
                                .foregroundStyle(Theme.textSecondary)
                                .multilineTextAlignment(.center)
                        }
                    }
                    .padding(.top, 26)
                    .opacity(appear ? 1 : 0)

                    Image(boss.imageName)
                        .resizable()
                        .scaledToFit()
                        .frame(height: 150)
                        .saturation(result.victory && !isWorldBoss ? 0.35 : 1.0)
                        .opacity(result.victory && !isWorldBoss ? 0.7 : 1.0)

                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                        ResultStatCard(title: "REPS DONE", value: "\(result.repsCompleted)", icon: "bolt.fill", color: characterClass.themeColor)
                        ResultStatCard(title: "DAMAGE DEALT", value: "\(result.damageDealt)", icon: "flame.fill", color: boss.element.color)
                        if isWorldBoss {
                            if result.xpEarned > 0 || result.goldEarned > 0 {
                                ResultStatCard(title: "XP EARNED", value: "+\(result.xpEarned)", icon: "star.fill", color: Theme.success)
                                ResultStatCard(title: "GOLD EARNED", value: "+\(result.goldEarned)", icon: Theme.goldCoinIcon, color: Theme.kingdomGoldBright)
                            } else {
                                ResultStatCard(title: "REWARDS", value: AppLanguageManager.shared.localized("ON KILL"), icon: "crown.fill", color: Theme.kingdomGoldBright)
                                ResultStatCard(title: "BOSS HP", value: "\(max(0, result.bossMaxHP - result.damageDealt))", icon: "heart.fill", color: Theme.danger)
                            }
                        } else if result.victory {
                            ResultStatCard(title: "XP EARNED", value: "+\(result.xpEarned)", icon: "star.fill", color: Theme.success)
                            ResultStatCard(title: "GOLD EARNED", value: "+\(result.goldEarned)", icon: Theme.goldCoinIcon, color: Theme.kingdomGoldBright)
                        } else {
                            let pct = result.bossMaxHP > 0 ? Int(Double(result.damageDealt) / Double(result.bossMaxHP) * 100) : 0
                            ResultStatCard(title: "BOSS HP LEFT", value: "\(max(0, result.bossMaxHP - result.damageDealt))", icon: "heart.fill", color: Theme.danger)
                            ResultStatCard(title: "DAMAGE %", value: "\(pct)%", icon: "chart.bar.fill", color: Theme.kingdomGold)
                        }
                    }

                    if let dropId = result.droppedItemId, let item = EquipmentItem.findItem(by: dropId) {
                        Button {
                            HapticManager.light()
                            withAnimation(reduceMotion ? nil : Theme.Motion.snappy) {
                                showLootChestModal = true
                            }
                        } label: {
                            HStack(spacing: 12) {
                                ItemIconView(item: item, fallbackIcon: item.getIconName())
                                    .frame(width: 48, height: 48)
                                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .stroke(item.rarity.color.opacity(0.45), lineWidth: 1)
                                    )
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("LOOT DROPPED!")
                                        .font(.system(size: 10, weight: .black, design: .monospaced))
                                        .foregroundStyle(Theme.kingdomGoldBright)
                                    Text(LocalizedStringKey(item.name))
                                        .font(.system(.subheadline, design: .rounded).weight(.bold))
                                        .foregroundStyle(Theme.textPrimary)
                                    Text("\(AppLanguageManager.shared.localized(item.rarity.rawValue)) · +\(item.combatPowerBonus) PWR")
                                        .font(.system(size: 11, design: .monospaced))
                                        .foregroundStyle(item.rarity.color)
                                }
                                Spacer()
                                Image(BossLootChestSpec.chestAssetName(rarity: item.rarity, stage: .closed))
                                    .interpolation(.none)
                                    .resizable()
                                    .scaledToFit()
                                    .frame(width: 34, height: 34)
                            }
                            .royalCard(cornerRadius: 16, padding: 14, accentColor: item.rarity.color)
                        }
                        .buttonStyle(TactileButtonStyle())
                    }

                    VStack(spacing: 12) {
                        Button(action: {
                            let char = FirebaseService.shared.currentCharacter
                            let localizedClass = AppLanguageManager.shared.localized(characterClass.rawValue)
                            let localizedExercise = AppLanguageManager.shared.localized(characterClass.primaryExercise)
                            sharePayload = RPGShareCardPayload(
                                headline: result.victory ? "BOSS SLAYER" : "RAID LOG",
                                subtitle: "\(AppLanguageManager.shared.localized(boss.name)) · \(localizedClass)",
                                heroName: char?.username ?? "Hero",
                                heroClass: characterClass,
                                level: char?.level ?? 1,
                                metricValue: "\(result.damageDealt)",
                                metricLabel: "BOSS DAMAGE DEALT",
                                funComparison: AppLanguageManager.shared.localizedFormat(
                                    "%d %@ unleashed in battle",
                                    result.repsCompleted,
                                    localizedExercise
                                ),
                                xpGained: result.xpEarned,
                                goldGained: result.goldEarned,
                                streakDays: char?.unwrappedStreak ?? 1
                            )
                        }) {
                            HStack(spacing: 8) {
                                Image(systemName: "square.and.arrow.up")
                                Text("SHARE RAID REPORT")
                            }
                        }
                        .buttonStyle(RPGSecondaryButtonStyle(accentColor: Theme.kingdomGoldBright, biome: .royalKingdom))

                        if !isWorldBoss {
                            Button(action: onPlayAgain) {
                                HStack(spacing: 8) {
                                    Image(systemName: "arrow.clockwise")
                                    Text("TRY AGAIN")
                                }
                            }
                            .buttonStyle(KingdomGoldButtonStyle())
                        }

                        Button(LocalizedStringKey(isWorldBoss ? "BACK TO WORLD BOSS" : "BACK TO ARENA"), action: onExit)
                            .buttonStyle(RPGSecondaryButtonStyle(accentColor: Theme.textSecondary, biome: .tavernMoss))
                    }
                    .padding(.bottom, 32)
                }
                .padding(.horizontal, 20)
                .readableContainer(maxWidth: 520)
            }

            if showLootChestModal {
                let dropItem = result.droppedItemId.flatMap { EquipmentItem.findItem(by: $0) }
                BossLootChestOverlay(
                    bossName: boss.name,
                    xpEarned: result.xpEarned,
                    goldEarned: result.goldEarned,
                    droppedItem: dropItem,
                    onEquip: { item in
                        FirebaseService.shared.equipItem(itemId: item.id, slot: item.slot)
                    },
                    onDismiss: {
                        withAnimation(reduceMotion ? nil : Theme.Motion.easeOut) {
                            showLootChestModal = false
                        }
                    }
                )
                .transition(.opacity)
                .zIndex(200)
            }
        }
        .task {
            withAnimation(reduceMotion ? nil : Theme.Motion.snappy) { appear = true }
            if result.victory && (!isWorldBoss || result.repsCompleted > 0) {
                FitRPGAudioEngine.shared.play(.victoryFanfare)
            }
            let shouldAutoShowChest = (!isWorldBoss && result.victory)
                || result.droppedItemId != nil
                || (isWorldBoss && (result.xpEarned > 0 || result.goldEarned > 0))
            if !didShowChestOnce && shouldAutoShowChest {
                didShowChestOnce = true
                try? await Task.sleep(for: .milliseconds(420))
                if !Task.isCancelled {
                    withAnimation(reduceMotion ? nil : Theme.Motion.snappy) {
                        showLootChestModal = true
                    }
                }
            }
        }
        .sheet(item: $sharePayload) { payload in
            RPGShareReceiptSheet(payload: payload)
        }
    }
}

// ─────────────────────────────────────────────────────────────────────────────
// MARK: - Result Stat Card
// ─────────────────────────────────────────────────────────────────────────────

struct ResultStatCard: View {
    let title: String
    let value: String
    let icon: String
    let color: Color

    var body: some View {
        VStack(spacing: 8) {
            ZStack {
                Circle()
                    .fill(color.opacity(0.16))
                    .frame(width: 40, height: 40)
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(color)
            }

            Text(value)
                .font(.system(size: 20, weight: .black, design: .monospaced))
                .foregroundStyle(.white)
                .monospacedDigit()

            Text(LocalizedStringKey(title))
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .foregroundStyle(Theme.textSecondary)
                .tracking(0.8)
        }
        .frame(maxWidth: .infinity)
        .tavernCard(cornerRadius: 16, padding: 14, accentColor: color, showMoss: false)
    }
}
