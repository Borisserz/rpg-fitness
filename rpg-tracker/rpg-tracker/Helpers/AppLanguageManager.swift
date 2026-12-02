import Foundation
import SwiftUI
import Combine

enum AppLanguageOption: String, CaseIterable, Identifiable {
    case system
    case en
    case ru

    var id: String { rawValue }

    var displayTitle: LocalizedStringKey {
        switch self {
        case .system: return "System"
        case .en: return "English"
        case .ru: return "Русский"
        }
    }

    var locale: Locale {
        switch self {
        case .system: return .autoupdatingCurrent
        case .en: return Locale(identifier: "en")
        case .ru: return Locale(identifier: "ru")
        }
    }

    nonisolated var languageCode: String {
        switch self {
        case .system:
            return Locale.preferredLanguages.first?.hasPrefix("ru") == true ? "ru" : "en"
        case .en:
            return "en"
        case .ru:
            return "ru"
        }
    }
}

@MainActor
final class AppLanguageManager: ObservableObject {
    static let shared = AppLanguageManager()

    private let storageKey = "fitrpg_app_language_option"

    @Published var selectedOption: AppLanguageOption {
        didSet {
            UserDefaults.standard.set(selectedOption.rawValue, forKey: storageKey)
            SharedWidgetStore.saveLanguageCode(selectedOption.languageCode, reloadTimelines: true)
        }
    }

    private init() {
        let saved = UserDefaults.standard.string(forKey: storageKey)
        let option = AppLanguageOption(rawValue: saved ?? "") ?? .system
        self.selectedOption = option
        SharedWidgetStore.saveLanguageCode(option.languageCode, reloadTimelines: false)
    }

    var currentLocale: Locale {
        selectedOption.locale
    }

    /// Thread-safe helper for nonisolated callers (e.g., `LocalizedError.errorDescription`).
    nonisolated static func localizedString(_ key: String) -> String {
        let saved = UserDefaults.standard.string(forKey: "fitrpg_app_language_option")
        let option = AppLanguageOption(rawValue: saved ?? "") ?? .system
        let lang = option.languageCode
        if let path = Bundle.main.path(forResource: lang, ofType: "lproj"),
           let bundle = Bundle(path: path) {
            return NSLocalizedString(key, tableName: nil, bundle: bundle, value: key, comment: "")
        }
        return NSLocalizedString(key, comment: "")
    }

    /// Resolves localized strings inside imperative code (ViewModels/Services) respecting the active in-app language.
    func localized(_ key: String) -> String {
        Self.localizedString(key)
    }

    /// Formats a localized template string using the active in-app locale.
    func localizedFormat(_ key: String, _ args: CVarArg...) -> String {
        let format = localized(key)
        return String(format: format, locale: currentLocale, arguments: args)
    }
}
