import Foundation
import SwiftUI

enum BossDifficulty: String, Codable, CaseIterable {
    case easy = "Easy"
    case normal = "Normal"
    case hard = "Hard"
    case epic = "Epic"
}

struct BossSkill: Codable, Identifiable {
    var id = UUID().uuidString
    var name: String
    var damageMultiplier: Double
    var cooldown: TimeInterval
    var isUnblockable: Bool
    var lastUsedAt: Date?
}

struct Boss: Codable, Identifiable {
    var id: String
    var name: String
    var description: String
    var difficulty: BossDifficulty
    var maxHealth: Int
    var currentHealth: Int
    var attackPower: Int
    var avatarName: String
    var isGlobalWorldBoss: Bool = false

    // Time in seconds between boss attacks
    var attackInterval: TimeInterval
    var skills: [BossSkill] = []

    // Loot
    var xpReward: Int
    var goldReward: Int
    var lootDropChance: Double // 0.0 to 1.0
    var possibleLootRarity: [ItemRarity]
}

struct WorldBoss: Codable, Identifiable {
    var id: String
    var bossTemplateId: String
    var maxHealth: Int
    var currentHealth: Int
    var isActive: Bool
    var startedAt: Date
    var topAttackers: [String: Int] // Dictionary of userId: damage dealt
}

// MARK: - 18 Colossal Weekly World Bosses Roster (Weekly Global Rotation + Bestiary Dossier)

struct WorldBossEntry: Identifiable, Hashable {
    let id: String
    let weekSlot: Int
    let name: String
    let title: String
    let avatarName: String
    let accentHex: String
    let secondaryHex: String
    let colossalHP: Int
    let raidDamage: Int
    let tierLabel: String
    let weaknessClass: CharacterClass // Strictly from our real tracked catalog (Squats, Push-ups, Pull-ups, Dips)
    let signatureAbility: String
    let abilityEffectEN: String
    let abilityEffectRU: String
    let loreEN: String
    let loreRU: String
    let tauntsEN: [String]
    let tauntsRU: [String]
    let xpReward: Int
    let goldReward: Int

    var accentColor: Color { Color(hex: accentHex) }
    var secondaryColor: Color { Color(hex: secondaryHex) }

    func localizedLore(isRussian: Bool) -> String { isRussian ? loreRU : loreEN }
    func localizedEffect(isRussian: Bool) -> String { isRussian ? abilityEffectRU : abilityEffectEN }
    func randomTaunt(isRussian: Bool, seed: Int) -> String {
        let pool = isRussian ? tauntsRU : tauntsEN
        guard !pool.isEmpty else { return isRussian ? "Я скоро приду за вами..." : "I am coming for you soon..." }
        return pool[abs(seed) % pool.count]
    }

    var formattedHP: String {
        if colossalHP >= 1_000_000 {
            let m = Double(colossalHP) / 1_000_000.0
            return m.truncatingRemainder(dividingBy: 1) == 0 ? "\(Int(m)),000,000" : String(format: "%.2fM", m)
        }
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.groupingSeparator = ","
        return formatter.string(from: NSNumber(value: colossalHP)) ?? "\(colossalHP)"
    }

    var formattedDamage: String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.groupingSeparator = ","
        return formatter.string(from: NSNumber(value: raidDamage)) ?? "\(raidDamage)"
    }

    func toBossTemplate() -> Boss {
        Boss(
            id: id,
            name: name,
            description: loreEN,
            difficulty: .epic,
            maxHealth: colossalHP,
            currentHealth: colossalHP,
            attackPower: max(60, raidDamage / 30),
            avatarName: avatarName,
            isGlobalWorldBoss: true,
            attackInterval: 3.0,
            skills: [
                BossSkill(name: signatureAbility, damageMultiplier: 2.5, cooldown: 18.0, isUnblockable: true)
            ],
            xpReward: min(xpReward, FitRPGEconomyCaps.pveXP),
            goldReward: min(goldReward, FitRPGEconomyCaps.pveGold),
            lootDropChance: 0.35,
            possibleLootRarity: [.epic, .legendary]
        )
    }
}

