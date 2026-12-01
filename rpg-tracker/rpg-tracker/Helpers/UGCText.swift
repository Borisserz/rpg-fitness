import Foundation
import SwiftUI

/// Client-side mirror of functions/src/ugcText.ts. The server trigger is the backstop.
enum UGCText {
    private static let blockedTerms = [
        "fuck", "shit", "bitch", "cunt", "nigger", "nigga", "faggot", "retard",
        "porn", "xxx", "hitler", "nazi",
        "хуй", "пизд", "ебан", "бляд", "сука"
    ]

    static func heroName(_ raw: String) -> String? {
        let value = normalized(raw)
        guard (2...18).contains(value.count), nameCharset(value), !hasContact(value), !isBlocked(value) else {
            return nil
        }
        return value
    }

    static func clanName(_ raw: String) -> String? {
        let value = normalized(raw)
        guard (2...24).contains(value.count), nameCharset(value), !hasContact(value), !isBlocked(value) else {
            return nil
        }
        return value
    }

    static func clanDescription(_ raw: String) -> String? {
        let value = normalized(raw)
        if value.isEmpty { return "" }
        guard value.count <= 200, !hasContact(value), !isBlocked(value) else { return nil }
        return value
    }

    static func clanEmblem(_ raw: String) -> String? {
        let value = normalized(raw)
        guard value.range(of: "^[A-Za-z0-9.]{1,40}$", options: .regularExpression) != nil else { return nil }
        return value
    }

    private static func normalized(_ raw: String) -> String {
        raw.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    private static func nameCharset(_ value: String) -> Bool {
        guard let first = value.first, first.isLetter || first.isNumber else { return false }
        return value.allSatisfy { ch in
            ch.isLetter || ch.isNumber || ch == " " || ch == "." || ch == "_" || ch == "-"
        }
    }

    private static func hasContact(_ value: String) -> Bool {
        let lower = value.lowercased()
        return lower.contains("http:") || lower.contains("https:") || lower.contains("www.") || value.contains("@")
    }

    private static func isBlocked(_ value: String) -> Bool {
        let lower = value.lowercased()
        return blockedTerms.contains { lower.contains($0) }
    }
}

/// Reusable Guideline 1.2 UGC Safety menu (Report + Block) for Friends, Clans, Leaderboards, and World Boss.
struct PlayerSafetyMenu: View {
    let targetUid: String
    let displayName: String
    var contextLabel: String = "Player"

    var body: some View {
        let myUid = FirebaseService.shared.currentCharacter?.id
        if !targetUid.isEmpty && targetUid != myUid {
            Menu {
                Button {
                    submitReport(reason: "Inappropriate \(contextLabel.lowercased()) name or content (\(displayName))")
                } label: {
                    Label("Report \(contextLabel)", systemImage: "flag.fill")
                }

                Button {
                    submitReport(reason: "Harassment or abusive behavior (\(displayName))")
                } label: {
                    Label("Report Harassment", systemImage: "exclamationmark.bubble.fill")
                }

                Divider()

                Button(role: .destructive) {
                    HapticManager.warning()
                    FirebaseService.shared.blockUser(uid: targetUid)
                    FirebaseService.shared.lastActionError = "Blocked \(displayName)."
                } label: {
                    Label("Block Player", systemImage: "nosign")
                }
            } label: {
                Image(systemName: "ellipsis.circle")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.textSecondary)
                    .frame(width: 28, height: 28)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Report or Block \(displayName)")
        }
    }

    private func submitReport(reason: String) {
        HapticManager.medium()
        FirebaseService.shared.submitUserReport(targetUid: targetUid, reason: reason) { ok, err in
            DispatchQueue.main.async {
                if ok {
                    FirebaseService.shared.lastActionError = "Report submitted. Thank you."
                } else {
                    FirebaseService.shared.lastActionError = err ?? "Could not submit report."
                }
            }
        }
    }
}
