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

    private static func compactProfanityKey(_ value: String) -> String {
        let leetMap: [Swift.Character: Swift.Character] = [
            "0": "o", "1": "i", "3": "e", "4": "a", "5": "s", "7": "t", "@": "a", "$": "s",
            // Cyrillic homoglyph lookalikes normalized to Latin to match functions/src/ugcText.ts
            "а": "a", "е": "e", "о": "o", "р": "p", "с": "c",
            "у": "y", "х": "x", "к": "k", "м": "m", "т": "t",
            "і": "i", "ѕ": "s"
        ]
        var out = ""
        out.reserveCapacity(value.count)
        for ch in value.lowercased() {
            if ch.isWhitespace || ch == "." || ch == "_" || ch == "-" { continue }
            out.append(leetMap[ch] ?? ch)
        }
        return out
    }

    private static func isBlocked(_ value: String) -> Bool {
        let lower = value.lowercased()
        let compactRaw = String(lower.filter { !($0.isWhitespace || $0 == "." || $0 == "_" || $0 == "-") })
        let compact = compactProfanityKey(value)
        return blockedTerms.contains { lower.contains($0) || compactRaw.contains($0) || compact.contains($0) }
    }
}

/// Reusable Guideline 1.2 UGC Safety menu (Report + Block) for Friends, Clans, Arena, Leaderboards, and World Boss.
struct PlayerSafetyMenu: View {
    let targetUid: String
    let displayName: String
    var contextLabel: String = "Player"
    var targetType: String = "player"
    var targetClanId: String? = nil

    var body: some View {
        let myUid = FirebaseService.shared.currentCharacter?.id
        let isClanReport = targetType == "clan" && (targetClanId?.isEmpty == false)
        if isClanReport || (!targetUid.isEmpty && targetUid != myUid) {
            Menu {
                let reportTitleKey = contextLabel == "Clan" ? "Report Clan" : "Report Player"
                Button {
                    submitReport(reason: "Inappropriate \(contextLabel.lowercased()) name or content (\(displayName))")
                } label: {
                    Label(LocalizedStringKey(reportTitleKey), systemImage: "flag.fill")
                }

                Button {
                    submitReport(reason: "Harassment or abusive behavior (\(displayName))")
                } label: {
                    Label("Report Harassment", systemImage: "exclamationmark.bubble.fill")
                }

                if !targetUid.isEmpty && targetUid != myUid {
                    Divider()

                    Button(role: .destructive) {
                        HapticManager.warning()
                        FirebaseService.shared.blockUser(uid: targetUid)
                        FirebaseService.shared.lastActionError = String(
                            format: AppLanguageManager.shared.localized("Blocked %@."),
                            displayName
                        )
                    } label: {
                        Label("Block Player", systemImage: "nosign")
                    }
                }
            } label: {
                Image(systemName: "ellipsis.circle")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Theme.textSecondary)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Report or Block \(displayName)")
        }
    }

    private func submitReport(reason: String) {
        HapticManager.medium()
        let reportTargetId = (targetType == "clan" ? targetClanId : nil) ?? targetUid
        FirebaseService.shared.submitUserReport(
            targetUid: reportTargetId,
            reason: reason,
            targetType: targetType
        ) { ok, err in
            DispatchQueue.main.async {
                if ok {
                    FirebaseService.shared.lastActionError = err ?? AppLanguageManager.shared.localized("Report submitted. Thank you.")
                } else {
                    FirebaseService.shared.lastActionError = err ?? AppLanguageManager.shared.localized("Could not submit report.")
                }
            }
        }
    }
}
