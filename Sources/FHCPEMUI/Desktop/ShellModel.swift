import SwiftUI
import FHCPECore

/// Primary sidebar sections for the macOS Desktop window (5 consolidated workspaces).
public enum DesktopSection: String, CaseIterable, Identifiable, Sendable, Hashable {
    case overview
    case sms
    case cellular
    case devices
    case router

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .overview: L10n.t("首页", "Home")
        case .sms: L10n.t("短信", "Messages")
        case .cellular: L10n.t("蜂窝网络", "Cellular")
        case .devices: L10n.t("在线设备", "Devices")
        case .router: L10n.t("设备管理", "Router")
        }
    }

    public var symbol: String {
        switch self {
        case .overview: "house"
        case .sms: "message.fill"
        case .cellular: "antenna.radiowaves.left.and.right"
        case .devices: "laptopcomputer.and.iphone"
        case .router: "slider.horizontal.3"
        }
    }
}

/// Top-level route state for the macOS Desktop shell.
public enum ShellRoute: Equatable, Sendable {
    case connect, main, cellular, ddns, portMapping
}

/// Observable view model backing the macOS Desktop application (`DesktopShellView`).
@MainActor @Observable public final class ShellModel {
    public static let throughputWindowSeconds: Int = 90
    public static let throughputSampleIntervalSeconds: Int = 3
    /// 90-second window sampled every 3 seconds = 30 intervals = 31 plotted points (`-90s` … `Now`).
    public static let maxThroughputSamples: Int = (throughputWindowSeconds / throughputSampleIntervalSeconds) + 1

    public let notices = AppNoticeCenter()
    public var route: ShellRoute
    public var tab: Int
    public var desktopSection: DesktopSection = .overview
    public var sidebarVisible = true
    public var desktopSettingsPresented = false
    public var data: PageData
    public var throughputHistory: [ThroughputSample] = []
    public var rebooting = false
    public var rebootDevice: () -> Void = {}
    public var reservations: [DHCPReservation] = []
    public var removeReservation: (@MainActor (ConnectedDevice) async throws -> Void)?
    public var ddnsEditorPresented = false
    public var portMappingEditorPresented = false
    var ddnsDraft = DDNSDraft()
    var portMappingDraft = PortMappingDraft()
    var editingDDNS: DDNSEntry?
    var editingPortMapping: PortMappingEntry?
    public var advancedSaving = false
    @ObservationIgnored var advancedTask: Task<Void, Never>?
    public var devices: [ConnectedDevice]
    public var cells: [CellRecord]
    public var lockMode: LockMode
    public var lockBusy = false
    public var radioLocks: RadioLockState?

    /// Which segment the cellular workspace opens on (renderer/test seam).
    public var cellularTab = 0
    public var busy = false

    public var mobileNetwork: MobileNetworkState?
    public var wanConnections: [WANConnectionRef] = []
    public var ddnsEntries: [DDNSEntry] = []
    public var portMappings: [PortMappingEntry] = []
    public var ddnsLoaded = false
    public var portMappingsLoaded = false
    public var advancedBusy = false

    public var draftAddress: String
    public var draftUsername: String
    public var draftPassword: String
    /// Active theme preset (`chatGPTGlass`, `mistBlue`, `warmOat`, `quietQuartz`, or `custom`).
    public var themePreset: AppThemePreset = LiquidTokens.currentTheme
    /// Persisted manual custom color overrides for Light & Dark modes.
    public var customThemeColors: CustomThemeColors = LiquidTokens.customColors
    /// Whether the app currently stores a remembered credential in Keychain.
    public var isRememberingCredential: Bool = false
    /// Bare host of the connected device.
    public var lanAddress: String = ""
    public var connectError: String?
    /// Connection progress shown while the device is temporarily unavailable.
    public var statusMessage: String?

    public var searchQuery = ""
    public var accessFilter: DeviceAccessFilter = .all
    public var smsRoute: SMSRoute = .threads
    /// SMS conversations from `get_sms_data`, newest first.
    public var threads: [SMSThread] = []
    public var selectedThreadID: String?
    public var smsBusy = false
    /// Settings hub state.
    public var settings: DeviceSettings?
    public var settingsBusy = false
    /// The mode being switched to, shown as a spinner on its card.
    public var uplinkSwitchTarget: UplinkTarget?
    public var switchUplink: (UplinkTarget) -> Void = { _ in }
    public var draftNumber = ""
    public var draftBody = ""

    /// Last successful get_sms_data read; shown as a subtle sync stamp on the SMS list.
    public var smsLastSync: Date?

