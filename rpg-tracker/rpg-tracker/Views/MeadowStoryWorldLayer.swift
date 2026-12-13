import SwiftUI

// MARK: - 40-Stage Meadow Road Geometry (Matches Wang-Autotiled 13x132 Map)

enum MeadowWorldGeometry {
    static let gridCols: CGFloat = 13.0
    static let gridRows: CGFloat = 132.0
    static let mapAspect: CGFloat = gridRows / gridCols

    static func totalHeight(for width: CGFloat) -> CGFloat {
        width * mapAspect
    }

    /// Exact center point on the winding dirt road for stage 1 (bottom) ... 40 (top).
    static func stagePoint(for stage: Int, width: CGFloat) -> CGPoint {
        let clamped = max(1, min(40, stage))
        let t = CGFloat(clamped - 1) / 39.0
        let sy = 127.0 - t * 123.0
        let sx = 6.5 + 3.1 * sin(Double(clamped) * 0.62 - 0.5)
        let totalH = totalHeight(for: width)
        return CGPoint(
            x: (CGFloat(sx) / gridCols) * width,
            y: (sy / gridRows) * totalH
        )
    }
}

// MARK: - Living Meadow Mob Species & Placements

enum MeadowMobSpecies: String, CaseIterable, Sendable {
    case spinepuffer
    case thistleBoar = "thistle_boar"
    case scarecrow
    case yeti
    case redSlime = "red_slime"
    case sproutling
    case bileBulb = "bile_bulb"
    case bee

    var idleFrames: [String] {
        switch self {
        case .spinepuffer: return (0...3).map { "mob_spinepuffer_f\($0)" }
        case .thistleBoar: return ["mob_thistle_boar_f4", "mob_thistle_boar_f5", "mob_thistle_boar_f0", "mob_thistle_boar_f1"]
        case .scarecrow:   return ["mob_scarecrow_f0", "mob_scarecrow_f1"]
        case .yeti:        return (0...2).map { "mob_yeti_f\($0)" }
        case .redSlime:    return (0...5).map { "mob_red_slime_f\($0)" }
        case .sproutling:  return (0...5).map { "mob_sproutling_f\($0)" }
        case .bileBulb:    return (0...3).map { "mob_bile_bulb_f\($0)" }
        case .bee:         return (0...3).map { "mob_bee_f\($0)" }
        }
    }

    var actionFrames: [String] {
        switch self {
        case .spinepuffer: return ["mob_spinepuffer_f4", "mob_spinepuffer_f5"]
        case .thistleBoar: return (0...3).map { "mob_thistle_boar_f\($0)" }
        case .scarecrow:   return (2...5).map { "mob_scarecrow_f\($0)" }
        case .yeti:        return (3...5).map { "mob_yeti_f\($0)" }
        case .redSlime:    return (0...5).map { "mob_red_slime_f\($0)" }
        case .sproutling:  return (0...3).map { "mob_sproutling_f\($0)" }
        case .bileBulb:    return ["mob_bile_bulb_f4", "mob_bile_bulb_f5"]
        case .bee:         return (0...3).map { "mob_bee_f\($0)" }
        }
    }

    var spriteSize: CGFloat {
        switch self {
        case .yeti: return 50
        case .thistleBoar, .scarecrow: return 46
        case .spinepuffer, .bileBulb, .bee: return 38
        case .redSlime, .sproutling: return 34
        }
    }

    var fps: Double {
        switch self {
        case .bee: return 9.0
        case .redSlime, .spinepuffer: return 5.5
        case .scarecrow: return 2.4
        default: return 4.5
        }
    }

    var phrasesRU: [String] {
        switch self {
        case .spinepuffer: return ["Буль-буль... плыву к форме!", "Не заплывай за буйки!"]
        case .thistleBoar: return ["Хрум-хрум... сочный клевер!", "Ем травку, коплю силу!"]
        case .scarecrow:   return ["Ворон прогнал — жми на босса!", "Стою на страже луга!"]
        case .yeti:        return ["На вершине холодно — сделай подход!", "Ррр! До 40-го уровня рукой подать!"]
        case .redSlime:    return ["Прыг-скок! Не пропускай день ног!", "Желе тоже тренируется!"]
        case .sproutling:  return ["Расту от каждого повторения!", "Какой солнечный луг!"]
        case .bileBulb:    return ["Плюх! Осторожнее у пруда!", "Коплю ману для рейда..."]
        case .bee:         return ["Жжж! Собери все 40 островов!", "Мёд и мышцы — идеальный комбо!"]
        }
    }

