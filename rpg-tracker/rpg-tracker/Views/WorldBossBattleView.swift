import SwiftUI

struct WorldBossBattleView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var phase: BossRaidPhase = .fighting
    @State private var raidResult: BossRaidResult? = nil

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
                        let initialResult = BossRaidResult(
                            victory: result.repsCompleted > 0,
                            repsCompleted: result.repsCompleted,
                            damageDealt: result.damageDealt,
                            bossMaxHP: result.bossMaxHP,
                            xpEarned: 0,
                            goldEarned: 0
                        )
                        withAnimation(.easeInOut(duration: 0.45)) {
                            raidResult = initialResult
                            phase = .result
                        }
                        FirebaseService.shared.attackWorldBoss(reps: result.repsCompleted) { serverDamage in
                            guard let serverDamage, serverDamage > 0 else { return }
                            raidResult = BossRaidResult(
                                victory: result.repsCompleted > 0,
                                repsCompleted: result.repsCompleted,
                                damageDealt: serverDamage,
                                bossMaxHP: result.bossMaxHP,
                                xpEarned: 0,
                                goldEarned: 0
                            )
                        }
                    },
                    onExit: { partialReps in
                        if partialReps > 0 {
                            FirebaseService.shared.attackWorldBoss(reps: partialReps)
                        }
                        dismiss()
                    }
                )
                .transition(.opacity)
                .ignoresSafeArea()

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
        }
        .hideNavigationBar()
    }
}
