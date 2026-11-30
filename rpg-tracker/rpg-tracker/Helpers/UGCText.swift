import Foundation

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
