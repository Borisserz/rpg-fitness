import SwiftUI

struct WorldBossDashboardView: View {
    @ObservedObject var firebaseService = FirebaseService.shared
    @Binding var currentTab: Int
    @State private var showingBattleArena = false
    @State private var bossPulse = false

    var body: some View {
        ZStack {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 22) {
                    // Header
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 6) {
                                Circle()
                                    .fill(Theme.danger)
                                    .frame(width: 7, height: 7)
                                    .glow(color: Theme.danger, radius: 5)
                                Text("GLOBAL SERVER RAID")
                                    .font(.system(size: 10, weight: .black, design: .monospaced))
                                    .foregroundColor(Theme.danger)
                                    .tracking(1.6)
                            }

                            Text("WORLD BOSS")
                                .font(.system(size: 27, weight: .black, design: .rounded))
                                .foregroundColor(Theme.textPrimary)
                                .glow(color: Theme.danger.opacity(0.45), radius: 10)

                            Text("Unite with all heroes to bring down the Titan")
                                .font(.system(.caption, design: .rounded))
                                .foregroundColor(Theme.textSecondary)
                        }

                        Spacer()

                        Image(systemName: "flame.fill")
                            .font(.system(size: 24, weight: .bold))
                            .foregroundColor(Theme.danger)
                            .frame(width: 48, height: 48)
                            .background(ObsidianSurfaceBackground(cornerRadius: 15, accentColor: Theme.danger, opacity: 0.9))
                            .glow(color: Theme.danger.opacity(0.4), radius: 8)
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 18)

                    if let boss = firebaseService.activeWorldBoss {
                        if boss.isActive {
                            activeBossView(boss: boss)
                        } else {
                            defeatedBossView(boss: boss)
                        }
                    } else {
                        VStack(spacing: 16) {
                            ProgressView()
                                .tint(Theme.danger)
                            Text("Summoning World Boss...")
                                .font(.system(.subheadline, design: .monospaced))
                                .foregroundColor(Theme.textSecondary)
                        }
                        .frame(height: 280)
                        .frame(maxWidth: .infinity)
                        .obsidianCard(cornerRadius: 22, accentColor: Theme.danger)
                        .padding(.horizontal, 20)
                    }
                }
                .padding(.bottom, 115)
            }
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 2.0).repeatForever(autoreverses: true)) {
                bossPulse = true
            }
        }
        .fullScreenCover(isPresented: $showingBattleArena) {
            if let boss = firebaseService.activeWorldBoss {
                let template = Boss.templates.first { $0.id == boss.bossTemplateId } ?? Boss.templates.last!
                WorldBossBattleView(worldBoss: boss, template: template)
            } else {
                Text("Summoning Boss...")
                    .onTapGesture { showingBattleArena = false }
            }
        }
    }

    @ViewBuilder
    private func activeBossView(boss: WorldBoss) -> some View {
        let template = Boss.templates.first { $0.id == boss.bossTemplateId } ?? Boss.templates.last!
        let hpProgress = max(0.0, min(1.0, Double(boss.currentHealth) / Double(max(1, boss.maxHealth))))
        let currentEnergy = firebaseService.currentCharacter?.energy ?? 0

        VStack(spacing: 18) {
            // Hero Boss Encounter Card
            VStack(spacing: 18) {
                ZStack {
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [Theme.danger.opacity(bossPulse ? 0.35 : 0.16), Color.clear],
                                center: .center,
                                startRadius: 20,
                                endRadius: 96
                            )
                        )
                        .frame(width: 192, height: 192)
                        .scaleEffect(bossPulse ? 1.07 : 0.94)

                    Image(template.avatarName)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 152, height: 152)
                        .clipShape(Circle())
                        .overlay(
                            Circle().stroke(
                                LinearGradient(
                                    colors: [Theme.danger, Theme.gold, Theme.danger],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                lineWidth: 3
                            )
                        )
                        .shadow(color: Theme.danger.opacity(0.6), radius: 18, x: 0, y: 8)
                }

                VStack(spacing: 6) {
                    Text(template.name.uppercased())
                        .font(.system(size: 22, weight: .black, design: .rounded))
                        .foregroundColor(Theme.textPrimary)

                    Text(template.description)
                        .font(.system(.caption, design: .rounded))
                        .foregroundColor(Theme.textSecondary)
                        .multilineTextAlignment(.center)
                }

                // Boss Global Health Bar
                VStack(spacing: 7) {
                    HStack {
                        Text("GLOBAL HP")
                            .font(.system(size: 10, weight: .black, design: .monospaced))
                            .foregroundColor(Theme.danger)
                            .tracking(1)
                        Spacer()
                        Text("\(boss.currentHealth) / \(boss.maxHealth) (\(Int(hpProgress * 100))%)")
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundColor(Theme.textPrimary)
                    }

                    RPGAnimatedProgressBar(
                        progress: hpProgress,
                        colors: [Theme.danger, Color(hex: "F97316")],
                        height: 12
                    )
                }

                // Attack Boss Button
                Button(action: {
                    HapticManager.heavy()
                    _ = firebaseService.consumeEnergy(amount: min(15, currentEnergy))
                    showingBattleArena = true
                }) {
                    HStack(spacing: 8) {
                        Image(systemName: "bolt.fill")
                            .font(.system(size: 15, weight: .bold))
                        Text("ENTER BOSS RAID · \(min(15, currentEnergy)) EN")
                            .lineLimit(1)
                            .tracking(0.8)
                    }
                }
                .buttonStyle(
                    RPGPrimaryButtonStyle(
                        colors: [Theme.danger, Color(hex: "DC2626")],
                        cornerRadius: 16,
                        textColor: .white,
                        verticalPadding: 15
                    )
                )
            }
            .obsidianCard(cornerRadius: 24, padding: 20, accentColor: Theme.danger)
            .dndBorder(color: Theme.danger.opacity(0.5), length: 16, lineWidth: 1.6)
            .padding(.horizontal, 20)

            leaderboardView(boss: boss)
        }
    }

    @ViewBuilder
    private func defeatedBossView(boss: WorldBoss) -> some View {
        let template = Boss.templates.first { $0.id == boss.bossTemplateId } ?? Boss.templates.last!

        VStack(spacing: 18) {
            VStack(spacing: 14) {
                Image(systemName: "crown.fill")
                    .font(.system(size: 54))
                    .foregroundColor(Theme.gold)
                    .glow(color: Theme.gold, radius: 14)

                Text("\(template.name.uppercased()) SLAIN!")
                    .font(.system(.title2, design: .rounded).weight(.black))
                    .foregroundColor(Theme.textPrimary)

                Text("The global threat has fallen. Rewards have been distributed — a stronger Titan approaches.")
                    .font(.system(.subheadline, design: .rounded))
                    .foregroundColor(Theme.textSecondary)
                    .multilineTextAlignment(.center)
            }
            .obsidianCard(cornerRadius: 24, padding: 24, accentColor: Theme.gold)
            .padding(.horizontal, 20)

            leaderboardView(boss: boss)
        }
    }

    @ViewBuilder
    private func leaderboardView(boss: WorldBoss) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Image(systemName: "trophy.fill")
                    .foregroundColor(Theme.gold)
                    .font(.caption)
                Text("TOP DAMAGE DEALERS")
                    .font(.system(size: 12, weight: .black, design: .monospaced))
                    .foregroundColor(Theme.textPrimary)
                    .tracking(1.2)
            }
            .padding(.horizontal, 20)

            let sortedAttackers = Array(boss.topAttackers.sorted { $0.value > $1.value }.prefix(10))

            if sortedAttackers.isEmpty {
                VStack(spacing: 8) {
                    Text("No strikes recorded yet")
                        .font(.system(.subheadline, design: .rounded).weight(.bold))
                        .foregroundColor(Theme.textPrimary)
                    Text("Be the first hero to land a blow!")
                        .font(.caption)
                        .foregroundColor(Theme.textSecondary)
                }
                .frame(maxWidth: .infinity)
                .obsidianCard(cornerRadius: 18, padding: 20)
                .padding(.horizontal, 20)
            } else {
                let globalChars = firebaseService.leaderboards.values.flatMap { $0 }
                VStack(spacing: 10) {
                    ForEach(Array(sortedAttackers.enumerated()), id: \.element.key) { index, attacker in
                        let resolved = firebaseService.worldBossAttackers[attacker.key]
                            ?? globalChars.first(where: { $0.id == attacker.key })
                        let displayName = resolved?.username ?? "Hero #\(attacker.key.prefix(4).uppercased())"
                        let rankColor: Color = index == 0 ? Theme.gold : (index == 1 ? Theme.cyan : (index == 2 ? Color(hex: "FB923C") : Theme.textSecondary))

                        HStack(spacing: 12) {
                            Text("#\(index + 1)")
                                .font(.system(size: 14, weight: .black, design: .monospaced))
                                .foregroundColor(rankColor)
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
                                    Image(systemName: resolved?.selectedClass.iconName ?? "shield.lefthalf.filled")
                                        .font(.system(size: 14, weight: .bold))
                                        .foregroundColor(resolved?.selectedClass.themeColor ?? Theme.danger)
                                }
                            }
                            .overlay(Circle().stroke(rankColor.opacity(index < 3 ? 0.7 : 0.2), lineWidth: 1.5))

                            VStack(alignment: .leading, spacing: 2) {
                                Text(displayName)
                                    .font(.system(size: 14, weight: .bold, design: .rounded))
                                    .foregroundColor(Theme.textPrimary)
                                    .lineLimit(1)

                                if let cls = resolved {
                                    Text("LVL \(cls.level) · \(cls.selectedClass.rawValue)")
                                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                                        .foregroundColor(cls.selectedClass.themeColor)
                                }
                            }

                            Spacer()

                            HStack(spacing: 4) {
                                Image(systemName: "flame.fill")
                                    .font(.system(size: 10))
                                Text("\(attacker.value)")
                                    .font(.system(size: 13, weight: .black, design: .monospaced))
                            }
                            .foregroundColor(Theme.danger)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Theme.danger.opacity(0.14))
                            .clipShape(Capsule())
                        }
                        .obsidianCard(cornerRadius: 16, padding: 12, accentColor: index == 0 ? Theme.gold : nil)
                        .padding(.horizontal, 20)
                    }
                }
            }
        }
    }
}