    var phrasesEN: [String] {
        switch self {
        case .spinepuffer: return ["Blub-blub... swimming strong!", "Watch out for my spikes!"]
        case .thistleBoar: return ["Munch-munch... fresh clover!", "Grazing before the next boss!"]
        case .scarecrow:   return ["Crows are gone — go beat the boss!", "Guarding the meadow road!"]
        case .yeti:        return ["Chilly up here — warm up with reps!", "Almost at Stage 40, hero!"]
        case .redSlime:    return ["Boing! Never skip leg day!", "Bouncing to max power!"]
        case .sproutling:  return ["Growing stronger every rep!", "Sunny meadow vibes!"]
        case .bileBulb:    return ["Splat! Watch your step by the pond!", "Brewing swamp energy..."]
        case .bee:         return ["Bzz! Climb all 40 islands!", "Buzzing past every boss!"]
        }
    }
}

struct MeadowMobPlacement: Identifiable, Sendable {
    let id: String
    let species: MeadowMobSpecies
    let normX: CGFloat
    let normY: CGFloat
    let patrolRadiusX: CGFloat
    let patrolRadiusY: CGFloat
    let phaseOffset: Double

    static let allPlacements: [MeadowMobPlacement] = [
        // 6 Spinepuffer fish swimming peacefully inside the 6 curved ponds
        MeadowMobPlacement(id: "fish_0", species: .spinepuffer, normX: 0.177, normY: 0.914, patrolRadiusX: 16, patrolRadiusY: 4, phaseOffset: 0.5),
        MeadowMobPlacement(id: "fish_1", species: .spinepuffer, normX: 0.823, normY: 0.795, patrolRadiusX: 16, patrolRadiusY: 4, phaseOffset: 3.8),
        MeadowMobPlacement(id: "fish_2", species: .spinepuffer, normX: 0.177, normY: 0.675, patrolRadiusX: 16, patrolRadiusY: 4, phaseOffset: 7.2),
        MeadowMobPlacement(id: "fish_3", species: .spinepuffer, normX: 0.823, normY: 0.556, patrolRadiusX: 16, patrolRadiusY: 4, phaseOffset: 10.6),
        MeadowMobPlacement(id: "fish_4", species: .spinepuffer, normX: 0.177, normY: 0.413, patrolRadiusX: 16, patrolRadiusY: 4, phaseOffset: 14.0),
        MeadowMobPlacement(id: "fish_5", species: .spinepuffer, normX: 0.177, normY: 0.174, patrolRadiusX: 15, patrolRadiusY: 4, phaseOffset: 17.4),

        // Grazing Thistle Boars eating grass beside the winding road
        MeadowMobPlacement(id: "boar_0", species: .thistleBoar, normX: 0.83, normY: 0.945, patrolRadiusX: 8, patrolRadiusY: 0, phaseOffset: 1.8),
        MeadowMobPlacement(id: "boar_1", species: .thistleBoar, normX: 0.16, normY: 0.575, patrolRadiusX: 9, patrolRadiusY: 0, phaseOffset: 9.1),
        MeadowMobPlacement(id: "boar_2", species: .thistleBoar, normX: 0.84, normY: 0.345, patrolRadiusX: 8, patrolRadiusY: 0, phaseOffset: 15.2),

        // Scarecrows guarding grassy meadow tiles
        MeadowMobPlacement(id: "scare_0", species: .scarecrow, normX: 0.17, normY: 0.832, patrolRadiusX: 0, patrolRadiusY: 0, phaseOffset: 4.5),
        MeadowMobPlacement(id: "scare_1", species: .scarecrow, normX: 0.83, normY: 0.455, patrolRadiusX: 0, patrolRadiusY: 0, phaseOffset: 12.4),

        // Highland Yetis near the upper road tiles (Stages 28..40)
        MeadowMobPlacement(id: "yeti_0", species: .yeti, normX: 0.82, normY: 0.245, patrolRadiusX: 7, patrolRadiusY: 0, phaseOffset: 6.0),
        MeadowMobPlacement(id: "yeti_1", species: .yeti, normX: 0.81, normY: 0.085, patrolRadiusX: 8, patrolRadiusY: 0, phaseOffset: 1.2),

        // Sproutlings, Red Slimes, Bile Bulbs & Bees across the meadow
        MeadowMobPlacement(id: "sprout_0", species: .sproutling, normX: 0.18, normY: 0.972, patrolRadiusX: 5, patrolRadiusY: 0, phaseOffset: 2.9),
        MeadowMobPlacement(id: "sprout_1", species: .sproutling, normX: 0.84, normY: 0.640, patrolRadiusX: 6, patrolRadiusY: 0, phaseOffset: 11.3),
        MeadowMobPlacement(id: "slime_0", species: .redSlime, normX: 0.84, normY: 0.870, patrolRadiusX: 6, patrolRadiusY: 0, phaseOffset: 5.4),
        MeadowMobPlacement(id: "slime_1", species: .redSlime, normX: 0.16, normY: 0.305, patrolRadiusX: 6, patrolRadiusY: 0, phaseOffset: 13.7),
        MeadowMobPlacement(id: "bulb_0", species: .bileBulb, normX: 0.84, normY: 0.720, patrolRadiusX: 0, patrolRadiusY: 0, phaseOffset: 8.2),
        MeadowMobPlacement(id: "bulb_1", species: .bileBulb, normX: 0.17, normY: 0.485, patrolRadiusX: 0, patrolRadiusY: 0, phaseOffset: 16.0),
        MeadowMobPlacement(id: "bee_0", species: .bee, normX: 0.78, normY: 0.910, patrolRadiusX: 12, patrolRadiusY: 8, phaseOffset: 0.0),
        MeadowMobPlacement(id: "bee_1", species: .bee, normX: 0.22, normY: 0.615, patrolRadiusX: 12, patrolRadiusY: 8, phaseOffset: 6.7),
        MeadowMobPlacement(id: "bee_2", species: .bee, normX: 0.78, normY: 0.155, patrolRadiusX: 12, patrolRadiusY: 8, phaseOffset: 10.1),
    ]
}

