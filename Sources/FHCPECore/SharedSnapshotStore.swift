import Foundation

/// The minimal, non-sensitive status handed to the desktop widget extension.
///
/// This type is the contract between the menu-bar app and the widget: it intentionally
/// excludes credentials, session tokens, SMS bodies, device names, MAC addresses and IPs.
/// Only aggregate counters and radio metrics that the user already sees in the overview
/// are written to the shared App Group container.
public struct WidgetSnapshot: Codable, Sendable, Equatable {
    public enum State: String, Codable, Sendable {
        case connected, stale, disconnected, unconfigured
    }
    public var state: State
    public var model: String
    public var network: String
    public var uplinkTitle: String
    public var uplinkAvailable: Bool
    public var signalBars: Int?
    public var downloadBps: Double?
    public var uploadBps: Double?
    public var todayBytes: Double?
    public var monthBytes: Double?
    public var deviceCount: Int?
    public var updated: Date
    public var latency: String?
    public var language: AppLanguage?

    public init(state: State, model: String = "—", network: String = "—", uplinkTitle: String = UplinkMode.unknown.title,
                uplinkAvailable: Bool = false, signalBars: Int? = nil, downloadBps: Double? = nil,
                uploadBps: Double? = nil, todayBytes: Double? = nil, monthBytes: Double? = nil,
                deviceCount: Int? = nil, updated: Date = .now, latency: String? = nil,
                language: AppLanguage? = nil) {
        self.state = state; self.model = model; self.network = network; self.uplinkTitle = uplinkTitle
        self.uplinkAvailable = uplinkAvailable; self.signalBars = signalBars; self.downloadBps = downloadBps
        self.uploadBps = uploadBps; self.todayBytes = todayBytes; self.monthBytes = monthBytes
        self.deviceCount = deviceCount; self.updated = updated; self.latency = latency
        self.language = language
    }

    public static var unconfigured: WidgetSnapshot { WidgetSnapshot(state: .unconfigured, language: L10n.current) }
    public static var disconnected: WidgetSnapshot { WidgetSnapshot(state: .disconnected, language: L10n.current) }

    public init(snapshot: DeviceSnapshot, stale: Bool, latency: String? = nil, language: AppLanguage? = nil) {
        self.init(
            state: stale ? .stale : .connected,
            model: snapshot.model.isEmpty ? "—" : snapshot.model,
            network: snapshot.network.isEmpty ? "—" : snapshot.network,
            uplinkTitle: snapshot.uplink.title,
            uplinkAvailable: snapshot.uplinkAvailable,
            signalBars: snapshot.signalBars,
            downloadBps: snapshot.downloadBps,
            uploadBps: snapshot.uploadBps,
            todayBytes: snapshot.todayBytes,
            monthBytes: snapshot.monthBytes,
            deviceCount: snapshot.deviceCount,
            updated: snapshot.updated,
            latency: latency,
            language: language ?? L10n.current
        )
    }

    /// A stale snapshot keeps its last readings for context but must not look live.
    public var effectiveState: State { state }

    /// True when values describe a live, freshly sampled session.
    public var isLive: Bool { state == .connected }
}

/// Writes and reads the widget contract inside the App Group container.
///
/// Apple's group-container contract requires the same identifier in both the app and
/// the extension entitlements. When the container cannot be opened (for example an
/// unsigned command-line invocation of the same code) every method degrades to a no-op
/// instead of falling back to a world-readable path.
public struct SharedSnapshotStore: Sendable {
    public static let appGroup = "group.local.fhcpem.app"
    public static let fileName = "widget-snapshot.json"
    public static let languageFileName = "app-language.json"

    private let directory: URL?
    public init(appGroup: String = SharedSnapshotStore.appGroup) {
        directory = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup)
    }

    public init(directory: URL) {
        self.directory = directory
    }

    public var isAvailable: Bool { directory != nil }

    private var fileURL: URL? { directory?.appendingPathComponent(Self.fileName) }
    private var languageFileURL: URL? { directory?.appendingPathComponent(Self.languageFileName) }

    public func write(_ snapshot: WidgetSnapshot) {
        guard let fileURL else { return }
        do {
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            let data = try encoder.encode(snapshot)
            // `.atomic` prevents a widget refresh from reading a half-written file, while
            // staying readable by WidgetKit when the Mac is locked.
            try data.write(to: fileURL, options: [.atomic])
        } catch {
            // Widget data is a convenience; failing to publish it must never interrupt
            // the authenticated session or surface a credential-adjacent error.
        }
    }

    public func read() -> WidgetSnapshot? {
        guard let fileURL, let data = try? Data(contentsOf: fileURL) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(WidgetSnapshot.self, from: data)
    }

    public func clear() {
        guard let fileURL else { return }
        try? FileManager.default.removeItem(at: fileURL)
    }

    public func writeLanguage(_ language: AppLanguage) {
        guard let languageFileURL else { return }
        if let data = try? JSONEncoder().encode(language) {
            try? data.write(to: languageFileURL, options: [.atomic])
        }
    }

    public func readLanguage() -> AppLanguage? {
        guard let languageFileURL, let data = try? Data(contentsOf: languageFileURL) else { return nil }
        return try? JSONDecoder().decode(AppLanguage.self, from: data)
    }
}

