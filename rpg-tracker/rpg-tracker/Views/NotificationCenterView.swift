import SwiftUI

struct NotificationCenterView: View {
    @ObservedObject var notificationManager = NotificationManager.shared
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            AnimatedBackgroundView(backgroundType: .general)

            VStack(spacing: 0) {
                // Header
                HStack {
                    Text("NOTIFICATIONS")
                        .font(.system(size: 19, weight: .black, design: .rounded))
                        .foregroundColor(Theme.textPrimary)

                    Spacer()

                    if !notificationManager.inAppNotifications.filter({ !$0.isRead }).isEmpty {
                        Button(action: {
                            HapticManager.selection()
                            notificationManager.markAllAsRead()
                        }) {
                            Text("Mark All Read")
                                .font(.caption.weight(.bold))
                                .foregroundColor(Theme.cyan)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(Theme.cyan.opacity(0.15))
                                .clipShape(Capsule())
                        }
                        .buttonStyle(TactileButtonStyle())
                    }

                    RPGCloseButton(action: { dismiss() })
                        .padding(.leading, 8)
                }
                .padding()
                .background(ObsidianSurfaceBackground(cornerRadius: 0, opacity: 0.92))

                // List
                if notificationManager.inAppNotifications.isEmpty {
                    VStack(spacing: 12) {
                        Spacer()
                        Image(systemName: "bell.slash.fill")
                            .font(.system(size: 46))
                            .foregroundColor(Theme.textMuted.opacity(0.6))
                        Text("No notifications yet")
                            .font(.headline)
                            .foregroundColor(Theme.textPrimary)
                        Text("Duels, friend requests & rewards will appear here.")
                            .font(.caption)
                            .foregroundColor(Theme.textSecondary)
                        Spacer()

                        #if DEBUG
                        Button(action: {
                            if let uid = FirebaseService.shared.currentCharacter?.id {
                                NotificationManager.sendInAppNotification(to: uid, title: "Test Reward!", message: "You received 100 gold from an anonymous admirer.", type: .reward)
                            }
                        }) {
                            Text("Send Test Notification")
                                .font(.caption)
                                .foregroundColor(Theme.textMuted)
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
                    NotificationManager.shared.pendingDeepLink = "duel"
                    onNavigate?()
                } else if type == "friendRequest" {
                    NotificationManager.shared.pendingDeepLink = "friends"
                    onNavigate?()
                }
            }
        }) {
            HStack(spacing: 14) {
                ZStack {
                    Circle()
                        .fill(colorForType(notification.type).opacity(0.18))
                        .frame(width: 44, height: 44)

                    Image(systemName: notification.type.iconName)
                        .font(.title3)
                        .foregroundColor(colorForType(notification.type))
                }

                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(notification.title)
                            .font(.system(.subheadline, design: .rounded))
                            .fontWeight(.bold)
                            .foregroundColor(notification.isRead ? Theme.textSecondary : Theme.textPrimary)

                        Spacer()

                        if !notification.isRead {
                            Circle()
                                .fill(Theme.danger)
                                .frame(width: 8, height: 8)
                        }
                    }

                    Text(notification.message)
                        .font(.caption)
                        .foregroundColor(Theme.textSecondary)
                        .multilineTextAlignment(.leading)

                    Text(timeAgoDisplay(notification.createdAt))
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundColor(Theme.textMuted)
                        .padding(.top, 2)
                }
            }
            .obsidianCard(
                cornerRadius: 16,
                padding: 14,
                accentColor: notification.isRead ? nil : colorForType(notification.type)
            )
        }
        .buttonStyle(TactileButtonStyle())
    }

    private func colorForType(_ type: NotificationType) -> Color {
        switch type {
        case .duel: return Theme.danger
        case .clan: return Theme.primary
        case .reward: return Theme.warning
        case .system: return Theme.healerColor
        }
    }

    private func timeAgoDisplay(_ date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter.localizedString(for: date, relativeTo: Date())
    }
}
