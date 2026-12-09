import WidgetKit
import SwiftUI
import ActivityKit

@main
struct FitRPGWidgetBundle: WidgetBundle {
    var body: some Widget {
        CharacterProgressWidget()
        FitRPGLiveActivity()
    }
}

extension View {
    @ViewBuilder func widgetBackground(_ backgroundView: some View) -> some View {
        self.containerBackground(for: .widget) {
            backgroundView
        }
    }
}

struct CharacterProgressProvider: TimelineProvider {
    func placeholder(in context: Context) -> CharacterProgressEntry {
        CharacterProgressEntry(
            date: Date(),
            username: "Tavern Hero",
            level: 5,
            xp: 320,
            nextLevelXp: 750,
            gold: 240,
            streakDays: 4,
            className: "SWORDSMAN",
            color: Color(red: 0.91, green: 0.76, blue: 0.35),
            isEmpty: false
        )
    }

    func getSnapshot(in context: Context, completion: @escaping (CharacterProgressEntry) -> Void) {
        completion(loadLiveOrFallbackEntry())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<CharacterProgressEntry>) -> Void) {
        let entry = loadLiveOrFallbackEntry()
        let nextRefresh = Date().addingTimeInterval(1800)
        let timeline = Timeline(entries: [entry], policy: .after(nextRefresh))
        completion(timeline)
    }

    private func loadLiveOrFallbackEntry() -> CharacterProgressEntry {
        if let snap = SharedWidgetStore.load() {
            return CharacterProgressEntry(
                date: Date(),
                username: snap.username,
                level: snap.level,
                xp: snap.xp,
                nextLevelXp: max(1, snap.nextLevelXP),
                gold: snap.gold,
                streakDays: snap.streakDays,
                className: snap.className.uppercased(),
                color: classTint(for: snap.className),
                isEmpty: false
            )
        }
        return CharacterProgressEntry(
            date: Date(),
            username: "",
            level: 1,
            xp: 0,
            nextLevelXp: 150,
            gold: 0,
            streakDays: 0,
            className: "ARCHER",
            color: Color(red: 0.95, green: 0.80, blue: 0.40),
            isEmpty: true
        )
    }

    private func classTint(for rawClass: String) -> Color {
        switch rawClass.lowercased() {
        case "archer": return Color(red: 0.19, green: 0.65, blue: 0.43)
        case "mage": return Color(red: 0.56, green: 0.49, blue: 0.92)
        case "healer": return Color(red: 0.91, green: 0.76, blue: 0.35)
        default: return Color(red: 0.88, green: 0.34, blue: 0.28)
        }
    }
}

struct CharacterProgressEntry: TimelineEntry {
    let date: Date
    let username: String
    let level: Int
    let xp: Int
    let nextLevelXp: Int
    let gold: Int
    let streakDays: Int
    let className: String
    let color: Color
    let isEmpty: Bool
}

struct CharacterProgressWidgetEntryView: View {
    var entry: CharacterProgressProvider.Entry

    private var xpRatio: Double {
        min(1.0, max(0.0, Double(entry.xp) / Double(max(1, entry.nextLevelXp))))
    }

    private let kingdomGold = Color(red: 0.95, green: 0.80, blue: 0.40)
    private let tavernWoodDark = Color(red: 0.08, green: 0.065, blue: 0.055)
    private let tavernWoodWarm = Color(red: 0.15, green: 0.11, blue: 0.09)

    private var isRussian: Bool {
        if let appLang = SharedWidgetStore.loadLanguageCode() {
            return appLang.hasPrefix("ru")
        }
        return Locale.preferredLanguages.first?.hasPrefix("ru") == true
    }

    private var localizedClassName: String {
        guard isRussian else { return entry.className }
        switch entry.className.lowercased() {
        case "swordsman": return "МЕЧНИК"
        case "archer": return "ЛУЧНИК"
        case "mage": return "МАГ"
        case "healer": return "ЦЕЛИТЕЛЬ"
        default: return entry.className
        }
    }