/// All user-editable color channels for one appearance (Light or Dark) in Manual Theme mode.
public struct CustomThemeModeColors: Codable, Equatable, Sendable {
    public var canvas: UInt32
    public var card: UInt32
    public var glassChrome: UInt32
    public var well: UInt32
    public var border: UInt32
    public var borderStrong: UInt32
    public var ink: UInt32
    public var inkSecondary: UInt32
    public var signal: UInt32
    public var signalForeground: UInt32
    public var signalFill: UInt32
    public var wavelength: UInt32
    public var warning: UInt32
    public var danger: UInt32

    public init(
        canvas: UInt32, card: UInt32, glassChrome: UInt32, well: UInt32,
        border: UInt32, borderStrong: UInt32,
        ink: UInt32, inkSecondary: UInt32,
        signal: UInt32, signalForeground: UInt32, signalFill: UInt32,
        wavelength: UInt32, warning: UInt32, danger: UInt32
    ) {
        self.canvas = canvas
        self.card = card
        self.glassChrome = glassChrome
        self.well = well
        self.border = border
        self.borderStrong = borderStrong
        self.ink = ink
        self.inkSecondary = inkSecondary
        self.signal = signal
        self.signalForeground = signalForeground
        self.signalFill = signalFill
        self.wavelength = wavelength
        self.warning = warning
        self.danger = danger
    }

    public static let defaultLight = CustomThemeModeColors(
        canvas: 0xEFF2F6, card: 0xFAFBFD, glassChrome: 0xF4F6F9, well: 0xECEFF4,
        border: 0xDCE1E8, borderStrong: 0xBCC4D0,
        ink: 0x111419, inkSecondary: 0x525A66,
        signal: 0x0072D0, signalForeground: 0xF8FBFE, signalFill: 0xD8EEFF,
        wavelength: 0x557CF2, warning: 0x9E6B24, danger: 0xB8464B
    )

    public static let defaultDark = CustomThemeModeColors(
        canvas: 0x090B0E, card: 0x1A1D22, glassChrome: 0x111418, well: 0x23272F,
        border: 0x2C303A, borderStrong: 0x434956,
        ink: 0xF3F5F8, inkSecondary: 0xA2AAB6,
        signal: 0x18A4FF, signalForeground: 0x061018, signalFill: 0x102E45,
        wavelength: 0x6F93FF, warning: 0xE0B46C, danger: 0xE07A7E
    )
}

/// Persisted Light + Dark custom theme overrides for Manual Theme mode.
public struct CustomThemeColors: Codable, Equatable, Sendable {
    public var light: CustomThemeModeColors
    public var dark: CustomThemeModeColors

    public init(light: CustomThemeModeColors = .defaultLight, dark: CustomThemeModeColors = .defaultDark) {
        self.light = light
        self.dark = dark
    }
}

/// Built-in theme presets plus a Manual Custom mode.
public enum AppThemePreset: String, CaseIterable, Identifiable, Codable, Sendable {
    case chatGPTGlass
    case mistBlue
    case warmOat
    case quietQuartz
    case custom

    public var id: String { rawValue }

    /// Built-in presets displayed as quick-select cards (excluding `.custom`).
    public static var builtInCases: [AppThemePreset] {
        [.chatGPTGlass, .mistBlue, .warmOat, .quietQuartz]
    }

    public var title: String {
        switch self {
        case .chatGPTGlass: L10n.t("晴空液态玻璃", "Sky Glass")
        case .mistBlue: L10n.t("雾霭青蓝", "Misty Blue")
        case .warmOat: L10n.t("暖燕麦亚麻", "Warm Oat")
        case .quietQuartz: L10n.t("素雅石英", "Quiet Quartz")
        case .custom: L10n.t("手动自定义", "Manual Custom")
        }
    }

    public var subtitle: String {
        switch self {
        case .chatGPTGlass: L10n.t("iOS 晴空蓝 · 通透液态玻璃", "iOS Sky Azure · Liquid Glass")
        case .mistBlue: L10n.t("冷调工程 · 柔和青蓝", "Cool structure · misty blue")
        case .warmOat: L10n.t("温润纸感 · 柔和护眼", "Warm linen · gentle paper")
        case .quietQuartz: L10n.t("极简素色 · 建筑灰石", "Minimal monochrome · stone")
        case .custom: L10n.t("按需微调每一项界面色彩", "Tune every UI color token")
        }
    }
}

