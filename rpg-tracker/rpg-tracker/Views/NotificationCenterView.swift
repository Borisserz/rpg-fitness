import SwiftUI

struct NotificationCenterView: View {
    @ObservedObject var notificationManager = NotificationManager.shared
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            AnimatedBackgroundView(backgroundType: .general, isAnimated: false)

            VStack(spacing: 0) {
                HStack {
                    Text("NOTIFICATIONS")
                        .font(.system(size: 19, weight: .black, design: .rounded))
                        .foregroundStyle(Theme.kingdomGoldBright)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)

                    Spacer()

                    if !notificationManager.inAppNotifications.filter({ !$0.isRead }).isEmpty {
                        Button(action: {
                            HapticManager.selection()
                            notificationManager.markAllAsRead()
                        }) {
                            Text("Mark All Read")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(Theme.kingdomGoldBright)
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                                .padding(.horizontal, 12)
                                .frame(minHeight: 44)
                                .background(Theme.kingdomGold.opacity(0.16))
                                .clipShape(Capsule())
                        }
                        .buttonStyle(TactileButtonStyle())
                    }

                    RPGCloseButton(action: { dismiss() }, biome: .tavernMoss)
                        .padding(.leading, 8)
                }
                .padding()
                .background(Theme.tavernWoodDark.opacity(0.95))

                if notificationManager.inAppNotifications.isEmpty {
                    VStack(spacing: 12) {
                        Spacer()
                        Image(systemName: "bell.slash.fill")
                            .font(.system(size: 46))
                            .foregroundStyle(Theme.textMuted)
                        Text("No notifications yet")
                            .font(.headline)
                            .foregroundStyle(Theme.textPrimary)
                        Text("Duels, friend requests & rewards will appear here.")
                            .font(.subheadline)
                            .foregroundStyle(Theme.textSecondary)
                            .multilineTextAlignment(.center)
                        Spacer()

                        #if DEBUG
                        Button(action: {
                            if let uid = FirebaseService.shared.currentCharacter?.id {
                                NotificationManager.sendInAppNotification(
                                    to: uid,
                                    title: "Test Reward!",
                                    message: "You received 100 gold from an anonymous admirer.",
                                    type: .reward
                                )
                            }
                        }) {
                            Text("Send Test Notification")
                                .font(.caption)
                                .foregroundStyle(Theme.textMuted)
                        }
                        .buttonStyle(TactileButtonStyle())
                        .padding(.bottom, 24)
                        #endif
                    }
                    .padding()
                } else {
                    List {
                        ForEach(notificationManager.inAppNotifications) { note in
                            NotificationCard(notification: note) {
                                dismiss()
                            }
                            .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button(role: .destructive) {
                                    withAnimation {
                                        NotificationManager.shared.deleteNotification(note)
                                    }
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                        }
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                }
            }
            .readableContainer()
        }
    }
}

struct NotificationCard: View {
    let notification: InAppNotification
    var onNavigate: (() -> Void)? = nil

    var body: some View {
        Button(action: {
            HapticManager.light()
            if !notification.isRead {
                NotificationManager.shared.markAsRead(notification)
            }
            if let type = notification.actionData?["type"] {
                if type == "duel" || type == "teamInvite" {
                    NotificationManager.shared.pendingChallengeTicketId = notification.actionData?["ticketId"]
                    NotificationManager.shared.pendingDeepLink = type
                    onNavigate?()
                } else if type == "friendRequest" {
                    NotificationManager.shared.pendingDeepLink = "friends"
                    onNavigate?()
                } else if type == "clan" || type == "clanWar" {
                    NotificationManager.shared.pendingDeepLink = "clan"
                    onNavigate?()
                }
            }
        }) {
            HStack(spacing: 14) {
                ZStack {
                    Circle()
                        .fill(colorForType(notification.type).opacity(0.18))
                        .frame(width: 44, height: 44)

                    Image(systemName: notification.type.iconName(actionData: notification.actionData))
                        .font(.title3)
                        .foregroundStyle(colorForType(notification.type))
                }

                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(notification.title)
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(notification.isRead ? Theme.textSecondary : Theme.textPrimary)
                            .lineLimit(2)

                        Spacer()

                        if !notification.isRead {
                            Circle()
                                .fill(Theme.danger)
                                .frame(width: 8, height: 8)
                        }
                    }

                    Text(notification.message)
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .multilineTextAlignment(.leading)

                    Text(timeAgoDisplay(notification.createdAt))
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(Theme.textMuted)
                        .padding(.top, 2)
                }
            }
            .tavernCard(
                cornerRadius: 16,
                padding: 14,
                accentColor: notification.isRead ? nil : colorForType(notification.type),
                showMoss: !notification.isRead
            )
        }
        .buttonStyle(TactileButtonStyle())
    }

    private func colorForType(_ type: NotificationType) -> Color {
        switch type {
        case .duel: return Theme.danger
        case .clan: return Theme.mossBright
        case .reward: return Theme.kingdomGoldBright
        case .system: return Theme.info
        }
    }

    private func timeAgoDisplay(_ date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        formatter.locale = AppLanguageManager.shared.currentLocale
        return formatter.localizedString(for: date, relativeTo: Date())
    }
}
