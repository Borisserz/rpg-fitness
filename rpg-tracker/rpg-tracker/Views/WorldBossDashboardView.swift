import SwiftUI

struct WorldBossDashboardView: View {
    @ObservedObject var firebaseService = FirebaseService.shared
    @Binding var currentTab: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var showingBattleArena = false
    @State private var timedOutLoadingBoss = false
    @State private var showLowEnergyAlert = false
    @State private var showRateLimitAlert = false
    @State private var loadTimeoutTask: Task<Void, Never>? = nil

    // Next Weekly World Boss Herald + 30-second Taunt Speech Bubble + 18-Boss Bestiary Sheet
    @State private var showBestiarySheet = false
    @State private var showTauntBubble = false
    @State private var tauntCycleSeed: Int = 0

    private let raidEnergyCost = 15
    private var isRussian: Bool { AppLanguageManager.shared.selectedOption.languageCode == "ru" }

    private var activeEntry: WorldBossEntry {
        if let activeId = firebaseService.activeWorldBoss?.bossTemplateId {
            return WorldBossCatalog.entry(for: activeId)
        }
        return WorldBossCatalog.currentWeeklyBoss
    }

    private var nextUpcomingBoss: WorldBossEntry {
        WorldBossCatalog.nextBoss(after: activeEntry.id)
    }

