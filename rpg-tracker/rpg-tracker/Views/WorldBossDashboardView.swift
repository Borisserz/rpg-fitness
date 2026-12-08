import SwiftUI

struct WorldBossDashboardView: View {
    @ObservedObject var firebaseService = FirebaseService.shared
    @Binding var currentTab: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct WorldBossLaunchSnapshot: Identifiable {
        let id = UUID()
        let boss: WorldBoss
        let template: Boss
    }

    private enum WorldBossAlert: Identifiable {
        case lowEnergy
        case rateLimit

        var id: String {
            switch self {
            case .lowEnergy: return "lowEnergy"
            case .rateLimit: return "rateLimit"
            }
        }
    }

    @State private var activeBossLaunch: WorldBossLaunchSnapshot? = nil
    @State private var timedOutLoadingBoss = false
    @State private var activeAlert: WorldBossAlert? = nil
    @State private var loadTimeoutTask: Task<Void, Never>? = nil

    private let raidEnergyCost = 15

    var body: some View {
        ZStack {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 22) {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 6) {
                                UbernaturalPulseBeacon(color: Theme.danger, size: 7)
                                Text("GLOBAL SERVER RAID")
                                    .font(.system(size: 11, weight: .black, design: .monospaced))
                                    .foregroundStyle(Theme.danger)
                                    .tracking(1.4)
                            }

                            Text("WORLD BOSS")
                                .font(.system(size: 27, weight: .black, design: .rounded))
                                .foregroundStyle(Theme.textPrimary)

                            Text("Unite with all heroes to bring down the Titan")
                                .font(.system(.caption, design: .rounded))
                                .foregroundStyle(Theme.textSecondary)
                        }

                        Spacer()