    var body: some View {
        Group {
            if entry.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Image(systemName: "shield.lefthalf.filled")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundStyle(kingdomGold)
                    Text(isRussian ? "Создай героя" : "Create Your Hero")
                        .font(.system(size: 15, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                    Text(isRussian ? "Открой FitRPG, чтобы начать путь." : "Open FitRPG to begin training.")
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(Color.white.opacity(0.72))
                        .lineLimit(2)
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("\(isRussian ? "УР" : "LV") \(entry.level) \(localizedClassName)")
                            .font(.system(size: 12, weight: .black, design: .monospaced))
                            .foregroundStyle(kingdomGold)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)

                        Spacer()

                        if entry.streakDays > 0 {
                            HStack(spacing: 3) {
                                Image(systemName: "flame.fill")
                                    .font(.system(size: 10))
                                Text("\(entry.streakDays)\(isRussian ? "д" : "d")")
                                    .font(.system(size: 10, weight: .black, design: .monospaced))
                            }
                            .foregroundStyle(Color.orange)
                        }
                    }

                    Text(entry.username)
                        .font(.system(size: 15, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                        .lineLimit(1)

                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.black.opacity(0.65))
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [entry.color, kingdomGold],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .scaleEffect(x: xpRatio > 0 ? max(0.03, xpRatio) : 0.0, y: 1.0, anchor: .leading)
                    }
                    .frame(height: 8)
                    .clipShape(Capsule())

                    Text("\(entry.xp) / \(entry.nextLevelXp) XP")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundStyle(Color.white.opacity(0.7))
                        .monospacedDigit()

                    Spacer(minLength: 2)

                    HStack(spacing: 5) {
                        Image(systemName: "dollarsign.circle.fill")
                            .foregroundStyle(kingdomGold)
                            .font(.system(size: 12))
                        Text("\(entry.gold) \(isRussian ? "ЗОЛ" : "GOLD")")
                            .font(.system(size: 11, weight: .black, design: .monospaced))
                            .foregroundStyle(kingdomGold)
                            .monospacedDigit()
                    }
                }
            }
        }
        .padding(14)
        .widgetURL(URL(string: "rpgfitness://hub"))
        .widgetBackground(
            LinearGradient(
                colors: [tavernWoodWarm, tavernWoodDark],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
    }
}

struct CharacterProgressWidget: Widget {
    let kind: String = "CharacterProgressWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: CharacterProgressProvider()) { entry in
            CharacterProgressWidgetEntryView(entry: entry)
        }
        .configurationDisplayName(LocalizedStringResource("Character Progress"))
        .description(LocalizedStringResource("Track your FitRPG hero's level, XP, streak, and gold."))
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct FitRPGLiveActivity: Widget {
    private var isRussian: Bool {
        if let code = SharedWidgetStore.loadLanguageCode()?.lowercased() {
            return code.hasPrefix("ru")
        }
        return Locale.preferredLanguages.first?.lowercased().hasPrefix("ru") == true
    }

    var body: some WidgetConfiguration {
        ActivityConfiguration(for: FitRPGLiveActivityAttributes.self) { context in
            LiveActivityLockScreenView(context: context)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading) {
                        HStack(spacing: 4) {
                            Image(systemName: "figure.strengthtraining.functional")
                                .foregroundStyle(.green)
                            Text(context.attributes.exerciseName.uppercased())
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .foregroundStyle(.gray)
                        }
                        Spacer()
                        Text("\(context.state.repCount)")
                            .font(.system(size: 26, weight: .black, design: .monospaced))
                            .foregroundStyle(.white)
                        Text(isRussian ? "ПОВТ" : "REPS")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(.gray)
                    }
                    .padding(.leading, 8)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    VStack(alignment: .trailing) {
                        if let bossName = context.attributes.bossName {
                            if bossName.hasPrefix("PvP · ") {
                                Text(isRussian ? "PvP АРЕНА" : "PVP ARENA")
                                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                                    .foregroundStyle(.orange)
                                Spacer()
                                Text(String(bossName.dropFirst(6)))
                                    .font(.system(size: 13, weight: .bold, design: .rounded))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                            } else {
                                Text(bossName.uppercased())
                                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                                    .foregroundStyle(.red)
                                Spacer()
                                Text("\(context.state.bossCurrentHP) HP")
                                    .font(.system(size: 14, weight: .bold, design: .monospaced))
                                    .foregroundStyle(.white)
                            }
                        } else {
                            Text(isRussian ? "ТРЕНИРОВКА" : "TRAINING")
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .foregroundStyle(.green)
                            Spacer()
                            Text(isRussian ? "ПРАКТИКА" : "PRACTICE")
                                .font(.system(size: 14, weight: .bold, design: .monospaced))
                                .foregroundStyle(.white)
                        }
                    }
                    .padding(.trailing, 8)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 4) {
                        if context.state.bossMaxHP > 0 {
                            let hpProgress = Double(context.state.bossCurrentHP) / Double(context.state.bossMaxHP)
                            ProgressView(value: max(0, min(1, hpProgress)))
                                .tint(.red)
                                .background(Color.red.opacity(0.2))
                        }
                        if context.attributes.bossName != nil || context.state.bossMaxHP > 0 {
                            HStack {
                                Text(isRussian ? "Осталось:" : "Time remaining:")
                                    .font(.system(size: 10))
                                    .foregroundStyle(.gray)
                                Spacer()
                                if context.state.endDate > Date() {
                                    Text(timerInterval: Date()...context.state.endDate, countsDown: true)
                                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                                        .foregroundStyle(.white)
                                        .monospacedDigit()
                                } else {
                                    Text("0:00")
                                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                                        .foregroundStyle(.white)
                                        .monospacedDigit()
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 8)
                }
            } compactLeading: {
                HStack(spacing: 4) {
                    Image(systemName: "figure.strengthtraining.functional")
                        .foregroundStyle(.green)
                        .font(.system(size: 11))
                    Text("\(context.state.repCount)")
                        .font(.system(size: 12, weight: .black, design: .monospaced))
                }
            } compactTrailing: {
                if context.state.bossMaxHP > 0 {
                    HStack(spacing: 3) {
                        Image(systemName: "heart.fill")
                            .foregroundStyle(.red)
                            .font(.system(size: 10))
                        let rawPercent = Int((Double(context.state.bossCurrentHP) / Double(context.state.bossMaxHP)) * 100)
                        let hpPercent = max(0, min(100, rawPercent))
                        Text("\(hpPercent)%")
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundStyle(.red)
                    }
                } else {
                    Text("FIT")
                        .font(.system(size: 11, weight: .black, design: .monospaced))
                        .foregroundStyle(.green)
                }
            } minimal: {
                Text("\(context.state.repCount)")
                    .font(.system(size: 11, weight: .black, design: .monospaced))
                    .foregroundStyle(.green)
            }
        }
    }
}