    var body: some View {
        ZStack {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 22) {
                    // Header with Mini Next-World-Boss Icon (Replaces Old Red Flame!) + 30s Taunt Speech Bubble
                    VStack(alignment: .trailing, spacing: 8) {
                        HStack(alignment: .center, spacing: 12) {
                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 6) {
                                    UbernaturalPulseBeacon(color: activeEntry.accentColor, size: 7)
                                    Text("WEEKLY GLOBAL TITAN · \(activeEntry.weekSlot)/18")
                                        .font(.system(size: 10.5, weight: .black, design: .monospaced))
                                        .foregroundStyle(activeEntry.accentColor)
                                        .tracking(1.2)
                                        .lineLimit(1)
                                }

                                Text("WORLD BOSS")
                                    .font(.system(size: 27, weight: .black, design: .rounded))
                                    .foregroundStyle(Theme.textPrimary)

                                Text("New colossal Titan every week · Unite to slay")
                                    .font(.system(.caption, design: .rounded))
                                    .foregroundStyle(Theme.textSecondary)
                                    .lineLimit(1)
                            }

                            Spacer(minLength: 6)

                            // Mini Animated Next-Boss Herald Icon (replaces red flame, opens 18-boss bestiary!)
                            NextWorldBossHeraldButton(nextBoss: nextUpcomingBoss) {
                                HapticManager.medium()
                                showBestiarySheet = true
                            }
                        }

                        // Menacing Speech Bubble popping up every 30 seconds next to the next-boss herald!
                        if showTauntBubble {
                            Button {
                                HapticManager.selection()
                                showBestiarySheet = true
                            } label: {
                                HStack(spacing: 8) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        HStack(spacing: 5) {
                                            Text(nextUpcomingBoss.name.uppercased())
                                                .font(.system(size: 9, weight: .black, design: .monospaced))
                                                .foregroundStyle(nextUpcomingBoss.accentColor)
                                            Text(isRussian ? "· СЛЕД. НЕДЕЛЯ" : "· NEXT WEEK")
                                                .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                                                .foregroundStyle(Theme.textMuted)
                                        }
                                        Text("“\(nextUpcomingBoss.randomTaunt(isRussian: isRussian, seed: tauntCycleSeed))”")
                                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                                            .foregroundStyle(.white)
                                            .multilineTextAlignment(.leading)
                                    }

                                    Image(systemName: "chevron.right")
                                        .font(.system(size: 10, weight: .black))
                                        .foregroundStyle(nextUpcomingBoss.accentColor)
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 9)
                                .background(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .fill(Color(hex: "14111B").opacity(0.96))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .stroke(
                                            LinearGradient(
                                                colors: [nextUpcomingBoss.accentColor.opacity(0.85), Theme.kingdomGold.opacity(0.45)],
                                                startPoint: .topLeading,
                                                endPoint: .bottomTrailing
                                            ),
                                            lineWidth: 1.3
                                        )
                                )
                                .shadow(color: nextUpcomingBoss.accentColor.opacity(0.4), radius: 10, y: 4)
                            }
                            .buttonStyle(.plain)
                            .transition(
                                reduceMotion
                                    ? .opacity
                                    : .asymmetric(
                                        insertion: .scale(scale: 0.84, anchor: .topTrailing).combined(with: .opacity),
                                        removal: .opacity
                                    )
                            )
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 18)
                    .uberEntrance(index: 0, offsetY: 10)

                    if let boss = firebaseService.activeWorldBoss {
                        if boss.isActive {
                            activeBossView(boss: boss)
                        } else {
                            defeatedBossView(boss: boss)
                        }
                    } else if case .empty = firebaseService.worldBossStatus {
                        VStack(spacing: 14) {
                            Image(systemName: "hourglass")
                                .font(.system(size: 36))
                                .foregroundStyle(Theme.kingdomGoldBright)
                            Text("Awaiting Next World Titan")
                                .font(.headline)
                                .foregroundStyle(Theme.textPrimary)
                            Text("The realm is between weekly global raid cycles. A new World Boss spawns shortly.")
                                .font(.caption)
                                .foregroundStyle(Theme.textSecondary)
                                .multilineTextAlignment(.center)
                            Button("REFRESH") {
                                timedOutLoadingBoss = false
                                firebaseService.retryWorldBossListener()
                                scheduleBossLoadTimeout()
                            }
                            .buttonStyle(KingdomGoldButtonStyle(verticalPadding: 11))
                            .frame(maxWidth: 180)
                        }
                        .frame(maxWidth: .infinity)
                        .tavernCard(cornerRadius: 22, padding: 24, accentColor: Theme.kingdomGold, showMoss: true)
                        .padding(.horizontal, 20)
                    } else if timedOutLoadingBoss || {
                        if case .error = firebaseService.worldBossStatus { return true }
                        return false
                    }() {
                        VStack(spacing: 14) {
                            Image(systemName: "wifi.exclamationmark")
                                .font(.system(size: 36))
                                .foregroundStyle(Theme.warning)
                            Text("Unable to Reach World Boss")
                                .font(.headline)
                                .foregroundStyle(Theme.textPrimary)
                            Text("Check your connection and retry syncing global raid telemetry.")
                                .font(.caption)
                                .foregroundStyle(Theme.textSecondary)
                                .multilineTextAlignment(.center)
                            Button("RETRY") {
                                timedOutLoadingBoss = false
                                firebaseService.retryWorldBossListener()
                                scheduleBossLoadTimeout()
                            }
                            .buttonStyle(KingdomGoldButtonStyle(verticalPadding: 11))
                            .frame(maxWidth: 180)
                        }
                        .frame(maxWidth: .infinity)
                        .tavernCard(cornerRadius: 22, padding: 24, accentColor: Theme.warning, showMoss: true)
                        .padding(.horizontal, 20)
                    } else {
                        VStack(spacing: 16) {
                            ProgressView()
                                .tint(Theme.kingdomGoldBright)
                            Text("Summoning World Boss...")
                                .font(.system(.subheadline, design: .monospaced))
                                .foregroundStyle(Theme.textSecondary)
                        }
                        .frame(height: 260)
                        .frame(maxWidth: .infinity)
                        .tavernCard(cornerRadius: 22, padding: 20, accentColor: Theme.danger, showMoss: false)
                        .padding(.horizontal, 20)
                        .onAppear { scheduleBossLoadTimeout() }
                    }
                }
                .padding(.bottom, 115)
                .readableContainer()
            }
        }
        // Every 30 seconds: Next World Boss pops out a menacing taunt speech bubble!
        .task {
            try? await Task.sleep(for: .seconds(2.0))
            while !Task.isCancelled {
                withAnimation(reduceMotion ? nil : .spring(response: 0.36, dampingFraction: 0.72)) {
                    showTauntBubble = true
                }
                try? await Task.sleep(for: .seconds(7.0))
                guard !Task.isCancelled else { break }
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.3)) {
                    showTauntBubble = false
                }
                try? await Task.sleep(for: .seconds(23.0)) // 7s visible + 23s quiet = exact 30s cycle!
                guard !Task.isCancelled else { break }
                tauntCycleSeed += 1
            }
        }
        .sheet(isPresented: $showBestiarySheet) {
            WorldBossBestiarySheet(
                activeBossId: activeEntry.id,
                nextBossId: nextUpcomingBoss.id
            )
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
        }
        .fullScreenCover(isPresented: $showingBattleArena) {
            if let boss = firebaseService.activeWorldBoss {
                let template = Boss.templates.first(where: { $0.id == boss.bossTemplateId })
                    ?? WorldBossCatalog.entry(for: boss.bossTemplateId).toBossTemplate()
                WorldBossBattleView(worldBoss: boss, template: template)
            }
        }
        .alert("Not Enough Energy", isPresented: $showLowEnergyAlert) {
            Button("Go to Training") {
                currentTab = 1
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("World Boss Raids cost \(raidEnergyCost) Energy. Complete reps in Training or wait for passive regen to recharge.")
        }
        .alert("Hourly Raid Limit Reached", isPresented: $showRateLimitAlert) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("You have reached the hourly limit of \(Character.worldBossAttacksPerHour) World Boss raids. Come back soon for the next window.")
        }
    }

    private func scheduleBossLoadTimeout() {
        loadTimeoutTask?.cancel()
        loadTimeoutTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(6))
            guard !Task.isCancelled else { return }
            if firebaseService.activeWorldBoss == nil {
                timedOutLoadingBoss = true
            }
        }
    }

    @ViewBuilder
    private func activeBossView(boss: WorldBoss) -> some View {
        let entry = WorldBossCatalog.entry(for: boss.bossTemplateId)
        let hpProgress = max(0.0, min(1.0, Double(boss.currentHealth) / Double(max(1, boss.maxHealth))))
        let currentEnergy = firebaseService.currentCharacter?.energy ?? 0

        VStack(spacing: 18) {
            VStack(spacing: 16) {
                // MASSIVE FRAMELESS WORLD TITAN SHOWCASE (No Ugly Circle-in-Circle Frame!)
                TimelineView(.animation(minimumInterval: reduceMotion ? 1.0 : 1.0 / 30.0, paused: reduceMotion)) { timeline in
                    let t = timeline.date.timeIntervalSinceReferenceDate
                    let floatY = reduceMotion ? 0.0 : CGFloat(sin(t * 2.1) * 5.0)

                    ZStack {
                        RadialGradient(
                            colors: [entry.accentColor.opacity(0.38), entry.secondaryColor.opacity(0.14), .clear],
                            center: .center,
                            startRadius: 10,
                            endRadius: 145
                        )
                        .frame(height: 215)

                        if !reduceMotion {
                            Canvas { ctx, sz in
                                for i in 0..<12 {
                                    let seed = Double(i) * 1.41
                                    let p = (t * 0.30 + seed).truncatingRemainder(dividingBy: 1.0)
                                    let x = sz.width * (0.15 + 0.70 * CGFloat((sin(seed * 3.7) + 1) * 0.5))
                                    let y = sz.height * (0.94 - CGFloat(p) * 0.88)
                                    let alpha = sin(p * .pi) * 0.72
                                    ctx.fill(
                                        Path(ellipseIn: CGRect(x: x - 2, y: y - 2, width: 4, height: 4)),
                                        with: .color(entry.accentColor.opacity(alpha))
                                    )
                                }
                            }
                            .frame(height: 215)
                            .allowsHitTesting(false)
                        }

                        Image(entry.avatarName)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 245, height: 210)
                            .clipped()
                            .mask(
                                RadialGradient(
                                    stops: [
                                        .init(color: .white, location: 0.0),
                                        .init(color: .white, location: 0.56),
                                        .init(color: .white.opacity(0.6), location: 0.80),
                                        .init(color: .clear, location: 1.0)
                                    ],
                                    center: UnitPoint(x: 0.5, y: 0.44),
                                    startRadius: 8,
                                    endRadius: 126
                                )
                            )
                            .offset(y: floatY)
                            .shadow(color: entry.accentColor.opacity(0.55), radius: 22, y: 8)
                    }
                    .frame(height: 210)
                }

                VStack(spacing: 6) {
                    Text(entry.tierLabel)
                        .font(.system(size: 10, weight: .black, design: .monospaced))
                        .foregroundStyle(entry.accentColor)
                        .tracking(1.6)

                    Text(entry.name.uppercased())
                        .font(.system(size: 21, weight: .black, design: .rounded))
                        .foregroundStyle(Theme.textPrimary)
                        .multilineTextAlignment(.center)

                    Text(entry.localizedLore(isRussian: isRussian))
                        .font(.system(.caption, design: .rounded))
                        .foregroundStyle(Theme.textSecondary)
                        .multilineTextAlignment(.center)
                        .lineLimit(3)
                }

                // World Boss Stats Strip (Colossal HP / Raid DMG / Counter Exercise)
                HStack(spacing: 8) {
                    VStack(spacing: 2) {
                        Text("RAID DMG")
                            .font(.system(size: 8.5, weight: .black, design: .monospaced))
                            .foregroundStyle(Theme.textMuted)
                        Text(entry.formattedDamage)
                            .font(.system(size: 13, weight: .black, design: .monospaced))
                            .foregroundStyle(Theme.danger)
                            .monospacedDigit()
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 7)
                    .background(Color.white.opacity(0.05))
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                    VStack(spacing: 2) {
                        Text("WEAKNESS")
                            .font(.system(size: 8.5, weight: .black, design: .monospaced))
                            .foregroundStyle(Theme.textMuted)
                        HStack(spacing: 4) {
                            CharacterClassGlyph(charClass: entry.weaknessClass, size: 11)
                            Text(LocalizedStringKey(entry.weaknessClass.primaryExercise.uppercased()))
                                .font(.system(size: 11, weight: .black, design: .monospaced))
                                .foregroundStyle(entry.weaknessClass.themeColor)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 7)
                    .background(entry.weaknessClass.themeColor.opacity(0.12))
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }

                VStack(spacing: 7) {
                    HStack {
                        Text("GLOBAL HP")
                            .font(.system(size: 11, weight: .black, design: .monospaced))
                            .foregroundStyle(entry.accentColor)
                        Spacer()
                        Text("\(boss.currentHealth) / \(boss.maxHealth) (\(Int(hpProgress * 100))%)")
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundStyle(Theme.textPrimary)
                            .monospacedDigit()
                            .contentTransition(.numericText())
                    }

                    KineticBossHPBar(
                        currentHP: boss.currentHealth,
                        maxHP: max(1, boss.maxHealth),
                        accentColor: entry.accentColor,
                        height: 13
                    )
                }

                let remainingAttacks = firebaseService.currentCharacter?.worldBossAttacksRemaining() ?? Character.worldBossAttacksPerHour

                HStack(spacing: 6) {
                    Image(systemName: "clock.badge.checkmark")
                        .font(.system(size: 11, weight: .bold))
                    Text(
                        String(
                            format: AppLanguageManager.shared.localized("HOURLY STRIKES: %d/%d"),
                            remainingAttacks,
                            Character.worldBossAttacksPerHour
                        )
                    )
                    .font(.system(size: 10, weight: .black, design: .monospaced))
                }
                .foregroundStyle(remainingAttacks > 0 ? Theme.textSecondary : Theme.warning)

                Button(action: {
                    if remainingAttacks <= 0 {
                        HapticManager.warning()
                        showRateLimitAlert = true
                    } else if currentEnergy >= raidEnergyCost {
                        HapticManager.heavy()
                        showingBattleArena = true
                    } else {
                        HapticManager.warning()
                        showLowEnergyAlert = true
                    }
                }) {
                    HStack(spacing: 8) {
                        Image(systemName: "bolt.fill")
                        Text("ENTER BOSS RAID · \(raidEnergyCost) EN")
                            .lineLimit(1)
                    }
                }
                .buttonStyle(KingdomGoldButtonStyle())
            }
            .royalCard(cornerRadius: 24, padding: 20, accentColor: entry.accentColor)
            .overlay {
                RoyalSheenOverlay(cornerRadius: 24, ambientPeriodSeconds: 3.6)
            }
            .padding(.horizontal, 20)
            .uberEntrance(index: 1)
            .uberScrollDepth()

            leaderboardView(boss: boss)
                .uberEntrance(index: 2)
        }
    }

    @ViewBuilder
    private func defeatedBossView(boss: WorldBoss) -> some View {
        let entry = WorldBossCatalog.entry(for: boss.bossTemplateId)

        VStack(spacing: 18) {
            VStack(spacing: 14) {
                Image(systemName: "crown.fill")
                    .font(.system(size: 52))
                    .foregroundStyle(Theme.kingdomGoldBright)

                Text("\(entry.name.uppercased()) SLAIN!")
                    .font(.system(.title2, design: .rounded).weight(.black))
                    .foregroundStyle(Theme.textPrimary)
                    .multilineTextAlignment(.center)

                Text("The weekly global threat has fallen. Rewards have been distributed — \(nextUpcomingBoss.name) approaches next!")
                    .font(.system(.subheadline, design: .rounded))
                    .foregroundStyle(Theme.textSecondary)
                    .multilineTextAlignment(.center)

                Button(isRussian ? "СМОТРЕТЬ ВСЕХ 18 БОССОВ" : "INSPECT ALL 18 TITANS") {
                    HapticManager.selection()
                    showBestiarySheet = true
                }
                .buttonStyle(KingdomGoldButtonStyle(verticalPadding: 11))
            }
            .royalCard(cornerRadius: 24, padding: 24, accentColor: Theme.kingdomGold)
            .padding(.horizontal, 20)

            leaderboardView(boss: boss)
        }
    }

    @ViewBuilder
    private func leaderboardView(boss: WorldBoss) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Image(systemName: "trophy.fill")
                    .foregroundStyle(Theme.kingdomGoldBright)
                    .font(.caption)
                Text("TOP DAMAGE DEALERS")
                    .font(.system(size: 12, weight: .black, design: .monospaced))
                    .foregroundStyle(Theme.textPrimary)
                    .tracking(1.2)
            }
            .padding(.horizontal, 20)

            let _ = firebaseService.blockedUsersRevision
            let sortedAttackers = Array(
                boss.topAttackers
                    .filter { !BlockedUsersStore.isBlocked($0.key) }
                    .sorted { $0.value > $1.value }
                    .prefix(10)
            )

            if sortedAttackers.isEmpty {
                VStack(spacing: 8) {
                    Text("No strikes recorded yet")
                        .font(.system(.subheadline, design: .rounded).weight(.bold))
                        .foregroundStyle(Theme.textPrimary)
                    Text("Be the first hero to land a blow!")
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                }
                .frame(maxWidth: .infinity)
                .tavernCard(cornerRadius: 18, padding: 20, showMoss: true)
                .padding(.horizontal, 20)
            } else {
                let globalChars = firebaseService.leaderboards.values.flatMap { $0 }
                VStack(spacing: 10) {
                    ForEach(Array(sortedAttackers.enumerated()), id: \.element.key) { index, attacker in
                        let resolved = firebaseService.worldBossAttackers[attacker.key]
                            ?? globalChars.first(where: { $0.id == attacker.key })
                        let displayName = resolved?.username ?? "Hero #\(attacker.key.prefix(4).uppercased())"
                        let rankColor: Color = index == 0 ? Theme.kingdomGoldBright : (index == 1 ? Theme.cyan : (index == 2 ? Color(hex: "FB923C") : Theme.textSecondary))

                        HStack(spacing: 12) {
                            Text("#\(index + 1)")
                                .font(.system(size: 14, weight: .black, design: .monospaced))
                                .foregroundStyle(rankColor)
                                .frame(width: 34, alignment: .leading)

                            ZStack {
                                if let avatarName = resolved?.avatarName, let uiImg = loadLocalAvatar(named: avatarName) {
                                    Image(platformImage: uiImg)
                                        .resizable()
                                        .scaledToFill()
                                        .frame(width: 34, height: 34)
                                        .clipShape(Circle())
                                } else {
                                    Circle()
                                        .fill((resolved?.selectedClass.themeColor ?? Theme.danger).opacity(0.2))
                                        .frame(width: 34, height: 34)
                                    CharacterClassGlyph(charClass: resolved?.selectedClass ?? .swordsman, size: 14)
                                }
                            }
                            .overlay(Circle().stroke(rankColor.opacity(index < 3 ? 0.7 : 0.2), lineWidth: 1.5))

                            VStack(alignment: .leading, spacing: 2) {
                                Text(displayName)
                                    .font(.system(size: 14, weight: .bold, design: .rounded))
                                    .foregroundStyle(Theme.textPrimary)
                                    .lineLimit(1)

                                if let cls = resolved {
                                    Text("LVL \(cls.level) · \(cls.selectedClass.rawValue)")
                                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                                        .foregroundStyle(cls.selectedClass.themeColor)
                                }
                            }

                            Spacer()

                            HStack(spacing: 4) {
                                Image(systemName: "flame.fill")
                                    .font(.system(size: 10))
                                Text("\(attacker.value)")
                                    .font(.system(size: 13, weight: .black, design: .monospaced))
                                    .monospacedDigit()
                            }
                            .foregroundStyle(Theme.danger)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Theme.danger.opacity(0.14))
                            .clipShape(Capsule())

                            PlayerSafetyMenu(
                                targetUid: attacker.key,
                                displayName: displayName,
                                contextLabel: "Player"
                            )
                        }
                        .tavernCard(cornerRadius: 16, padding: 12, accentColor: index == 0 ? Theme.kingdomGold : nil, showMoss: false)
                        .padding(.horizontal, 20)
                        .uberEntrance(index: min(index + 2, 7))
                        .uberScrollDepth()
                    }
                }
            }
        }
    }
}

