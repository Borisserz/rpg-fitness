import SwiftUI

struct ClanSettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var viewModel: ClanVM
    @ObservedObject private var firebaseService = FirebaseService.shared
    let clan: Clan

    private var liveClan: Clan {
        viewModel.userClan ?? clan
    }

    @State private var memberToKick: ClanMember? = nil
    @State private var showDisbandConfirm: Bool = false

    var body: some View {
        ZStack {
            AnimatedBackgroundView(backgroundType: .clanHall, isAnimated: false)

            VStack(spacing: 16) {
                HStack {
                    Text("CLAN SETTINGS")
                        .font(.system(.title2, design: .monospaced).weight(.black))
                        .foregroundStyle(Theme.kingdomGoldBright)

                    Spacer()

                    RPGCloseButton(action: { dismiss() }, biome: .royalKingdom)
                }
                .padding(.horizontal)
                .padding(.top, 16)

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 24) {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("MANAGE MEMBERS")
                                .font(.system(.subheadline, design: .monospaced).weight(.bold))
                                .foregroundStyle(Theme.textSecondary)
                                .padding(.horizontal)

                            let _ = firebaseService.blockedUsersRevision
                            ForEach(liveClan.members) { member in
                                let isBlocked = BlockedUsersStore.isBlocked(member.id)
                                let displayName = isBlocked ? AppLanguageManager.shared.localized("Blocked Player") : member.username
                                HStack {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(displayName)
                                            .font(.system(.body, design: .monospaced).weight(.bold))
                                            .foregroundStyle(isBlocked ? Theme.textMuted : Theme.textPrimary)
                                        Text("\(AppLanguageManager.shared.localized("LVL")) \(member.level) • \(AppLanguageManager.shared.localized(member.characterClass.rawValue))")
                                            .font(.caption)
                                            .foregroundStyle(Theme.textSecondary)
                                    }

                                    Spacer()

                                    if member.role == .leader {
                                        Text("Leader")
                                            .font(.caption.weight(.bold))
                                            .foregroundStyle(Theme.kingdomGoldBright)
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 5)
                                            .background(Theme.kingdomGold.opacity(0.16))
                                            .clipShape(Capsule())
                                    } else {
                                        Button(action: {
                                            HapticManager.warning()
                                            memberToKick = member
                                        }) {
                                            Text("KICK")
                                                .font(.system(.caption, design: .monospaced).weight(.bold))
                                                .foregroundStyle(.white)
                                                .padding(.horizontal, 14)
                                                .frame(minHeight: 44)
                                                .background(Theme.danger)
                                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                        }
                                        .buttonStyle(TactileButtonStyle())
                                    }
                                }
                                .tavernCard(cornerRadius: 14, padding: 14, accentColor: member.characterClass.themeColor, showMoss: false)
                                .padding(.horizontal)
                            }
                        }

                        VStack(alignment: .leading, spacing: 12) {
                            Text("DANGER ZONE")
                                .font(.system(.subheadline, design: .monospaced).weight(.bold))
                                .foregroundStyle(Theme.danger)
                                .padding(.horizontal)

                            Button(action: {
                                HapticManager.warning()
                                showDisbandConfirm = true
                            }) {
                                HStack {
                                    Image(systemName: "xmark.bin.fill")
                                    Text("DISBAND CLAN")
                                }
                            }
                            .buttonStyle(RPGSecondaryButtonStyle(accentColor: Theme.danger, biome: .tavernMoss))
                            .padding(.horizontal)
                        }
                    }
                    .padding(.bottom, 40)
                    .readableContainer()
                }
            }
        }
        .alert(
            "Kick \(memberToKick.map { BlockedUsersStore.isBlocked($0.id) ? "Blocked Player" : $0.username } ?? "Member")?",
            isPresented: Binding(
                get: { memberToKick != nil },
                set: { if !$0 { memberToKick = nil } }
            )
        ) {
            Button("Kick Member", role: .destructive) {
                if let member = memberToKick {
                    viewModel.kickMember(memberId: member.id)
                    HapticManager.medium()
                }
                memberToKick = nil
            }
            Button("Cancel", role: .cancel) { memberToKick = nil }
        } message: {
            Text("They will be removed from \(clan.name) immediately.")
        }
        .alert("Disband Clan?", isPresented: $showDisbandConfirm) {
            Button("Disband Forever", role: .destructive) {
                viewModel.disbandClan()
                HapticManager.heavy()
                dismiss()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("All clan members will be removed and clan progress will be permanently erased.")
        }
    }
}
