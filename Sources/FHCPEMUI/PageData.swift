import SwiftUI
import FHCPECore

// MARK: - Page View Model

public struct PageData: Sendable, Equatable {
    private var rawSnapshot: DeviceSnapshot?
    public var snapshot: DeviceSnapshot? {
        get { isLive ? rawSnapshot : nil }
        set { rawSnapshot = newValue }
    }
    private var rawDevices: [ConnectedDevice]
    public var devices: [ConnectedDevice] {
        get { isLive ? rawDevices : [] }
        set { rawDevices = newValue }
    }
    public var stale: Bool
    public var connected: Bool

    public init(snapshot: DeviceSnapshot?, devices: [ConnectedDevice] = [], stale: Bool = false, connected: Bool = false) {
        self.rawSnapshot = snapshot; self.rawDevices = devices; self.stale = stale; self.connected = connected
    }

    public var isLive: Bool { connected && !stale && rawSnapshot != nil }
    public var model: String {
        guard let snapshot, !snapshot.model.isEmpty else { return L10n.t("待连接", "Not Connected") }
        return snapshot.model
    }
    public var statusText: String {
        if connected {
            return stale ? L10n.t("连接待确认", "Reconnecting") : L10n.t("已连接", "Connected")
        }
        return L10n.t("未连接", "Disconnected")
    }
    public var network: String {
        guard isLive, let snapshot, !snapshot.network.isEmpty else { return "—" }
        return snapshot.network
    }
    public var radio: RadioReading { snapshot?.servingRadio ?? RadioReading() }
    public var isNR: Bool { snapshot?.activeTech == .nr }
    public var signalBars: Int? { isLive ? snapshot?.signalBars : nil }
    public var deviceCount: Int? { isLive ? devices.count : nil }

    public var hasCellularSignal: Bool {
        guard isLive else { return false }
        if cellularConnected { return true }
        if radio.hasAnyValue { return true }
        if let bars = signalBars, bars > 0 { return true }
        if let plmn = radio.plmn ?? snapshot?.plmn, !plmn.isEmpty, plmn != "—" { return true }
        return false
    }

    public var shouldShowCellularSummary: Bool {
        guard isLive else { return true }
        return hasCellularSignal
    }

    public var wanAddress: String? {
        guard isLive, let address = snapshot?.wanAddress, !address.isEmpty else { return nil }
        return address
    }

    public var uptimeText: String? {
        guard isLive, let snapshot else { return nil }
        if let text = snapshot.uptime, !text.isEmpty {
            guard let seconds = Double(text) else { return text }
            return Self.uptimeDuration(seconds)
        }
        guard let seconds = snapshot.wanUptime, seconds > 0 else { return nil }
        return Self.uptimeDuration(seconds)
    }

    private static func uptimeDuration(_ seconds: Double) -> String? {
        guard let text = MetricFormatter.formatDuration(seconds) else { return nil }
        return text.hasSuffix(" 分") && !text.contains(" 小时") ? text + "钟" : text
    }

    public var smsCount: Int? { isLive ? snapshot?.smsCount : nil }
    public var uplink: UplinkMode { snapshot?.uplink ?? .unknown }
    public var uplinkAvailable: Bool { isLive && (snapshot?.uplinkAvailable ?? false) }
    public var cellularConnected: Bool { isLive && (snapshot?.cellularConnected ?? false) }
    public var ethernetConnected: Bool { isLive && (snapshot?.ethernetConnected ?? false) }

    public var ethernetAddress: String? {
        guard isLive, let address = snapshot?.ethernetAddress else { return nil }
        let trimmed = address.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty || trimmed == "0.0.0.0" ? nil : trimmed
    }

    public var bandText: String {
        guard isLive, let band = radio.band, !band.isEmpty else { return "—" }
        return band.uppercased()
    }

    public var uplinkHelp: String {
        guard isLive else { return L10n.t("未连接设备，无法确认上行可用性", "Device offline; uplink status unavailable") }
        let evidence = snapshot?.formattedUplinkEvidence ?? ""
        if uplinkAvailable {
            return L10n.t(
                "设备已确认当前上行可用（\(uplink.title)）\(evidence.isEmpty ? "" : " · \(evidence)")",
                "Uplink active (\(uplink.title))\(evidence.isEmpty ? "" : " · \(evidence)")"
            )
        }
        return L10n.t(
            "当前无法确认上行可用（\(uplink.title)）\(evidence.isEmpty ? "" : " · \(evidence)")",
            "Uplink unconfirmed (\(uplink.title))\(evidence.isEmpty ? "" : " · \(evidence)")"
        )
    }
}

// MARK: - Shared Formatting Helpers