// MARK: - Next Weekly World Boss Mini Herald Button (Replaces Old Top-Right Red Flame!)

private struct NextWorldBossHeraldButton: View {
    let nextBoss: WorldBossEntry
    let action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            TimelineView(.animation(minimumInterval: reduceMotion ? 1.0 : 1.0 / 30.0, paused: reduceMotion)) { timeline in
                let t = timeline.date.timeIntervalSinceReferenceDate
                let pulse = (sin(t * 3.0) + 1.0) * 0.5
                let floatY = reduceMotion ? 0.0 : CGFloat(sin(t * 2.4) * 2.2)

                ZStack {
                    // Rotating ominous elemental halo
                    Circle()
                        .stroke(
                            AngularGradient(
                                colors: [nextBoss.accentColor, Theme.kingdomGoldBright, nextBoss.secondaryColor, nextBoss.accentColor],
                                center: .center
                            ),
                            lineWidth: 2.2
                        )
                        .frame(width: 56, height: 56)
                        .rotationEffect(.degrees(reduceMotion ? 0 : t * 28.0))

                    // Mini Next-Boss Portrait
                    Image(nextBoss.avatarName)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 48, height: 48)
                        .clipShape(Circle())
                        .overlay(
                            Circle()
                                .stroke(Color.black.opacity(0.55), lineWidth: 1.5)
                        )
                }
                .offset(y: floatY)
                .shadow(color: nextBoss.accentColor.opacity(0.45 + pulse * 0.25), radius: 10)
                .overlay(alignment: .bottom) {
                    Text("NEXT")
                        .font(.system(size: 7.5, weight: .black, design: .monospaced))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(nextBoss.accentColor))
                        .overlay(Capsule().stroke(Color.black.opacity(0.7), lineWidth: 1))
                        .offset(y: 7)
                }
            }
            .frame(width: 58, height: 60)
        }
        .buttonStyle(TactileButtonStyle())
        .accessibilityLabel("Next World Boss: \(nextBoss.name). Tap to view all 18 World Bosses.")
    }
}

