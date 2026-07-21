import Foundation
import SwiftUI

// MARK: - Language Manager

/// Auto-detects system language on first launch; allows manual override.
/// Stored in UserDefaults so the choice persists across launches.
final class LanguageManager: ObservableObject {

    static let shared = LanguageManager()

    enum Language: String, CaseIterable {
        case english  = "en"
        case chinese  = "zh-Hans"

        var displayName: String {
            switch self {
            case .english: return "English"
            case .chinese: return "中文"
            }
        }
    }

    /// Current language. Setting it triggers SwiftUI re-renders everywhere
    /// `L.*` strings are used, provided the view observes this manager.
    @Published var currentLanguage: Language {
        didSet {
            UserDefaults.standard.set(currentLanguage.rawValue, forKey: Self.key)
        }
    }

    private static let key = "app_language"

    private init() {
        if let saved = UserDefaults.standard.string(forKey: Self.key),
           let lang = Language(rawValue: saved) {
            currentLanguage = lang
        } else {
            // First launch — match the system language.
            let preferred = Locale.preferredLanguages.first ?? "en"
            currentLanguage = preferred.hasPrefix("zh") ? .chinese : .english
        }
    }
}