                        Image(systemName: "flame.fill")
                            .font(.system(size: 22, weight: .bold))
                            .foregroundStyle(Theme.danger)
                            .frame(width: 48, height: 48)
                            .tavernCard(cornerRadius: 15, padding: 0, accentColor: Theme.danger, showMoss: false)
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
                            Text("The realm is between global raid cycles. A new World Boss spawns shortly.")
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
                .padding(.bottom, 160)
                .readableContainer()
            }
        }
        .fullScreenCover(item: $activeBossLaunch) { launch in
            WorldBossBattleView(worldBoss: launch.boss, template: launch.template)
        }
        .alert(
            activeAlert == .rateLimit ? "Hourly Raid Limit Reached" : "Not Enough Energy",
            isPresented: Binding(
                get: { activeAlert != nil },
                set: { if !$0 { activeAlert = nil } }
            ),
            presenting: activeAlert
        ) { alert in
            switch alert {
            case .lowEnergy:
                Button("Go to Training") {
                    activeAlert = nil
                    currentTab = 1
                }
                Button("Cancel", role: .cancel) { activeAlert = nil }
            case .rateLimit:
                Button("OK", role: .cancel) { activeAlert = nil }
            }
        } message: { alert in
            switch alert {
            case .lowEnergy:
                Text("World Boss Raids cost \(raidEnergyCost) Energy. Complete reps in Training or wait for passive regen to recharge.")
            case .rateLimit:
                Text("You have reached the hourly limit of \(Character.worldBossAttacksPerHour) World Boss raids. Come back soon for the next window.")
            }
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
        let fallbackTemplate = Boss(id: boss.bossTemplateId, name: "World Titan", description: "Global raid boss.", difficulty: .epic, maxHealth: boss.maxHealth, currentHealth: boss.currentHealth, attackPower: 35, avatarName: "boss_dark_lord", isGlobalWorldBoss: true, attackInterval: 4.0, xpReward: 500, goldReward: 250, lootDropChance: 0.5, possibleLootRarity: [.epic, .legendary])
        let template = Boss.templates.first { $0.id == boss.bossTemplateId } ?? Boss.templates.last ?? fallbackTemplate
        let hpProgress = max(0.0, min(1.0, Double(boss.currentHealth) / Double(max(1, boss.maxHealth))))
        let currentEnergy = firebaseService.currentCharacter?.energy ?? 0

        VStack(spacing: 18) {
            VStack(spacing: 18) {
                ZStack {
                    UbernaturalOrbitalAura(
                        primaryColor: Theme.danger,
                        secondaryColor: Theme.kingdomGoldBright,
                        diameter: 168,
                        lineWidth: 2.2
                    )

                    Image(template.avatarName)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 150, height: 150)
                        .clipShape(Circle())
                        .overlay(
                            Circle().stroke(
                                LinearGradient(
                                    colors: [Theme.danger, Theme.kingdomGoldBright, Theme.danger],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                lineWidth: 3
                            )
                        )
                }

                VStack(spacing: 6) {
                    Text(AppLanguageManager.shared.localized(template.name).uppercased())
                        .font(.system(size: 22, weight: .black, design: .rounded))
                        .foregroundStyle(Theme.textPrimary)

                    Text(LocalizedStringKey(template.description))
                        .font(.system(.caption, design: .rounded))
                        .foregroundStyle(Theme.textSecondary)
                        .multilineTextAlignment(.center)
                }

                VStack(spacing: 7) {
                    HStack {
                        Text("GLOBAL HP")
                            .font(.system(size: 11, weight: .black, design: .monospaced))
                            .foregroundStyle(Theme.danger)
                        Spacer()
                        Text("\(boss.currentHealth) / \(boss.maxHealth) (\(Int(hpProgress * 100))%)")
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundStyle(Theme.textPrimary)
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.72)
                            .contentTransition(.numericText())
                    }

                    CombatHealthBarView(
                        currentHP: boss.currentHealth,
                        maxHP: max(1, boss.maxHealth),
                        colors: [Theme.danger, Color(hex: "F97316")],
                        height: 12,
                        showCriticalPulse: hpProgress < 0.25
                    )
                }

                let remainingAttacks = firebaseService.currentCharacter?.worldBossAttacksRemaining() ?? Character.worldBossAttacksPerHour

                HStack(spacing: 12) {
                    HStack(spacing: 5) {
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
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    }
                    .foregroundStyle(remainingAttacks > 0 ? Theme.textSecondary : Theme.warning)

                    HStack(spacing: 4) {
                        Image(systemName: "bolt.fill")
                            .font(.system(size: 11, weight: .bold))
                        Text("\(currentEnergy)/\(raidEnergyCost) EN")
                            .font(.system(size: 10, weight: .black, design: .monospaced))
                            .monospacedDigit()
                    }
                    .foregroundStyle(currentEnergy >= raidEnergyCost ? Theme.kingdomGoldBright : Theme.danger)
                }

                Button(action: {
                    guard activeBossLaunch == nil else { return }
                    if remainingAttacks <= 0 {
                        HapticManager.warning()
                        activeAlert = .rateLimit
                    } else if currentEnergy >= raidEnergyCost {
                        HapticManager.heavy()
                        activeBossLaunch = WorldBossLaunchSnapshot(boss: boss, template: template)
                    } else {
                        HapticManager.warning()
                        activeAlert = .lowEnergy
                    }
                }) {
                    HStack(spacing: 8) {
                        Image(systemName: "bolt.fill")
                        Text("ENTER BOSS RAID · \(raidEnergyCost) EN")
                            .lineLimit(1)
                            .minimumScaleFactor(0.72)
                    }
                }
                .buttonStyle(KingdomGoldButtonStyle())
            }
            .royalCard(cornerRadius: 24, padding: 20, accentColor: Theme.danger)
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
        let fallbackTemplate = Boss(id: boss.bossTemplateId, name: "World Titan", description: "Global raid boss.", difficulty: .epic, maxHealth: boss.maxHealth, currentHealth: boss.currentHealth, attackPower: 35, avatarName: "boss_dark_lord", isGlobalWorldBoss: true, attackInterval: 4.0, xpReward: 500, goldReward: 250, lootDropChance: 0.5, possibleLootRarity: [.epic, .legendary])
        let template = Boss.templates.first { $0.id == boss.bossTemplateId } ?? Boss.templates.last ?? fallbackTemplate

        VStack(spacing: 18) {
            VStack(spacing: 14) {
                Image(systemName: "crown.fill")
                    .font(.system(size: 52))
                    .foregroundStyle(Theme.kingdomGoldBright)

                Text("\(AppLanguageManager.shared.localized(template.name).uppercased()) SLAIN!")
                    .font(.system(.title2, design: .rounded).weight(.black))
                    .foregroundStyle(Theme.textPrimary)

                Text("The global threat has fallen. Rewards have been distributed — a stronger Titan approaches.")
                    .font(.system(.subheadline, design: .rounded))
                    .foregroundStyle(Theme.textSecondary)
                    .multilineTextAlignment(.center)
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
            let allSortedAttackers = boss.topAttackers
                .filter { !BlockedUsersStore.isBlocked($0.key) }
                .sorted { $0.value > $1.value }
            let topTenAttackers = Array(allSortedAttackers.prefix(10))
            let myUid = firebaseService.currentCharacter?.id
            let myRankIndex = myUid.flatMap { uid in allSortedAttackers.firstIndex(where: { $0.key == uid }) }

            if topTenAttackers.isEmpty {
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
                    ForEach(Array(topTenAttackers.enumerated()), id: \.element.key) { index, attacker in
                        worldBossAttackerRow(
                            rank: index + 1,
                            uid: attacker.key,
                            damage: attacker.value,
                            globalChars: globalChars
                        )
                        .uberEntrance(index: min(index + 2, 7))
                        .uberScrollDepth()
                    }

                    // If current hero dealt damage and is ranked #11+, show their own rank card below Top 10
                    if let idx = myRankIndex, idx >= 10, let uid = myUid {
                        let myDamage = allSortedAttackers[idx].value
                        VStack(alignment: .leading, spacing: 6) {
                            Text("YOUR RANKING")
                                .font(.system(size: 10, weight: .black, design: .monospaced))
                                .foregroundStyle(Theme.textSecondary)
                                .tracking(1.4)
                                .padding(.horizontal, 24)
                                .padding(.top, 4)

                            worldBossAttackerRow(
                                rank: idx + 1,
                                uid: uid,
                                damage: myDamage,
                                globalChars: globalChars
                            )
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func worldBossAttackerRow(rank: Int, uid: String, damage: Int, globalChars: [Character]) -> some View {
        let isMe = uid == firebaseService.currentCharacter?.id
        let resolved: Character? = isMe
            ? firebaseService.currentCharacter
            : (firebaseService.worldBossAttackers[uid] ?? globalChars.first(where: { $0.id == uid }))
        let displayName = resolved?.username ?? AppLanguageManager.shared.localizedFormat("Hero #%@", String(uid.prefix(4)).uppercased())
        let rankColor: Color = rank == 1 ? Theme.kingdomGoldBright : (rank == 2 ? Theme.cyan : (rank == 3 ? Color(hex: "FB923C") : Theme.textSecondary))

        HStack(spacing: 11) {
            Text("#\(rank)")
                .font(.system(size: 13, weight: .black, design: .monospaced))
                .foregroundStyle(isMe ? Theme.kingdomGoldBright : rankColor)
                .frame(width: 34, alignment: .leading)
                .monospacedDigit()

            LeaderboardPlayerAvatar(
                avatarName: resolved?.avatarName,
                characterClass: resolved?.selectedClass ?? .swordsman,
                rank: rank,
                isMe: isMe,
                size: 36
            )

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Text(displayName)
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(isMe ? Theme.kingdomGoldBright : Theme.textPrimary)
                        .lineLimit(1)
                    if isMe {
                        Text("YOU")
                            .font(.system(size: 8, weight: .black, design: .monospaced))
                            .foregroundStyle(Color(hex: "1B1206"))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(Theme.kingdomGoldBright)
                            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                    }
                }

                if let cls = resolved {
                    Text("\(AppLanguageManager.shared.localized("LVL")) \(cls.level) · \(cls.selectedClass.localizedName)")
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .foregroundStyle(cls.selectedClass.themeColor)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 6)

            HStack(spacing: 4) {
                Image(systemName: "flame.fill")
                    .font(.system(size: 10))
                Text("\(damage)")
                    .font(.system(size: 13, weight: .black, design: .monospaced))
                    .monospacedDigit()
            }
            .foregroundStyle(Theme.danger)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Theme.danger.opacity(0.14))
            .clipShape(Capsule())

            if !isMe {
                PlayerSafetyMenu(
                    targetUid: uid,
                    displayName: displayName,
                    contextLabel: "Player"
                )
            }
        }
        .tavernCard(
            cornerRadius: 16,
            padding: 12,
            accentColor: isMe ? Theme.kingdomGoldBright : (rank == 1 ? Theme.kingdomGold : nil),
            showMoss: false
        )
        .padding(.horizontal, 20)
    }
}
