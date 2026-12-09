import SwiftUI

struct WorldBossBattleView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var phase: BossRaidPhase = .fighting
    @State private var raidResult: BossRaidResult? = nil
    @State private var isSubmittingDamage: Bool = false
    @State private var hasSubmittedStrike: Bool = false
    @State private var pendingRetryReps: Int? = nil
    @State private var pendingBossMaxHP: Int = 1000
    @State private var submitErrorMessage: String? = nil

    let worldBoss: WorldBoss
    let template: Boss
    let selectedClass: CharacterClass = FirebaseService.shared.currentCharacter?.selectedClass ?? .swordsman

    var raidBoss: RaidBoss {
        let bossHP = max(1000, worldBoss.currentHealth)
        let scaledAttack = max(5, template.attackPower / 10)

        return RaidBoss(
            id: worldBoss.id,
            name: template.name,
            title: "GLOBAL THREAT",
            imageName: template.avatarName,
            maxHP: bossHP,
            attackPower: scaledAttack,
            attackInterval: template.attackInterval,
            element: .dark,
            xpReward: template.xpReward,
            goldReward: template.goldReward,
            description: template.description
        )
    }

    var body: some View {
        ZStack {
            switch phase {
            case .selection:
                Color.black.ignoresSafeArea()

            case .fighting:
                BossRaidCameraView(
                    boss: raidBoss,
                    characterClass: selectedClass,
                    isWorldBoss: true,
                    onComplete: { result in
                        submitWorldBossStrike(reps: result.repsCompleted, bossMaxHP: result.bossMaxHP)
                    },
                    onExit: { partialReps in
                        if partialReps > 0 {
                            submitWorldBossStrike(reps: partialReps, bossMaxHP: raidBoss.maxHP)
                        } else {
                            dismiss()
                        }
                    }
                )
                .transition(.opacity)

            case .result:
                if let result = raidResult {
                    BossRaidResultScreen(
                        result: result,
                        boss: raidBoss,
                        characterClass: selectedClass,
                        isWorldBoss: true,
                        onPlayAgain: {
                            dismiss()
                        },
                        onExit: {
                            dismiss()
                        }
                    )
                    .transition(.opacity)
                }
            }

            if isSubmittingDamage {
                ZStack {
                    Color.black.opacity(0.75).ignoresSafeArea()
                    VStack(spacing: 14) {
                        ProgressView()
                            .tint(Theme.kingdomGoldBright)
                            .scaleEffect(1.3)
                        Text("RECORDING WORLD BOSS STRIKE...")
                            .font(.system(.caption, design: .monospaced).weight(.bold))
                            .foregroundStyle(Theme.textPrimary)
                    }
                    .padding(24)
                    .tavernCard(cornerRadius: 16, padding: 0, accentColor: Theme.kingdomGold, showMoss: false)
                }
            } else if let err = submitErrorMessage, let repsToRetry = pendingRetryReps {
                ZStack {
                    Color.black.opacity(0.86).ignoresSafeArea()
                    VStack(spacing: 16) {
                        Image(systemName: "wifi.exclamationmark")
                            .font(.system(size: 38, weight: .bold))
                            .foregroundStyle(Theme.danger)
                        Text("COULDN'T RECORD STRIKE")
                            .font(.system(size: 18, weight: .black, design: .monospaced))
                            .foregroundStyle(Theme.textPrimary)
                        Text(err)
                            .font(.subheadline)
                            .foregroundStyle(Theme.textSecondary)
                            .multilineTextAlignment(.center)
                        Button("RETRY SUBMIT") {
                            HapticManager.medium()
                            submitWorldBossStrike(reps: repsToRetry, bossMaxHP: pendingBossMaxHP)
                        }
                        .buttonStyle(KingdomGoldButtonStyle())
                        .disabled(isSubmittingDamage)
                        Button("BACK TO WORLD BOSS") {
                            dismiss()
                        }
                        .buttonStyle(RPGSecondaryButtonStyle(accentColor: Theme.textSecondary, biome: .tavernMoss))
                    }
                    .padding(24)
                    .tavernCard(cornerRadius: 18, padding: 0, accentColor: Theme.danger, showMoss: false)
                    .padding(.horizontal, 24)
                    .readableContainer(maxWidth: 440)
                }
            }
        }
        .hideNavigationBar()
    }

    private func submitWorldBossStrike(reps: Int, bossMaxHP: Int) {
        guard reps > 0 else {
            dismiss()
            return
        }
        guard !isSubmittingDamage, !hasSubmittedStrike else { return }
        hasSubmittedStrike = true
        isSubmittingDamage = true
        submitErrorMessage = nil
        pendingRetryReps = reps
        pendingBossMaxHP = bossMaxHP

        let creditedReps = min(reps, 80)
        FirebaseService.shared.attackWorldBoss(reps: creditedReps) { outcome in
            isSubmittingDamage = false
            if let outcome, outcome.damage > 0 {
                pendingRetryReps = nil
                raidResult = BossRaidResult(
                    victory: true,
                    repsCompleted: creditedReps,
                    damageDealt: outcome.damage,
                    bossMaxHP: bossMaxHP,
                    xpEarned: outcome.consolationXp,
                    goldEarned: outcome.consolationGold,
                    graceWindow: outcome.graceWindow
                )
                withAnimation(.easeInOut(duration: 0.4)) {
                    phase = .result
                }
            } else {
                hasSubmittedStrike = false
                submitErrorMessage = FirebaseService.shared.lastActionError
                    ?? AppLanguageManager.shared.localized("Could not record World Boss damage. Check your connection.")
            }
        }
    }
}