// MARK: - 18 Weekly World Bosses Animated Bestiary Sheet & Dossier

struct WorldBossBestiarySheet: View {
    let activeBossId: String
    let nextBossId: String

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var selectedBoss: WorldBossEntry? = nil

    private var isRussian: Bool { AppLanguageManager.shared.selectedOption.languageCode == "ru" }

    var body: some View {
        ZStack {
            // Deep Atmospheric Obsidian Codex Backdrop
            LinearGradient(
                colors: [Color(hex: "09080F"), Color(hex: "141020"), Color(hex: "0A0810")],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            if let detail = selectedBoss {
                WorldBossDossierDetailView(
                    boss: detail,
                    isActive: detail.id == activeBossId,
                    isNext: detail.id == nextBossId,
                    onBack: {
                        HapticManager.selection()
                        withAnimation(reduceMotion ? nil : .spring(response: 0.34, dampingFraction: 0.78)) {
                            selectedBoss = nil
                        }
                    }
                )
                .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .move(edge: .trailing).combined(with: .opacity)))
            } else {
                VStack(spacing: 0) {
                    // Header
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(isRussian ? "КОДЕКС МИРОВЫХ БОССОВ" : "WORLD TITAN BESTIARY")
                                .font(.system(size: 11, weight: .black, design: .monospaced))
                                .foregroundStyle(Theme.kingdomGoldBright)
                                .tracking(1.5)
                            Text(isRussian ? "18 Титанов · 1 новый каждую неделю" : "18 Colossal Titans · Weekly Rotation")
                                .font(.system(size: 20, weight: .black, design: .rounded))
                                .foregroundStyle(.white)
                        }
                        Spacer()
                        Button {
                            HapticManager.light()
                            dismiss()
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 14, weight: .black))
                                .foregroundStyle(.white)
                                .frame(width: 36, height: 36)
                                .background(Circle().fill(Color.white.opacity(0.10)))
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 20)
                    .padding(.bottom, 14)