enum WorldBossCatalog {
    static let all: [WorldBossEntry] = [
        WorldBossEntry(
            id: "boss_dragon",
            weekSlot: 1,
            name: "Ignis Rex, The Sun-Drinker",
            title: "WEEK 1 · ANCIENT CALAMITY WYRM",
            avatarName: "boss_ancient_dragon",
            accentHex: "F97316",
            secondaryHex: "DC2626",
            colossalHP: 1_800_000,
            raidDamage: 4_200,
            tierLabel: "MYTHIC TITAN",
            weaknessClass: .archer,
            signatureAbility: "Solar Cataclysm",
            abilityEffectEN: "Scorches the entire realm in molten dragonfire, doubling burn ticks below 40% HP.",
            abilityEffectRU: "Испепеляет арену древним пламенем, удваивая урон от ожога ниже 40% HP.",
            loreEN: "An elder wyrm whose wings once blotted out the citadel sun for forty days. Only relentless leg-drive breaks its armored stance.",
            loreRU: "Древний змей, чьи крылья однажды затмили солнце цитадели на сорок дней. Только стальные приседания пробивают его чешую.",
            tauntsEN: ["I am coming for your guild soon...", "Train harder. Next week turns to ash.", "Your shields will melt in seven days."],
            tauntsRU: ["Я скоро приду за вами...", "Тренируйтесь сильнее — на следующей неделе всё станет пеплом.", "Ваши щиты расплавятся через 7 дней."],
            xpReward: 12_000,
            goldReward: 4_500
        ),
        WorldBossEntry(
            id: "wb_malakor_crimson",
            weekSlot: 2,
            name: "Lord Malakor, Blood Sovereign",
            title: "WEEK 2 · CRIMSON OVERLORD",
            avatarName: "boss_crimson_vampire",
            accentHex: "E11D48",
            secondaryHex: "881337",
            colossalHP: 2_150_000,
            raidDamage: 5_100,
            tierLabel: "APEX SOVEREIGN",
            weaknessClass: .healer,
            signatureAbility: "Crimson Eclipse",
            abilityEffectEN: "Drains vitality from hesitant raiders and regenerates 3% shield when combo drops.",
            abilityEffectRU: "Высасывает жизненную силу при паузах и восстанавливает 3% щита при потере комбо.",
            loreEN: "Immortal lord of the Obsidian Spire who feasts on broken streaks. Radiant Dips shatter his blood wards.",
            loreRU: "Бессмертный владыка Обсидианового Шпиля, питающийся сорванными сериями. Брусья Паладина разрушают его кровавые печати.",
            tauntsEN: ["Soon I shall drink your streak dry...", "Do not blink — my week draws near.", "Every skipped set feeds my throne."],
            tauntsRU: ["Скоро я выпью ваш стрик до дна...", "Не моргайте — моя неделя уже близко.", "Каждый пропущенный подход питает мой трон."],
            xpReward: 14_500,
            goldReward: 5_200
        ),
        WorldBossEntry(
            id: "wb_tempestus_kraken",
            weekSlot: 3,
            name: "Tempestus, Abyssal Storm Leviathan",
            title: "WEEK 3 · OCEANIC THUNDER TITAN",
            avatarName: "boss_storm_leviathan",
            accentHex: "06B6D4",
            secondaryHex: "2563EB",
            colossalHP: 2_400_000,
            raidDamage: 5_600,
            tierLabel: "CATACLYSM",
            weaknessClass: .swordsman,
            signatureAbility: "Maelstrom Surge",
            abilityEffectEN: "Unleashes chained storm arcs across the arena; relentless Pull-ups sever its lightning fins.",
            abilityEffectRU: "Обрушивает цепные молнии на арену; мощные подтягивания рассекают его грозовые плавники.",
            loreEN: "Risen from the deepest trench beneath the world's edge, Tempestus commands hurricanes with a single roar.",
            loreRU: "Поднявшийся со дна бездны Левиафан вызывает ураганы одним рёвом. Его молнии рвут слабых героев на части.",
            tauntsEN: ["The storm reaches your shore soon...", "Can your grip survive my tempest?", "Thunder approaches. Brace yourselves."],
            tauntsRU: ["Шторм скоро обрушится на вас...", "Выдержит ли ваш хват мой ураган?", "Гром уже близко. Готовьтесь."],
            xpReward: 15_000,
            goldReward: 5_800
        ),
        WorldBossEntry(
            id: "wb_krag_forgemaster",
            weekSlot: 4,
            name: "Forgemaster Krag, Iron Juggernaut",
            title: "WEEK 4 · LIVING FOUNDRY COLOSSUS",
            avatarName: "boss_iron_juggernaut",
            accentHex: "EA580C",
            secondaryHex: "7C2D12",
            colossalHP: 2_750_000,
            raidDamage: 6_200,
            tierLabel: "COLOSSUS",
            weaknessClass: .mage,
            signatureAbility: "Anvil Quake",
            abilityEffectEN: "Heavy iron carapace halves weak strikes; explosive Push-ups overheat his molten core.",
            abilityEffectRU: "Тяжёлая броня режет слабые удары; взрывные отжимания перегревают его раскалённое ядро.",
            loreEN: "An ancient siege automaton whose furnace heart has burned for ten centuries beneath the Iron Mountains.",
            loreRU: "Древний осадный голем, чьё пламенное сердце горит уже десять веков в недрах Железных Гор.",
            tauntsEN: ["My forge awaits fresh iron...", "Next week I crush every vanguard.", "Heat your muscles — the anvil comes."],
            tauntsRU: ["Моя кузня ждёт свежее железо...", "На следующей неделе я раздавлю ваш клан.", "Разогревайтесь — наковальня уже в пути."],
            xpReward: 16_500,
            goldReward: 6_400
        ),
        WorldBossEntry(
            id: "boss_abyssal",
            weekSlot: 5,
            name: "Abyssal World-Eater",
            title: "WEEK 5 · DEVOURER OF REALMS",
            avatarName: "boss_abyssal_world_eater",
            accentHex: "A855F7",
            secondaryHex: "4C1D95",
            colossalHP: 3_600_000,
            raidDamage: 7_800,
            tierLabel: "WORLD ENDER",
            weaknessClass: .mage,
            signatureAbility: "Cosmic Annihilation",
            abilityEffectEN: "Tears open astral rifts that deal colossal shockwaves unless countered by sustained rep chains.",
            abilityEffectRU: "Разрывает астральные разломы с колоссальным уроном, которые сбиваются только длинной серией повторов.",
            loreEN: "A star-born leviathan that swallows entire kingdoms whole. All guilds must rally to push it back into the void.",
            loreRU: "Космический пожиратель миров, поглощающий целые королевства. Только объединённый рейд способен отбросить его в бездну.",
            tauntsEN: ["Your realm tastes ripe for devouring...", "I am coming to swallow the sky.", "No tower stands when I arrive."],
            tauntsRU: ["Ваш мир скоро исчезнет в бездне...", "Я уже иду поглотить это небо.", "Ни одна крепость не устоит перед мной."],
            xpReward: 20_000,
            goldReward: 8_000
        ),
        WorldBossEntry(
            id: "wb_glacier_emperor",
            weekSlot: 6,
            name: "Borealis, The Eternal Glacier",
            title: "WEEK 6 · PERMAFROST MONARCH",
            avatarName: "boss_ice_colossus",
            accentHex: "38BDF8",
            secondaryHex: "0284C7",
            colossalHP: 1_950_000,
            raidDamage: 4_500,
            tierLabel: "ELDER TITAN",
            weaknessClass: .archer,
            signatureAbility: "Absolute Zero Nova",
            abilityEffectEN: "Chills the battlefield every 6 seconds; steady Squats keep your warmth and crit multiplier alive.",
            abilityEffectRU: "Замораживает арену каждые 6 секунд; ритмичные приседания сохраняют жар и крит-множитель.",
            loreEN: "Carved from the first winter of the world, Borealis marches slowly until whole oceans freeze behind his footsteps.",
            loreRU: "Высеченный из первой зимы мира, Бореалис замораживает океаны за каждым своим шагом.",
            tauntsEN: ["Winter is coming for your clan...", "Soon your sweat will turn to frost.", "I freeze every hero who slows down."],
            tauntsRU: ["Вечная зима скоро придёт за вами...", "Скоро ваш пот превратится в лёд.", "Я заморожу каждого, кто замедлится."],
            xpReward: 13_000,
            goldReward: 4_900
        ),
        WorldBossEntry(
            id: "wb_void_emperor",
            weekSlot: 7,
            name: "Malzahar, Emperor of Night",
            title: "WEEK 7 · SOVEREIGN OF SHADOWS",
            avatarName: "boss_dark_lord",
            accentHex: "C026D3",
            secondaryHex: "581C87",
            colossalHP: 2_900_000,
            raidDamage: 6_800,
            tierLabel: "APEX SOVEREIGN",
            weaknessClass: .healer,
            signatureAbility: "Umbral Execution",
            abilityEffectEN: "Blinds the arena in shadow pressure; clean high-tempo Dips break his eclipse shield.",
            abilityEffectRU: "Накрывает арену теневым давлением; мощные брусья пробивают его щит затмения.",
            loreEN: "Ruler of the sunken obsidian empire whose crown channels the dark gravity of dead stars.",
            loreRU: "Император затонувшей обсидиановой империи, чья корона повелевает гравитацией мёртвых звёзд.",
            tauntsEN: ["Darkness claims this server next week...", "Kneel before the eclipse arrives.", "I am watching every training rep."],
            tauntsRU: ["Тьма заберёт этот сервер на следующей неделе...", "Преклонитесь, пока не пришло затмение.", "Я слежу за каждым вашим подходом."],
            xpReward: 17_500,
            goldReward: 6_900
        ),
        WorldBossEntry(
            id: "wb_volcanic_behemoth",
            weekSlot: 8,
            name: "Caldera Prime, Magma Sovereign",
            title: "WEEK 8 · TECTONIC CALAMITY",
            avatarName: "boss_volcanic_peak",
            accentHex: "FF4500",
            secondaryHex: "991B1B",
            colossalHP: 2_600_000,
            raidDamage: 6_100,
            tierLabel: "CATACLYSM",
            weaknessClass: .swordsman,
            signatureAbility: "Pyroclastic Eruption",
            abilityEffectEN: "Shatters the floor with magma geysers; intense Pull-up chains disrupt his eruption cycle.",
            abilityEffectRU: "Раскалывает землю лавовыми гейзерами; серия подтягиваний сбивает его извержение.",
            loreEN: "A walking volcanic caldera whose footsteps leave glowing rivers of liquid stone across the realm.",
            loreRU: "Ходячий вулкан, чьи шаги оставляют за собой огненные реки жидкого камня.",
            tauntsEN: ["The earth beneath you starts to crack...", "I rise from the magma very soon.", "Hope your stamina survives the heat."],
            tauntsRU: ["Земля под вами уже трескается...", "Я поднимусь из магмы совсем скоро.", "Надеюсь, ваша выносливость выдержит жар."],
            xpReward: 16_000,
            goldReward: 6_100
        ),
        WorldBossEntry(
            id: "wb_soul_harvester",
            weekSlot: 9,
            name: "Thanatos, The Astral Reaper",
            title: "WEEK 9 · HARBINGER OF DUSK",
            avatarName: "boss_shadow_reaper",
            accentHex: "8B5CF6",
            secondaryHex: "312E81",
            colossalHP: 2_300_000,
            raidDamage: 5_900,
            tierLabel: "DREAD LORD",
            weaknessClass: .mage,
            signatureAbility: "Phantom Scythe",
            abilityEffectEN: "Strikes faster than any titan; crisp Push-ups reflect his spectral blades.",
            abilityEffectRU: "Бьёт быстрее любого титана; чёткие отжимания отражают его призрачные клинки.",
            loreEN: "An ageless phantom general who harvests the willpower of every hero who quits mid-set.",
            loreRU: "Бессмертный призрачный жнец, собирающий волю всех героев, сдавшихся на полпути.",
            tauntsEN: ["My scythe sharpens for your guild...", "Do not quit mid-set. I am near.", "Your shadow already belongs to me."],
            tauntsRU: ["Моя коса уже точится для вас...", "Не бросайте подход — я уже рядом.", "Ваши тени скоро станут моими."],
            xpReward: 15_200,
            goldReward: 5_600
        ),
        WorldBossEntry(
            id: "wb_petrifier_gorgon",
            weekSlot: 10,
            name: "Kronolith, The Stone Behemoth",
            title: "WEEK 10 · PRIMEVAL MONOLITH",
            avatarName: "boss_gorgon_behemoth",
            accentHex: "D97706",
            secondaryHex: "78350F",
            colossalHP: 3_100_000,
            raidDamage: 5_400,
            tierLabel: "ANCIENT MONOLITH",
            weaknessClass: .archer,
            signatureAbility: "Petrifying Gaze",
            abilityEffectEN: "Hardens skin to granite armor; rhythmic deep Squats fracture his monolithic shell.",
            abilityEffectRU: "Обращает кожу в гранит; глубокие приседания раскалывают его каменный панцирь.",
            loreEN: "Older than the mountain ranges themselves, Kronolith turns entire armies to weathered statues.",
            loreRU: "Древнее самих горных хребтов — Кронолит одним взглядом обращает целые армии в камень.",
            tauntsEN: ["Soon you will stand as stone...", "No blade scratches my granite hide.", "Keep moving — or become my statue."],
            tauntsRU: ["Скоро вы обратитесь в камень...", "Ни один клинок не процарапает мой гранит.", "Двигайтесь — или станете моими статуями."],
            xpReward: 17_000,
            goldReward: 6_500
        ),
        WorldBossEntry(
            id: "wb_goblin_emperor",
            weekSlot: 11,
            name: "Grimjaw, Warlord of Ten Thousand",
            title: "WEEK 11 · IRON HORDE TITAN",
            avatarName: "boss_goblin_brute",
            accentHex: "10B981",
            secondaryHex: "065F46",
            colossalHP: 1_550_000,
            raidDamage: 3_900,
            tierLabel: "WARLORD",
            weaknessClass: .swordsman,
            signatureAbility: "Horde Stampede",
            abilityEffectEN: "Enrages at 50% HP for relentless swings; strict Pull-ups overpower his war-mace.",
            abilityEffectRU: "Впадает в ярость на 50% HP; чистые подтягивания переламывают его боевую палицу.",
            loreEN: "A mutated giant chieftain crowned with stolen paladin shields, leading the iron subterranean horde.",
            loreRU: "Гигантский вождь-мутант с короной из трофейных щитов, ведущий подземную железную орду.",
            tauntsEN: ["My horde marches to your gates!", "Ready to get smashed next week?", "Bring your biggest heroes — I dare you!"],
            tauntsRU: ["Моя орда уже идёт к вашим воротам!", "Готовы получить на следующей неделе?", "Зовите сильнейших — я скоро приду!"],
            xpReward: 11_500,
            goldReward: 4_200
        ),
        WorldBossEntry(
            id: "wb_blood_moon_archon",
            weekSlot: 12,
            name: "Sanguis, Archon of the Blood Moon",
            title: "WEEK 12 · SCARLET NIGHTMARE",
            avatarName: "boss_crimson_vampire",
            accentHex: "BE123C",
            secondaryHex: "4C0519",
            colossalHP: 3_350_000,
            raidDamage: 7_200,
            tierLabel: "MYTHIC ARCHON",
            weaknessClass: .healer,
            signatureAbility: "Scarlet Dominion",
            abilityEffectEN: "Curses the sky crimson, amplifying strike speed; steady Dips purify the blood haze.",
            abilityEffectRU: "Окрашивает небо в багровый и ускоряет удары; ровные брусья рассеивают кровавый туман.",
            loreEN: "When the Blood Moon crests the citadel towers, Sanguis descends to test every clan's resolve.",
            loreRU: "Когда над башнями всходит Кровавая Луна, Сангвис спускается испытать стойкость каждого клана.",
            tauntsEN: ["The Blood Moon rises soon...", "Your pulse gives you away.", "Next week belongs to the crimson night."],
            tauntsRU: ["Кровавая Луна скоро взойдёт...", "Ваш пульс уже выдаёт вас.", "Следующая неделя принадлежит багровой ночи."],
            xpReward: 18_500,
            goldReward: 7_300
        ),
        WorldBossEntry(
            id: "wb_thunder_emperor",
            weekSlot: 13,
            name: "Valkor, Sky-Shatter Leviathan",
            title: "WEEK 13 · CELESTIAL TEMPEST",
            avatarName: "boss_storm_leviathan",
            accentHex: "0EA5E9",
            secondaryHex: "1E3A8A",
            colossalHP: 3_500_000,
            raidDamage: 7_500,
            tierLabel: "SKY TITAN",
            weaknessClass: .archer,
            signatureAbility: "Orbital Lightning",
            abilityEffectEN: "Calls down thunder pillars every cycle; explosive Squats ground his static charge.",
            abilityEffectRU: "Обрушивает столбы небесных молний; взрывные приседания заземляют его разряд.",
            loreEN: "Born inside a superstorm above the clouds, Valkor's scales hum with a million volts of ancient fury.",
            loreRU: "Рождённый в сердце небесной бури, Валкор несёт в чешуе миллионы вольт древней ярости.",
            tauntsEN: ["Feel the static in the air? That is me.", "I strike from above next week.", "Lightning never misses the lazy."],
            tauntsRU: ["Чувствуете электричество в воздухе? Это я.", "На следующей неделе ударю с небес.", "Молния не промахивается по слабым."],
            xpReward: 19_200,
            goldReward: 7_600
        ),
        WorldBossEntry(
            id: "wb_obsidian_titan",
            weekSlot: 14,
            name: "Vulcanos, The Obsidian Dreadnought",
            title: "WEEK 14 · ARMORED CITADEL BREAKER",
            avatarName: "boss_iron_juggernaut",
            accentHex: "F59E0B",
            secondaryHex: "78350F",
            colossalHP: 3_900_000,
            raidDamage: 8_100,
            tierLabel: "DREADNOUGHT",
            weaknessClass: .swordsman,
            signatureAbility: "Molten Siege Slam",
            abilityEffectEN: "Seismic shield absorbs first 3 reps; relentless Pull-up cadence cracks his obsidian core.",
            abilityEffectRU: "Сейсмический щит гасит первые удары; плотная серия подтягиваний раскалывает его ядро.",
            loreEN: "Forged by fallen titans to topple fortified kingdoms, Vulcanos knows neither fatigue nor mercy.",
            loreRU: "Выкованный падшими титанами для штурма крепостей, Вулканос не знает усталости и пощады.",
            tauntsEN: ["Your walls look fragile from here...", "Soon the ground shakes under my boots.", "Forge your strength before I arrive."],
            tauntsRU: ["Ваши стены выглядят слишком хрупкими...", "Скоро земля задрожит под моими шагами.", "Закаляйтесь, пока я ещё в пути."],
            xpReward: 21_000,
            goldReward: 8_400
        ),
        WorldBossEntry(
            id: "wb_frost_wyrm_king",
            weekSlot: 15,
            name: "Niflheimr, The Glacial Wyrm",
            title: "WEEK 15 · APEX ICE SOVEREIGN",
            avatarName: "boss_ice_colossus",
            accentHex: "67E8F9",
            secondaryHex: "0E7490",
            colossalHP: 3_250_000,
            raidDamage: 6_900,
            tierLabel: "ELDER SOVEREIGN",
            weaknessClass: .mage,
            signatureAbility: "Blizzard Dominion",
            abilityEffectEN: "Freezes stamina recovery across the raid; rapid Push-ups ignite counter-heat.",
            abilityEffectRU: "Замедляет восстановление рейда; быстрые отжимания разжигают ответный жар.",
            loreEN: "Sovereign of the pale wastes who sleeps beneath frozen peaks until awakened by worthy warriors.",
            loreRU: "Владыка ледяных пустошей, спящий под вечными пиками до прихода достойных воинов.",
            tauntsEN: ["The frost creeps closer every hour...", "Your breath will mist when I arrive.", "Only fire in the veins survives me."],
            tauntsRU: ["Холод подбирается всё ближе...", "Ваше дыхание застынет, когда я приду.", "Выживут лишь те, в ком горит огонь."],
            xpReward: 18_000,
            goldReward: 7_100
        ),
        WorldBossEntry(
            id: "wb_cinder_overlord",
            weekSlot: 16,
            name: "Pyroclast, Ashen Dragon-God",
            title: "WEEK 16 · INCINERATOR OF EMPIRES",
            avatarName: "boss_ancient_dragon",
            accentHex: "FB923C",
            secondaryHex: "9A3412",
            colossalHP: 4_200_000,
            raidDamage: 8_600,
            tierLabel: "GOD-SLAYER",
            weaknessClass: .healer,
            signatureAbility: "Supernova Breath",
            abilityEffectEN: "Engulfs the arena in blazing cinders; disciplined Dips empower protective shields.",
            abilityEffectRU: "Затапливает арену пеплом и пламенем; чёткие брусья усиливают защитный барьер.",
            loreEN: "An immortal dragon-god whose scales are forged from collapsed suns and forgotten crowns.",
            loreRU: "Бессмертный дракон-бог, чья чешуя выкована из погасших звёзд и забытых корон.",
            tauntsEN: ["Empires burned before you. You are next.", "I descend in flames very soon.", "Show me what your training is worth."],
            tauntsRU: ["Империи сгорали до вас — вы следующие.", "Я спущусь в пламени совсем скоро.", "Покажите, чего стоят ваши тренировки."],
            xpReward: 22_500,
            goldReward: 9_000
        ),
        WorldBossEntry(
            id: "wb_eclipse_reaper",
            weekSlot: 17,
            name: "Nox-Vael, Architect of Oblivion",
            title: "WEEK 17 · VOID EXECUTIONER",
            avatarName: "boss_dark_lord",
            accentHex: "7C3AED",
            secondaryHex: "1E1B4B",
            colossalHP: 4_550_000,
            raidDamage: 9_100,
            tierLabel: "VOID ARCHON",
            weaknessClass: .archer,
            signatureAbility: "Event Horizon",
            abilityEffectEN: "Crushes gravity during the final 20 seconds; unbroken Squat tempo defies the pull.",
            abilityEffectRU: "Усиливает гравитацию в финальные 20 секунд; ритм приседаний прорывает притяжение.",
            loreEN: "Keeper of the Void Gate who unmakes weak oaths and rewards only unbreakable discipline.",
            loreRU: "Хранитель Врат Бездны, стирающий слабые клятвы и награждающий лишь железную дисциплину.",
            tauntsEN: ["Gravity bends when I step through...", "Soon I weigh every hero's will.", "Prepare your legs for the abyss."],
            tauntsRU: ["Гравитация гнётся под моим шагом...", "Скоро я взвешу волю каждого героя.", "Готовьте ноги к тяжести бездны."],
            xpReward: 24_000,
            goldReward: 9_600
        ),
        WorldBossEntry(
            id: "wb_omega_world_eater",
            weekSlot: 18,
            name: "Apophis Omega, The Final Calamity",
            title: "WEEK 18 · SUPREME WORLD TITAN",
            avatarName: "boss_abyssal_world_eater",
            accentHex: "EF4444",
            secondaryHex: "581C87",
            colossalHP: 5_000_000,
            raidDamage: 9_800,
            tierLabel: "OMEGA TITAN",
            weaknessClass: .swordsman,
            signatureAbility: "Ragnarok Collapse",
            abilityEffectEN: "Combines void, flame, and thunder phases — requires maximum server-wide raids and Pull-up precision.",
            abilityEffectRU: "Чередует фазы бездны, пламени и грозы — требует рейд всего сервера и стальных подтягиваний.",
            loreEN: "The apex calamity at the end of the 18-week cycle. Slaying Apophis Omega etches your name into eternal legend.",
            loreRU: "Верховный титан финала 18-недельного цикла. Победа над Апофисом Омега навсегда вписывает твоё имя в легенды.",
            tauntsEN: ["I am the end of the cycle. I come soon.", "Gather every clan — you will need them.", "Five million HP awaits your sweat."],
            tauntsRU: ["Я — финал цикла. Я скоро приду за вами.", "Собирайте все кланы — они вам понадобятся.", "Пять миллионов HP ждут вашего пота."],
            xpReward: 30_000,
            goldReward: 12_500
        )
    ]