// MARK: - Tiled Meadow Map Background Layer (4 Seamless Nearest-Neighbor Chunks)

struct MeadowTiledMapBackdrop: View {
    let width: CGFloat

    var body: some View {
        LazyVStack(spacing: 0) {
            ForEach(0..<4, id: \.self) { idx in
                Image("meadow_map_chunk_\(idx)")
                    .interpolation(.none)
                    .resizable()
                    .scaledToFit()
                    .frame(width: width)
            }
        }
        .frame(width: width, height: MeadowWorldGeometry.totalHeight(for: width))
    }
}

// MARK: - Living Animated Mobs + Periodic & Tap Speech Bubbles

struct MeadowLivingMobsLayer: View {
    let width: CGFloat

    @ObservedObject private var languageManager = AppLanguageManager.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var tappedMobId: String? = nil
    @State private var tappedUntil: Date = .distantPast
    @State private var phraseCounters: [String: Int] = [:]
    @State private var dismissTapTask: Task<Void, Never>? = nil

    private var isRussian: Bool {
        languageManager.selectedOption.languageCode == "ru"
    }

    var body: some View {
        let totalH = MeadowWorldGeometry.totalHeight(for: width)
        TimelineView(.animation(minimumInterval: 1.0 / 12.0, paused: reduceMotion || scenePhase != .active)) { timeline in
            let now = timeline.date
            let t = now.timeIntervalSinceReferenceDate

            ZStack(alignment: .topLeading) {
                ForEach(MeadowMobPlacement.allPlacements) { mob in
                    let baseX = mob.normX * width
                    let baseY = mob.normY * totalH
                    let isTapped = (tappedMobId == mob.id && now < tappedUntil)
                    let pos = mobOffset(mob: mob, time: t)

                    // Periodic staggered chatter (~3.6s every 16s) or immediate on tap
                    let cycle = (t + mob.phaseOffset).truncatingRemainder(dividingBy: 16.0)
                    let autoTalking = cycle >= 0 && cycle < 3.6
                    let showBubble = isTapped || autoTalking

                    let frames = isTapped ? mob.species.actionFrames : mob.species.idleFrames
                    let frameIdx = reduceMotion ? 0 : (Int((t + mob.phaseOffset) * mob.species.fps) % max(1, frames.count))

                    let phrases = isRussian ? mob.species.phrasesRU : mob.species.phrasesEN
                    let pIdx = (phraseCounters[mob.id] ?? Int(mob.phaseOffset)) % max(1, phrases.count)
                    let text = phrases[pIdx]

                    ZStack {
                        // Soft ground/water shadow
                        Ellipse()
                            .fill(Color.black.opacity(mob.species == .spinepuffer ? 0.25 : 0.38))
                            .frame(width: mob.species.spriteSize * 0.62, height: 8)
                            .offset(y: mob.species.spriteSize * 0.42)

                        // Crisp pixel-art mob sprite
                        Image(frames[frameIdx])
                            .interpolation(.none)
                            .resizable()
                            .scaledToFit()
                            .frame(width: mob.species.spriteSize, height: mob.species.spriteSize)
                            .scaleEffect(x: pos.flipX ? -1 : 1, y: 1)
                            .rotationEffect(.degrees(pos.grazingTilt))

                        // Compact RPG speech bubble
                        if showBubble {
                            Text(text)
                                .font(.system(size: 10, weight: .bold, design: .rounded))
                                .foregroundStyle(Color(hex: "EFE3D3"))
                                .multilineTextAlignment(.center)
                                .lineLimit(2)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .frame(maxWidth: 132)
                                .background(
                                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                                        .fill(Color(hex: "17181D").opacity(0.92))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                                        .stroke(Color(hex: "EFE3D3").opacity(0.28), lineWidth: 0.9)
                                )
                                .shadow(color: Color.black.opacity(0.45), radius: 4, y: 2)
                                .offset(
                                    x: mob.normX < 0.25 ? 36 : (mob.normX > 0.75 ? -36 : 0),
                                    y: -(mob.species.spriteSize * 0.68 + 14)
                                )
                                .allowsHitTesting(false)
                        }
                    }
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Circle())
                    .onTapGesture {
                        HapticManager.light()
                        FitRPGAudioEngine.shared.play(
                            .companionFrostSlime,
                            volumeMultiplier: 0.65,
                            pitchCentsOffset: Float.random(in: -180...180)
                        )
                        phraseCounters[mob.id] = (phraseCounters[mob.id] ?? 0) + 1
                        tappedMobId = mob.id
                        tappedUntil = Date().addingTimeInterval(4.0)
                        dismissTapTask?.cancel()
                        let targetId = mob.id
                        dismissTapTask = Task { @MainActor in
                            try? await Task.sleep(for: .seconds(4.0))
                            guard !Task.isCancelled else { return }
                            if tappedMobId == targetId {
                                tappedMobId = nil
                                tappedUntil = .distantPast
                            }
                        }
                    }
                    .accessibilityAddTraits(.isButton)
                    .position(x: baseX + pos.dx, y: baseY + pos.dy)
                }
            }
            .frame(width: width, height: totalH)
        }
        .onDisappear {
            dismissTapTask?.cancel()
            dismissTapTask = nil
        }
    }

    private func mobOffset(mob: MeadowMobPlacement, time t: TimeInterval) -> (dx: CGFloat, dy: CGFloat, flipX: Bool, grazingTilt: Double) {
        if reduceMotion { return (0, 0, false, 0) }
        switch mob.species {
        case .spinepuffer:
            let speed = 0.55
            let angle = t * speed + mob.phaseOffset
            let dx = CGFloat(sin(angle)) * mob.patrolRadiusX
            let dy = CGFloat(cos(angle * 1.7)) * mob.patrolRadiusY
            let movingRight = cos(angle) > 0
            return (dx, dy, movingRight, 0)
        case .bee:
            let angle = t * 1.45 + mob.phaseOffset
            let dx = CGFloat(sin(angle)) * mob.patrolRadiusX
            let dy = CGFloat(sin(angle * 2.0)) * mob.patrolRadiusY
            return (dx, dy, cos(angle) > 0, 0)
        case .thistleBoar:
            // Calm grazing: nibble grass (dip head) then take a tiny step
            let cycle = (t * 0.4 + mob.phaseOffset).truncatingRemainder(dividingBy: 6.0)
            let grazing = cycle < 3.5
            let tilt = grazing ? (sin(t * 5.0) * 5.0 - 4.0) : 0.0
            let dx = CGFloat(sin(t * 0.28 + mob.phaseOffset)) * mob.patrolRadiusX
            return (dx, 0, cos(t * 0.28 + mob.phaseOffset) > 0, tilt)
        case .yeti, .sproutling, .redSlime:
            let angle = t * 0.42 + mob.phaseOffset
            let dx = CGFloat(sin(angle)) * mob.patrolRadiusX
            return (dx, 0, cos(angle) > 0, 0)
        case .scarecrow, .bileBulb:
            return (0, 0, false, sin(t * 1.2 + mob.phaseOffset) * 2.5)
        }
    }
}