struct LiveActivityLockScreenView: View {
    let context: ActivityViewContext<FitRPGLiveActivityAttributes>

    private var isRussian: Bool {
        if let code = SharedWidgetStore.loadLanguageCode()?.lowercased() {
            return code.hasPrefix("ru")
        }
        return Locale.preferredLanguages.first?.lowercased().hasPrefix("ru") == true
    }

    var body: some View {
        VStack(spacing: 12) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(context.attributes.exerciseName.uppercased())
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundStyle(.green)
                    Text("\(context.state.repCount)")
                        .font(.system(size: 32, weight: .black, design: .monospaced))
                        .foregroundStyle(.white)
                    Text(isRussian ? "ПОВТОРЕНИЙ" : "REPS COMPLETED")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.gray)
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 4) {
                    if let bossName = context.attributes.bossName {
                        if bossName.hasPrefix("PvP · ") {
                            Text(isRussian ? "PvP АРЕНА" : "PVP ARENA")
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .foregroundStyle(.orange)
                            Text(String(bossName.dropFirst(6)))
                                .font(.system(size: 16, weight: .black, design: .rounded))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                            Text(isRussian ? "РЕЙТИНГОВЫЙ БОЙ" : "RANKED MATCH")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(.gray)
                        } else {
                            Text(bossName.uppercased())
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .foregroundStyle(.red)
                            Text("\(context.state.bossCurrentHP) / \(context.state.bossMaxHP)")
                                .font(.system(size: 18, weight: .black, design: .monospaced))
                                .foregroundStyle(.white)
                            Text(isRussian ? "ЗДОРОВЬЕ БОССА" : "BOSS HEALTH")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(.gray)
                        }
                    } else {
                        Text(isRussian ? "ТРЕНИРОВКА ИДЁТ" : "TRAINING ACTIVE")
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .foregroundStyle(.green)
                        Text(isRussian ? "СВОБОДНЫЙ РЕЖИМ" : "FREE MODE")
                            .font(.system(size: 18, weight: .black, design: .monospaced))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                }
            }

            if context.state.bossMaxHP > 0 {
                let hpProgress = Double(context.state.bossCurrentHP) / Double(context.state.bossMaxHP)
                ProgressView(value: max(0, min(1, hpProgress)))
                    .tint(.red)
                    .background(Color.red.opacity(0.15))
            }

            if (context.attributes.bossName != nil || context.state.bossMaxHP > 0) && context.state.endDate > Date() {
                HStack(spacing: 6) {
                    Image(systemName: "timer")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.orange)
                    Text(timerInterval: Date()...context.state.endDate, countsDown: true)
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.85))
                        .multilineTextAlignment(.leading)
                    Spacer()
                }
            }
        }
        .padding(16)
        .background(Color(red: 0.08, green: 0.07, blue: 0.06))
    }
}