                    ScrollView(showsIndicators: false) {
                        LazyVStack(spacing: 12) {
                            ForEach(Array(WorldBossCatalog.all.enumerated()), id: \.element.id) { idx, boss in
                                let isLive = boss.id == activeBossId
                                let isNext = boss.id == nextBossId
                                Button {
                                    HapticManager.medium()
                                    withAnimation(reduceMotion ? nil : .spring(response: 0.34, dampingFraction: 0.78)) {
                                        selectedBoss = boss
                                    }
                                } label: {
                                    HStack(spacing: 13) {
                                        ZStack {
                                            Image(boss.avatarName)
                                                .resizable()
                                                .scaledToFill()
                                                .frame(width: 62, height: 62)
                                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                                .overlay(
                                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                                        .stroke(boss.accentColor.opacity(isLive || isNext ? 0.95 : 0.45), lineWidth: isLive || isNext ? 2 : 1)
                                                )
                                                .shadow(color: boss.accentColor.opacity(0.35), radius: 6)
                                        }

                                        VStack(alignment: .leading, spacing: 4) {
                                            HStack(spacing: 6) {
                                                Text("W\(boss.weekSlot)")
                                                    .font(.system(size: 9, weight: .black, design: .monospaced))
                                                    .foregroundStyle(.black)
                                                    .padding(.horizontal, 6)
                                                    .padding(.vertical, 2)
                                                    .background(Capsule().fill(boss.accentColor))

                                                if isLive {
                                                    Text(isRussian ? "АКТИВЕН СЕЙЧАС" : "ACTIVE NOW")
                                                        .font(.system(size: 8.5, weight: .black, design: .monospaced))
                                                        .foregroundStyle(.white)
                                                        .padding(.horizontal, 6)
                                                        .padding(.vertical, 2)
                                                        .background(Capsule().fill(Theme.danger))
                                                } else if isNext {
                                                    Text(isRussian ? "СЛЕДУЮЩИЙ" : "ARRIVING NEXT")
                                                        .font(.system(size: 8.5, weight: .black, design: .monospaced))
                                                        .foregroundStyle(Color(hex: "1B1206"))
                                                        .padding(.horizontal, 6)
                                                        .padding(.vertical, 2)
                                                        .background(Capsule().fill(Theme.kingdomGoldBright))
                                                } else {
                                                    Text(boss.tierLabel)
                                                        .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                                                        .foregroundStyle(boss.accentColor)
                                                }
                                            }

                                            Text(boss.name)
                                                .font(.system(size: 15, weight: .black, design: .rounded))
                                                .foregroundStyle(.white)
                                                .lineLimit(1)

                                            HStack(spacing: 10) {
                                                HStack(spacing: 3) {
                                                    Image(systemName: "heart.fill")
                                                        .font(.system(size: 9))
                                                        .foregroundStyle(Theme.danger)
                                                    Text("\(boss.formattedHP) HP")
                                                        .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                                                        .foregroundStyle(Theme.textSecondary)
                                                        .monospacedDigit()
                                                }
                                                HStack(spacing: 3) {
                                                    Image(systemName: "bolt.fill")
                                                        .font(.system(size: 9))
                                                        .foregroundStyle(Theme.warning)
                                                    Text("\(boss.formattedDamage) DMG")
                                                        .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                                                        .foregroundStyle(Theme.warning)
                                                        .monospacedDigit()
                                                }
                                            }
                                        }

                                        Spacer(minLength: 4)

                                        Image(systemName: "chevron.right")
                                            .font(.system(size: 12, weight: .black))
                                            .foregroundStyle(boss.accentColor)
                                    }
                                    .padding(12)
                                    .background(
                                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                                            .fill(Color(hex: "14121E").opacity(0.92))
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                                            .stroke(
                                                isLive ? Theme.danger.opacity(0.75) : (isNext ? Theme.kingdomGoldBright.opacity(0.75) : boss.accentColor.opacity(0.28)),
                                                lineWidth: isLive || isNext ? 1.6 : 1
                                            )
                                    )
                                }
                                .buttonStyle(TactileButtonStyle())
                                .uberEntrance(index: min(idx, 7))
                            }
                        }
                        .padding(.horizontal, 18)
                        .padding(.bottom, 30)
                    }
                }
                .transition(.opacity)
            }
        }
    }
}

