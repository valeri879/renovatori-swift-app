import SwiftUI

/// The app's language, like the website's ka / en / ru switch. Chosen in the footer or the profile,
/// independent of the device language; Georgian until the user picks another.
///
/// - SwiftUI texts follow `.environment(\.locale, language.locale)` set at the root.
/// - Texts built in code (`String`) go through `L(_:)`.
/// - Every API request sends `X-Language`, so the server answers (content, errors, labels) in it.
enum AppLanguage: String, CaseIterable, Identifiable {
    case ka, en, ru

    static let storageKey = "appLanguage"

    var id: String { rawValue }

    /// The language the user picked (Georgian by default).
    static var current: AppLanguage {
        UserDefaults.standard.string(forKey: storageKey).flatMap(AppLanguage.init(rawValue:)) ?? .ka
    }

    var locale: Locale { Locale(identifier: rawValue) }

    /// The name in the language itself, as on the website's switch.
    var nativeName: String {
        switch self {
        case .ka: "ქართული"
        case .en: "English"
        case .ru: "Русский"
        }
    }

    /// Short label for compact pickers.
    var shortName: String {
        switch self {
        case .ka: "ქარ"
        case .en: "Eng"
        case .ru: "Рус"
        }
    }

    /// The compiled translations of this language (`<code>.lproj`), or the main bundle when the
    /// language has none (Georgian is the source language, so its keys are already the texts).
    var bundle: Bundle {
        Bundle.main.path(forResource: rawValue, ofType: "lproj").flatMap(Bundle.init(path:)) ?? .main
    }
}

/// A text built in code (an error message, a title kept in a `String`) in the app's language.
/// The Georgian text is the key, like `Text("...")`, so both end up in the same String Catalog.
func L(_ key: String.LocalizationValue) -> String {
    let language = AppLanguage.current
    return String(localized: key, bundle: language.bundle, locale: language.locale)
}