public extension Notification.Name {
    static let appThemePresetDidChange = Notification.Name("fhcpem.appThemePresetDidChange")
}

/// Display preferences live in the app's own defaults. They are non-secret: menu-bar
/// content choice, display language, theme preset, custom colors, and whether the user opted into remembering the connection.
public struct Preferences: Sendable {
    public enum Key {
        public static let menuBarStyle = "menuBarStyle"
        public static let rememberConnection = "rememberConnection"
        public static let language = "appLanguage"
        public static let showInDock = "showInDock"
        public static let themePreset = "appThemePreset"
        public static let customThemeColors = "appCustomThemeColors"
    }
    /// `UserDefaults` is not `Sendable`, so the reference is wrapped rather than stored.
    private final class Box: @unchecked Sendable {
        let defaults: UserDefaults
        init(defaults: UserDefaults) { self.defaults = defaults }
    }
    private let box: Box
    public init(defaults: UserDefaults = .standard) { box = Box(defaults: defaults) }

    public var menuBarStyle: MenuBarStyle {
        get {
            // Absent key means "never chosen": fall back to the product default rather than
            // to rawValue 0.
            guard let raw = box.defaults.object(forKey: Key.menuBarStyle) as? Int else {
                return .default
            }
            return MenuBarStyle.stored(raw)
        }
        nonmutating set { box.defaults.set(newValue.rawValue, forKey: Key.menuBarStyle) }
    }

    /// Whether the user asked to keep the connection in the Keychain. Only the *intent*
    /// is stored here; the credential itself lives in the keychain item.
    public var rememberConnection: Bool {
        get { box.defaults.bool(forKey: Key.rememberConnection) }
        nonmutating set { box.defaults.set(newValue, forKey: Key.rememberConnection) }
    }

    /// Whether the app appears in the macOS Dock (`.regular` activation policy) or runs
    /// detached from the Dock as a menu-bar utility (`.accessory`). Defaults to `true`
    /// for the desktop macOS experience and can be toggled live without restarting.
    public var showInDock: Bool {
        get {
            guard box.defaults.object(forKey: Key.showInDock) != nil else { return true }
            return box.defaults.bool(forKey: Key.showInDock)
        }
        nonmutating set { box.defaults.set(newValue, forKey: Key.showInDock) }
    }

    /// Selected color theme preset (`chatGPTGlass`, `mistBlue`, `warmOat`, `quietQuartz`, or `custom`).
    public var themePreset: AppThemePreset {
        get {
            guard let raw = box.defaults.string(forKey: Key.themePreset),
                  let parsed = AppThemePreset(rawValue: raw) else {
                return .chatGPTGlass
            }
            return parsed
        }
        nonmutating set {
            box.defaults.set(newValue.rawValue, forKey: Key.themePreset)
            if box.defaults === UserDefaults.standard {
                NotificationCenter.default.post(name: .appThemePresetDidChange, object: newValue)
            }
        }
    }

    /// Persisted Light & Dark manual color overrides used when `themePreset == .custom`.
    public var customThemeColors: CustomThemeColors {
        get {
            guard let data = box.defaults.data(forKey: Key.customThemeColors),
                  let parsed = try? JSONDecoder().decode(CustomThemeColors.self, from: data) else {
                return CustomThemeColors()
            }
            return parsed
        }
        nonmutating set {
            if let data = try? JSONEncoder().encode(newValue) {
                box.defaults.set(data, forKey: Key.customThemeColors)
                if box.defaults === UserDefaults.standard {
                    NotificationCenter.default.post(name: .appThemePresetDidChange, object: themePreset)
                }
            }
        }
    }

    /// Preferred display language (`system`, `zh-Hans`, or `en`).
    public var language: AppLanguage {
        get {
            guard let raw = box.defaults.string(forKey: Key.language),
                  let parsed = AppLanguage(rawValue: raw) else {
                return .system
            }
            return parsed
        }
        nonmutating set {
            box.defaults.set(newValue.rawValue, forKey: Key.language)
            if box.defaults === UserDefaults.standard {
                L10n.setLanguage(newValue)
                SharedSnapshotStore().writeLanguage(newValue)
            }
        }
    }

    /// Reads the stored language from `defaults`, falling back to the App Group container
    /// (for WidgetKit) and finally `.system`.
    public static func loadStoredLanguage(defaults: UserDefaults = .standard) -> AppLanguage {
        if let raw = defaults.string(forKey: Key.language),
           let parsed = AppLanguage(rawValue: raw) {
            return parsed
        }
        if defaults === UserDefaults.standard,
           let shared = SharedSnapshotStore().readLanguage() {
            return shared
        }
        return .system
    }
}