public enum FieldFormat {
    public static func dbm(_ raw: String?) -> String? {
        guard let raw, !raw.isEmpty else { return nil }
        return raw.contains("dBm") ? raw : "\(raw) dBm"
    }
    public static func db(_ raw: String?) -> String? {
        guard let raw, !raw.isEmpty else { return nil }
        return raw.contains("dB") ? raw : "\(raw) dB"
    }
    public static func hex(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespaces)
        if trimmed.lowercased().hasPrefix("0x") { return trimmed }
        if let value = UInt64(trimmed) { return "0x" + String(value, radix: 16, uppercase: false) }
        return trimmed
    }
}

public enum RadioFormatting {
    public static func formatAmbr(_ kbps: Double?) -> String? {
        guard let kbps, kbps > 0 else { return nil }
        let value = Double(kbps)
        return value >= 1000 ? "\(Int(value / 1000)) Mbps" : "\(Int(value)) Kbps"
    }

    public static func uppercaseBand(_ raw: String, tech: RadioTech? = nil) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != "—", trimmed != "-" else { return "—" }
        let upper = trimmed.uppercased()
        if upper.hasPrefix("N") || upper.hasPrefix("B") { return upper }
        guard upper.allSatisfy(\.isNumber) else { return upper }
        return tech == .lte ? "B\(upper)" : "N\(upper)"
    }

    public static func isLockableCell(_ cell: CellRecord) -> Bool {
        (cell.tech == .nr || cell.tech == .lte) &&
        cell.channel?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false &&
        cell.channel.flatMap { Int($0.trimmingCharacters(in: .whitespacesAndNewlines)) }.map { (0...875000).contains($0) } == true &&
        Int(cell.pci.trimmingCharacters(in: .whitespacesAndNewlines)).map { (0...2000).contains($0) } == true
    }
}

public enum DeviceAccessFilter: String, CaseIterable, Identifiable, Sendable {
    case all, wifi24G, wifi5G, wired
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .all: L10n.t("全部", "All")
        case .wifi24G: "2.4 GHz"
        case .wifi5G: "5 GHz"
        case .wired: L10n.t("以太网", "Ethernet")
        }
    }
    public func matches(_ device: ConnectedDevice) -> Bool {
        switch self {
        case .all: true
        case .wifi24G: device.access == .wifi24G
        case .wifi5G: device.access == .wifi5G
        case .wired: device.access == .wired
        }
    }
}

public enum SMSRoute: Equatable, Sendable {
    case threads, thread, compose
}

public enum SMSFormatting {
    public static func initial(of phone: String) -> String {
        if let first = phone.first, first.isNumber { return String(first) }
        return String(phone.prefix(1))
    }

    public static func shortTime(_ raw: String?) -> String {
        guard let raw, raw.count >= 16 else { return raw ?? "" }
        let parts = raw.split(separator: " ")
        guard parts.count == 2 else { return raw }
        let date = String(parts[0]), time = String(parts[1])
        let hhmm = String(time.prefix(5))
        if date == dayFormatter.string(from: Date()) { return hhmm }
        let pieces = date.split(separator: "/")
        return pieces.count == 3 ? "\(pieces[1])/\(pieces[2]) \(hhmm)" : date
    }

    public static let syncTimeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        return formatter
    }()

    public static let dayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy/MM/dd"
        return formatter
    }()
}

enum DeviceRow {
    struct AccessVisualStyle {
        let foreground: Color
        let iconBackground: Color
        let border: Color
        let badgeTone: LiquidBadgeTone
    }

    static func accessTitle(for access: AccessKind) -> String {
        switch access {
        case .wifi5G: "5 GHz"
        case .wifi24G: "2.4 GHz"
        case .wired: L10n.t("以太网", "Ethernet")
        case .unknown: access.title
        }
    }

    static func accessStyle(for access: AccessKind) -> AccessVisualStyle {
        switch access {
        case .wifi5G:
            return AccessVisualStyle(
                foreground: LiquidTokens.signalInk,
                iconBackground: LiquidTokens.signalFill,
                border: LiquidTokens.signalBorder,
                badgeTone: .signal
            )
        case .wifi24G:
            return AccessVisualStyle(
                foreground: LiquidTokens.jadeInk,
                iconBackground: LiquidTokens.jadeFill,
                border: LiquidTokens.jadeBorder,
                badgeTone: .jade
            )
        case .wired:
            return AccessVisualStyle(
                foreground: LiquidTokens.wavelengthInk,
                iconBackground: LiquidTokens.wavelengthFill,
                border: LiquidTokens.wavelengthBorder,
                badgeTone: .wavelength
            )
        case .unknown:
            return AccessVisualStyle(
                foreground: LiquidTokens.inkSecondary,
                iconBackground: LiquidTokens.well,
                border: LiquidTokens.border,
                badgeTone: .neutral
            )
        }
    }

    static func onlineText(_ seconds: TimeInterval?) -> String? {
        guard let seconds, seconds.isFinite, seconds >= 0 else { return nil }
        if seconds < 60 { return L10n.t("<1 分", "<1m") }
        return MetricFormatter.formatDuration(seconds)?
            .split(separator: " ").prefix(2).joined(separator: " ")
    }
}