private struct WorldBossDossierDetailView: View {
    let boss: WorldBossEntry
    let isActive: Bool
    let isNext: Bool
    let onBack: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var isRussian: Bool { AppLanguageManager.shared.selectedOption.languageCode == "ru" }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 18) {
                HStack {
                    Button(action: onBack) {
                        HStack(spacing: 5) {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 12, weight: .black))
                            Text(isRussian ? "ВСЕ 18 БОССОВ" : "ALL 18 TITANS")
                                .font(.system(size: 11, weight: .black, design: .monospaced))
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(Capsule().fill(Color.white.opacity(0.10)))
                    }
                    Spacer()
                    Text(isActive ? (isRussian ? "АКТИВЕН" : "ACTIVE NOW") : (isNext ? (isRussian ? "НА СЛЕД. НЕДЕЛЕ" : "NEXT WEEK") : "WEEK \(boss.weekSlot) / 18"))
                        .font(.system(size: 10, weight: .black, design: .monospaced))
                        .foregroundStyle(isActive ? .white : (isNext ? Color(hex: "1B1206") : boss.accentColor))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(isActive ? Theme.danger : (isNext ? Theme.kingdomGoldBright : boss.accentColor.opacity(0.18))))
                }
                .padding(.horizontal, 20)
                .padding(.top, 18)

                // Large Animated Frameless World Boss Dossier Showcase
                TimelineView(.animation(minimumInterval: reduceMotion ? 1.0 : 1.0 / 30.0, paused: reduceMotion)) { timeline in
                    let t = timeline.date.timeIntervalSinceReferenceDate
                    let bob = reduceMotion ? 0.0 : CGFloat(sin(t * 2.2) * 5.0)
                    ZStack {
                        RadialGradient(
                            colors: [boss.accentColor.opacity(0.45), boss.secondaryColor.opacity(0.16), .clear],
                            center: .center,
                            startRadius: 8,
                            endRadius: 155
                        )
                        .frame(height: 245)

                        if !reduceMotion {
                            Canvas { ctx, sz in
                                for i in 0..<14 {
                                    let seed = Double(i) * 1.53
                                    let p = (t * 0.32 + seed).truncatingRemainder(dividingBy: 1.0)
                                    let x = sz.width * (0.14 + 0.72 * CGFloat((sin(seed * 3.1) + 1) * 0.5))
                                    let y = sz.height * (0.95 - CGFloat(p) * 0.88)
                                    let alpha = sin(p * .pi) * 0.8
                                    ctx.fill(
                                        Path(ellipseIn: CGRect(x: x - 2.2, y: y - 2.2, width: 4.4, height: 4.4)),
                                        with: .color(boss.accentColor.opacity(alpha))
                                    )
                                }
                            }
                            .frame(height: 245)
                            .allowsHitTesting(false)
                        }

                        Image(boss.avatarName)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 265, height: 235)
                            .clipped()
                            .mask(
                                RadialGradient(
                                    stops: [
                                        .init(color: .white, location: 0.0),
                                        .init(color: .white, location: 0.56),
                                        .init(color: .white.opacity(0.55), location: 0.80),
                                        .init(color: .clear, location: 1.0)
                                    ],
                                    center: UnitPoint(x: 0.5, y: 0.44),
                                    startRadius: 8,
                                    endRadius: 136
                                )
                            )
                            .offset(y: bob)
                            .shadow(color: boss.accentColor.opacity(0.58), radius: 24, y: 8)
                    }
                    .frame(height: 240)
                }

                VStack(spacing: 6) {
                    Text(boss.title)
                        .font(.system(size: 10.5, weight: .black, design: .monospaced))
                        .foregroundStyle(boss.accentColor)
                        .tracking(1.4)

                    Text(boss.name.uppercased())
                        .font(.system(size: 24, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)

                    Text("“\(boss.randomTaunt(isRussian: isRussian, seed: boss.weekSlot))”")
                        .font(.system(size: 13, weight: .semibold, design: .rounded).italic())
                        .foregroundStyle(Theme.kingdomGoldBright.opacity(0.92))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 24)
                }

                // Colossal World Boss Combat Stats
                HStack(spacing: 10) {
                    statBlock(title: isRussian ? "МИРОВОЕ HP" : "COLOSSAL HP", value: boss.formattedHP, color: Theme.danger, icon: "heart.fill")
                    statBlock(title: isRussian ? "УРОН РЕЙДА" : "RAID DAMAGE", value: boss.formattedDamage, color: Theme.warning, icon: "bolt.fill")
                }
                .padding(.horizontal, 20)

                // Lore Chronicle Card
                VStack(alignment: .leading, spacing: 8) {
                    Text(isRussian ? "ХРОНИКА ТИТАНА" : "TITAN CHRONICLE")
                        .font(.system(size: 10, weight: .black, design: .monospaced))
                        .foregroundStyle(Theme.kingdomGoldBright)
                        .tracking(1.2)
                    Text(boss.localizedLore(isRussian: isRussian))
                        .font(.system(size: 14, weight: .medium, design: .rounded))
                        .foregroundStyle(Theme.textPrimary.opacity(0.92))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .tavernCard(cornerRadius: 18, padding: 16, accentColor: boss.accentColor, showMoss: false)
                .padding(.horizontal, 20)

                // Signature Cataclysmic Ability & Counter Exercise
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Image(systemName: "sparkles")
                            .foregroundStyle(boss.accentColor)
                        Text(boss.signatureAbility.uppercased())
                            .font(.system(size: 12, weight: .black, design: .monospaced))
                            .foregroundStyle(boss.accentColor)
                    }

                    Text(boss.localizedEffect(isRussian: isRussian))
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)

                    Divider().background(Color.white.opacity(0.12))

                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(isRussian ? "УЯЗВИМОСТЬ (УПРАЖНЕНИЕ)" : "WEAKNESS EXERCISE")
                                .font(.system(size: 9, weight: .black, design: .monospaced))
                                .foregroundStyle(Theme.textMuted)
                            HStack(spacing: 6) {
                                CharacterClassGlyph(charClass: boss.weaknessClass, size: 15)
                                Text(LocalizedStringKey(boss.weaknessClass.primaryExercise.uppercased()))
                                    .font(.system(size: 14, weight: .black, design: .rounded))
                                    .foregroundStyle(boss.weaknessClass.themeColor)
                            }
                        }

                        Spacer()

                        VStack(alignment: .trailing, spacing: 3) {
                            Text(isRussian ? "НАГРАДА РЕЙДА" : "RAID BOUNTY")
                                .font(.system(size: 9, weight: .black, design: .monospaced))
                                .foregroundStyle(Theme.textMuted)
                            Text("+\(boss.xpReward) XP · +\(boss.goldReward) G")
                                .font(.system(size: 12, weight: .black, design: .monospaced))
                                .foregroundStyle(Theme.kingdomGoldBright)
                                .monospacedDigit()
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .tavernCard(cornerRadius: 18, padding: 16, accentColor: Theme.kingdomGold, showMoss: false)
                .padding(.horizontal, 20)
                .padding(.bottom, 32)
            }
        }
    }

    @ViewBuilder
    private func statBlock(title: String, value: String, color: Color, icon: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(color)
                Text(title)
                    .font(.system(size: 9.5, weight: .black, design: .monospaced))
                    .foregroundStyle(Theme.textMuted)
            }
            Text(value)
                .font(.system(size: 22, weight: .black, design: .rounded))
                .foregroundStyle(.white)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .tavernCard(cornerRadius: 16, padding: 14, accentColor: color, showMoss: false)
    }
}
