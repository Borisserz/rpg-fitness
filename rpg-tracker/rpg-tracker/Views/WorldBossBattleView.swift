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
                        FirebaseService.shared.attackWorldBoss(reps: result.repsCompleted)
                        withAnimation(.easeInOut(duration: 0.45)) {
                            raidResult = result
                            phase = .result
                        }
                    },
                    onExit: { partialDamage in
                        if partialDamage > 0 {
                            FirebaseService.shared.attackWorldBoss(reps: partialDamage)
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
