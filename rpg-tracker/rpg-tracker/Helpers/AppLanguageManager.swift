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

    var languageCode: String {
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
        }
    }

    private init() {
        let saved = UserDefaults.standard.string(forKey: storageKey)
        self.selectedOption = AppLanguageOption(rawValue: saved ?? "") ?? .system
    }

    var currentLocale: Locale {
        selectedOption.locale
    }

    /// Resolves localized strings inside imperative code (ViewModels/Services) respecting the active in-app language.
    func localized(_ key: String) -> String {
        let lang = selectedOption.languageCode
        if let path = Bundle.main.path(forResource: lang, ofType: "lproj"),
           let bundle = Bundle(path: path) {
            return NSLocalizedString(key, tableName: nil, bundle: bundle, value: key, comment: "")
        }
        return NSLocalizedString(key, comment: "")
    }

    /// Formats a localized template string using the active in-app locale.
    func localizedFormat(_ key: String, _ args: CVarArg...) -> String {
        let format = localized(key)
        return String(format: format, locale: currentLocale, arguments: args)
    }
}