    /// Deterministic weekly index advancing every 7 days globally.
    static var currentWeekIndex: Int {
        let weekNumber = Int(Date().timeIntervalSince1970 / (7 * 24 * 3600))
        return abs(weekNumber) % all.count
    }

    static var currentWeeklyBoss: WorldBossEntry {
        all[currentWeekIndex]
    }

    static var nextWeeklyBoss: WorldBossEntry {
        all[(currentWeekIndex + 1) % all.count]
    }

    static func nextBoss(after activeTemplateId: String?) -> WorldBossEntry {
        if let activeId = activeTemplateId,
           let idx = all.firstIndex(where: { $0.id == activeId }) {
            return all[(idx + 1) % all.count]
        }
        return nextWeeklyBoss
    }

    static func entry(for templateId: String) -> WorldBossEntry {
        if let exact = all.first(where: { $0.id == templateId }) {
            return exact
        }
        switch templateId {
        case "boss_goblin": return all[10]
        case "boss_orc": return all[9]
        case "boss_dragon": return all[0]
        case "boss_abyssal": return all[4]
        default: return currentWeeklyBoss
        }
    }
}

extension Boss {
    static let templates: [Boss] = [
        Boss(
            id: "boss_goblin",
            name: "Goblin Brute",
            description: "A mindless brute with heavy attacks.",
            difficulty: .easy,
            maxHealth: 500,
            currentHealth: 500,
            attackPower: 15,
            avatarName: "boss_goblin_brute",
            attackInterval: 4.0,
            skills: [
                BossSkill(name: "Smash", damageMultiplier: 1.5, cooldown: 12.0, isUnblockable: false)
            ],
            xpReward: 300,
            goldReward: 50,
            lootDropChance: 0.3,
            possibleLootRarity: [.common, .rare]
        ),
        Boss(
            id: "boss_orc",
            name: "Orc Warlord",
            description: "A fearsome tactician with relentless strikes.",
            difficulty: .normal,
            maxHealth: 1500,
            currentHealth: 1500,
            attackPower: 25,
            avatarName: "boss_gorgon_behemoth",
            attackInterval: 3.5,
            skills: [
                BossSkill(name: "Savage Cleave", damageMultiplier: 2.0, cooldown: 15.0, isUnblockable: false),
                BossSkill(name: "Bloodlust Strike", damageMultiplier: 1.2, cooldown: 8.0, isUnblockable: true)
            ],
            xpReward: min(400, FitRPGEconomyCaps.pveXP),
            goldReward: min(150, FitRPGEconomyCaps.pveGold),
            lootDropChance: 0.32,
            possibleLootRarity: [.rare, .epic]
        ),
        Boss(
            id: "boss_dragon",
            name: "Ancient Dragon",
            description: "A legend brought to life. Its fire consumes all.",
            difficulty: .epic,
            maxHealth: 5000,
            currentHealth: 5000,
            attackPower: 60,
            avatarName: "boss_ancient_dragon",
            attackInterval: 3.0,
            skills: [
                BossSkill(name: "Hellfire Breath", damageMultiplier: 2.5, cooldown: 20.0, isUnblockable: true),
                BossSkill(name: "Tail Swipe", damageMultiplier: 1.5, cooldown: 10.0, isUnblockable: false)
            ],
            xpReward: FitRPGEconomyCaps.pveXP,
            goldReward: min(200, FitRPGEconomyCaps.pveGold),
            lootDropChance: 0.35,
            possibleLootRarity: [.epic, .legendary]
        ),
        Boss(
            id: "boss_abyssal",
            name: "Abyssal World-Eater",
            description: "A cosmic demon dragon that consumes worlds.",
            difficulty: .epic,
            maxHealth: 15000,
            currentHealth: 15000,
            attackPower: 120,
            avatarName: "boss_abyssal_world_eater",
            attackInterval: 2.5,
            skills: [
                BossSkill(name: "Cosmic Annihilation", damageMultiplier: 3.0, cooldown: 25.0, isUnblockable: true),
                BossSkill(name: "Abyssal Roar", damageMultiplier: 1.5, cooldown: 12.0, isUnblockable: false)
            ],
            xpReward: FitRPGEconomyCaps.pveXP,
            goldReward: FitRPGEconomyCaps.pveGold,
            lootDropChance: 0.35,
            possibleLootRarity: [.legendary]
        )
    ] + WorldBossCatalog.all
        .filter { !["boss_dragon", "boss_abyssal"].contains($0.id) }
        .map { $0.toBossTemplate() }
}
