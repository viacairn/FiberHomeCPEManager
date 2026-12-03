import Foundation

public extension Notification.Name {
    static let appLanguageDidChange = Notification.Name("FHCPECore.appLanguageDidChange")
}

/// Application display language preference.
///
/// `.system` resolves dynamically via `Locale.preferredLanguages`: languages starting with
/// `zh` resolve to Simplified Chinese (`.zhHans`); all other locales resolve to English (`.en`).
public enum AppLanguage: String, CaseIterable, Sendable, Codable, Identifiable {
    case system
    case zhHans = "zh-Hans"
    case en

    public var id: String { rawValue }

    /// Resolves `.system` to either `.zhHans` or `.en`.
    public var resolved: AppLanguage {
        switch self {
        case .zhHans: .zhHans
        case .en: .en
        case .system: Self.resolveSystem(preferredLanguages: Locale.preferredLanguages)
        }
    }

    public static func resolveSystem(preferredLanguages: [String]) -> AppLanguage {
        guard let first = preferredLanguages.first?.lowercased() else { return .en }
        return first.hasPrefix("zh") ? .zhHans : .en
    }

    /// True when the resolved language is Simplified Chinese.
    public var isChinese: Bool { resolved == .zhHans }

    /// Localized title for controls and segmented pickers.
    public var title: String {
        switch self {
        case .system: L10n.t("跟随系统", "System")
        case .zhHans: "简体中文"
        case .en: "English"
        }
    }

    /// Always-legible bilingual label for language selectors and menus.
    public var displayTitle: String {
        switch self {
        case .system: "跟随系统 / System"
        case .zhHans: "简体中文"
        case .en: "English"
        }
    }

    /// Shortcut to the currently active language setting (`L10n.current`).
    public static var current: AppLanguage {
        get { L10n.current }
        set { L10n.current = newValue }
    }
}

/// Zero-dependency, compile-checked bilingual localization (`zh-Hans` / `en`).
///
/// Resolution priority:
/// 1. Explicit `language` parameter passed to `t(_:_:language:)` / `format(...)`
/// 2. `@TaskLocal` `taskLanguage` (via `withLanguage(_:operation:)`, race-free in parallel tests)
/// 3. Process-wide `overrideLanguage` (for deterministic tools such as `UIRender`)
/// 4. `current` (persisted via `Preferences`, defaulting to `.system`)
public enum L10n {
    @TaskLocal public static var taskLanguage: AppLanguage?

    private final class State: @unchecked Sendable {
        private let lock = NSLock()
        private var configured: AppLanguage?
        private var override: AppLanguage?

        var current: AppLanguage {
            get {
                lock.withLock {
                    if let configured { return configured }
                    let stored = Preferences.loadStoredLanguage()
                    configured = stored
                    return stored
                }
            }
            set {
                let changed: Bool = lock.withLock {
                    let previous = configured
                    configured = newValue
                    return previous != newValue
                }
                if changed {
                    NotificationCenter.default.post(name: .appLanguageDidChange, object: newValue)
                }
            }
        }

        var overrideLanguage: AppLanguage? {
            get { lock.withLock { override } }
            set { lock.withLock { override = newValue } }
        }
    }

    private static let state = State()

    /// Currently configured app language (defaults to persisted `Preferences.language` or `.system`).
    public static var current: AppLanguage {
        get { state.current }
        set { state.current = newValue }
    }

    /// Optional non-persistent process-wide override (for `UIRender` or CLI tools).
    public static var overrideLanguage: AppLanguage? {
        get { state.overrideLanguage }
        set { state.overrideLanguage = newValue }
    }

    /// Updates the in-memory active language and notifies observers if changed.
    public static func setLanguage(_ language: AppLanguage) {
        state.current = language
    }

    /// Resolves the effective concrete language (`.zhHans` or `.en`).
    public static func resolve(_ language: AppLanguage? = nil) -> AppLanguage {
        (language ?? taskLanguage ?? state.overrideLanguage ?? state.current).resolved
    }

    /// The currently effective concrete language (`.zhHans` or `.en`).
    public static var resolved: AppLanguage { resolve() }

    /// True when the active resolved language is Simplified Chinese.
    public static var isChinese: Bool { resolve() == .zhHans }

    /// Selects between Simplified Chinese (`zh`) and English (`en`) for the active language.
    public static func t(_ zh: String, _ en: String, language: AppLanguage? = nil) -> String {
        resolve(language) == .zhHans ? zh : en
    }

    /// Selects and formats a localized template string using `CVarArg` arguments.
    public static func format(_ zh: String, _ en: String, language: AppLanguage? = nil, _ arguments: any CVarArg...) -> String {
        let effective = resolve(language)
        let template = effective == .zhHans ? zh : en
        let locale = Locale(identifier: effective == .zhHans ? "zh_Hans" : "en_US_POSIX")
        return String(format: template, locale: locale, arguments: arguments)
    }

    /// Executes `operation` with a task-local language override (race-free in concurrent tests).
    public static func withLanguage<T>(_ language: AppLanguage, operation: () throws -> T) rethrows -> T {
        try $taskLanguage.withValue(language, operation: operation)
    }

    /// Async overload of `withLanguage(_:operation:)`.
    public static func withLanguage<T>(_ language: AppLanguage, operation: () async throws -> T) async rethrows -> T {
        try await $taskLanguage.withValue(language, operation: operation)
    }
}