    // Callbacks injected by the app layer; no-ops for previews.
    public var connect: () -> Void = {}
    public var openCellular: () -> Void = {}
    public var closeCellular: () -> Void = {}
    public var setAirplaneMode: (Bool) -> Void = { _ in }
    public var setCellularData: (Bool) -> Void = { _ in }
    public var saveAntenna: (Bool, AntennaType) -> Void = { _, _ in }
    public var openDDNS: () -> Void = {}
    public var closeDDNS: () -> Void = {}
    public var reloadDDNS: () -> Void = {}
    public var saveDDNS: (DDNSEntry?, DDNSInput) async throws -> Void = { _, _ in throw CPEError.authentication }
    public var deleteDDNS: (DDNSEntry) async throws -> Void = { _ in throw CPEError.authentication }
    public var setDDNSEnabled: (DDNSEntry, Bool) async throws -> Void = { _, _ in throw CPEError.authentication }
    public var openPortMapping: () -> Void = {}
    public var closePortMapping: () -> Void = {}
    public var reloadPortMappings: () -> Void = {}
    public var addPortMapping: (PortMappingInput) async throws -> Void = { _ in throw CPEError.authentication }
    public var updatePortMapping: (PortMappingEntry, PortMappingInput) async throws -> Void = { _, _ in throw CPEError.authentication }
    public var deletePortMapping: (PortMappingEntry) async throws -> Void = { _ in throw CPEError.authentication }
    public var setPortMappingEnabled: (PortMappingEntry, Bool) async throws -> Void = { _, _ in throw CPEError.authentication }
    public var setCellLockEnabled: (Bool) -> Void = { _ in }
    public var setBandLockEnabled: (Bool, [Int], [Int]) -> Void = { _, _, _ in }
    public var addLockedCell: (LockedCell) -> Void = { _ in }
    public var updateLockedCell: (LockedCell) -> Void = { _ in }
    public var deleteLockedCell: (LockedCell) -> Void = { _ in }
    public var disableLocks: () -> Void = {}
    public var reserveIP: (@MainActor (ConnectedDevice, String) async throws -> Void)?
    public var refreshCells: () -> Void = {}
    public var applyLock: (CellRecord?) -> Void = { _ in }
    public var reloadMessages: () -> Void = {}
    public var sendSMS: () -> Void = {}
    public var markThreadRead: (SMSThread) -> Void = { _ in }
    public var sendReply: (SMSThread, String) -> Void = { _, _ in }
    /// Mirrors the login page's Keychain opt-in; applied on a successful connect.
    public var savePassword = false
    public var detectGateway: () -> Void = {}
    private var replies: [String: String] = [:]
    public var failedSMS: (phone: String, body: String)?
    /// Validated conversation identifier matching `DesktopSMSView.activeThread` so
    /// inline reply drafts and mark-as-read never drift onto a deleted thread ID.
    public var activeThreadID: String? {
        if let id = selectedThreadID {
            if threads.isEmpty || threads.contains(where: { $0.id == id }) {
                return id
            }
        }
        return threads.first?.id
    }

    /// Per-thread inline reply text (kept independent from `draftBody` and other threads).
    public var replyBody: String {
        get { replies[activeThreadID ?? ""] ?? "" }
        set {
            if let active = activeThreadID {
                if selectedThreadID != active { selectedThreadID = active }
                replies[active] = newValue.isEmpty ? nil : newValue
            } else {
                replies[""] = newValue.isEmpty ? nil : newValue
            }
        }
    }
    public var toggleSSID: (WiFiNetwork, Bool) -> Void = { _, _ in }
    public var renameSSID: (WiFiNetwork, String) -> Void = { _, _ in }
    public var saveReboot: (Bool, String, String) -> Void = { _, _, _ in }
    public var saveLED: (Bool) -> Void = { _ in }
    public var saveFan: (FanMode) -> Void = { _ in }
    public var onDevicesSelected: () -> Void = {}
    public var onControlsSelected: () -> Void = {}
    public var onSMSSelected: () -> Void = {}
    public var onRadioSelected: () -> Void = {}
    public var onNetworkServicesSelected: () -> Void = {}
    public var quit: () -> Void = {}
    public var refreshNow: () -> Void = {}
    public var openDesktopWindow: () -> Void = {}
    public var setThemePreset: (AppThemePreset) -> Void = { preset in
        Preferences().themePreset = preset
        LiquidTokens.applyTheme(preset)
    }
    public var setCustomThemeColors: (CustomThemeColors) -> Void = { colors in
        let prefs = Preferences()
        prefs.customThemeColors = colors
        prefs.themePreset = .custom
        LiquidTokens.applyTheme(.custom, customColors: colors)
    }
    public var reloginAction: () -> Void = {}
    public var forgetCredentialAction: () -> Void = {}

    public init(route: ShellRoute = .connect, tab: Int = 0, data: PageData = PageData(snapshot: nil),
                devices: [ConnectedDevice] = [], cells: [CellRecord] = [], lockMode: LockMode = .automatic,
                address: String = "192.168.8.1", username: String = "admin", password: String = "") {
        self.route = route; self.tab = tab; self.data = data; self.devices = devices
        self.cells = cells; self.lockMode = lockMode
        self.draftAddress = address; self.draftUsername = username; self.draftPassword = password
    }

    public func recordThroughput(downloadBps: Double?, uploadBps: Double?, replaceLatest: Bool = false) {
        guard let dl = downloadBps, let ul = uploadBps, dl.isFinite, ul.isFinite else { return }
        let sample = ThroughputSample(downloadBps: dl, uploadBps: ul)
        if replaceLatest, !throughputHistory.isEmpty {
            throughputHistory[throughputHistory.count - 1] = sample
            return
        }
        throughputHistory.append(sample)
        if throughputHistory.count > Self.maxThroughputSamples {
            throughputHistory.removeFirst(throughputHistory.count - Self.maxThroughputSamples)
        }
    }

    /// Explicit disconnect/router changes reset drafts; stale samples never do.
    public func resetSession() {
        advancedTask?.cancel(); advancedTask = nil
        data = PageData(snapshot: nil)
        statusMessage = nil
        throughputHistory = []
        devices = []; cells = []; settings = nil; radioLocks = nil; lockMode = .unknown
        threads = []; selectedThreadID = nil; smsRoute = .threads; smsLastSync = nil
        draftNumber = ""; draftBody = ""; replies.removeAll(); failedSMS = nil
        smsBusy = false; settingsBusy = false; lockBusy = false; uplinkSwitchTarget = nil
        rebooting = false
        mobileNetwork = nil; wanConnections = []; ddnsEntries = []; portMappings = []
        reservations = []
        ddnsLoaded = false; portMappingsLoaded = false
        advancedBusy = false; advancedSaving = false
        dismissDDNSEditor(); dismissPortMappingEditor()
    }
}
