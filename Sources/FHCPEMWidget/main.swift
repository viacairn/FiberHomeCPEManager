import AppKit
import SwiftUI
import WidgetKit
import FHCPECore

// MARK: - Timeline

/// Widget timeline driven by a shared file rather than by a network session.
///
/// The extension never logs in to the CPE and never reads the Keychain: it only reads the
/// non-sensitive `WidgetSnapshot` the app publishes into the App Group container. That
/// keeps the account password out of the widget process entirely and lets the widget
/// render even when the app is not running.
struct StatusEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot?
    let language: AppLanguage
}

struct StatusProvider: TimelineProvider {
    /// Age after which a `.connected` snapshot is treated as `.stale`.
    static let staleThreshold: TimeInterval = 180
    /// Conservative fallback reload interval when the main app is closed or sleeping.
    static let fallbackRefreshInterval: TimeInterval = 900

    func placeholder(in context: Context) -> StatusEntry {
        let lang = SharedSnapshotStore().readLanguage() ?? L10n.current
        let sample = WidgetSnapshot(
            state: .connected,
            model: "LG6851F",
            network: "5G",
            uplinkTitle: L10n.t("蜂窝上行", "Cellular", language: lang),
            uplinkAvailable: true,
            signalBars: 4,
            downloadBps: 102_400_000,
            uploadBps: 12_800_000,
            todayBytes: 9_420_000_000,
            monthBytes: 126_800_000_000,
            deviceCount: 9,
            language: lang
        )
        return StatusEntry(date: .now, snapshot: sample, language: lang)
    }

    func getSnapshot(in context: Context, completion: @escaping (StatusEntry) -> Void) {
        if context.isPreview {
            completion(placeholder(in: context))
            return
        }
        let now = Date.now
        let snapshot = normalized(load(), at: now)
        completion(StatusEntry(date: now, snapshot: snapshot, language: resolveLanguage(for: snapshot)))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<StatusEntry>) -> Void) {
        let now = Date.now
        let current = normalized(load(), at: now)
        let lang = resolveLanguage(for: current)

        var entries = [StatusEntry(date: now, snapshot: current, language: lang)]
        if let live = current, live.state == .connected {
            // Schedule a second precomputed entry at the staleness boundary so WidgetKit
            // flips the UI to `.stale` automatically without waking the extension every
            // couple of minutes when the main app is closed or the Mac sleeps.
            let expiry = live.updated.addingTimeInterval(Self.staleThreshold)
            let staleDate = min(now.addingTimeInterval(Self.staleThreshold),
                                max(now.addingTimeInterval(1), expiry))
            var staleCopy = live
            staleCopy.state = .stale
            entries.append(StatusEntry(date: staleDate, snapshot: staleCopy, language: lang))
        }

        // The app reloads timelines after every fresh sample, so this fallback policy only
        // runs when the app is not actively pushing updates.
        let nextRefresh = now.addingTimeInterval(Self.fallbackRefreshInterval)
        completion(Timeline(entries: entries, policy: .after(nextRefresh)))
    }

    private func load() -> WidgetSnapshot? {
        SharedSnapshotStore().read()
    }

    private func normalized(_ snapshot: WidgetSnapshot?, at now: Date) -> WidgetSnapshot? {
        guard var snapshot else { return nil }
        if snapshot.state == .connected,
           now.timeIntervalSince(snapshot.updated) >= Self.staleThreshold {
            snapshot.state = .stale
        }
        return snapshot
    }

    private func resolveLanguage(for snapshot: WidgetSnapshot?) -> AppLanguage {
        snapshot?.language ?? SharedSnapshotStore().readLanguage() ?? L10n.current
    }
}

// MARK: - Widget declaration

struct FiberHomeCPEManagerStatusWidget: Widget {
    private var widgetLanguage: AppLanguage {
        SharedSnapshotStore().readLanguage() ?? L10n.current
    }

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetKind.status, provider: StatusProvider()) { entry in
            StatusWidgetView(snapshot: entry.snapshot, fallbackLanguage: entry.language)
                .containerBackground(for: .widget) { WidgetBackground() }
        }
        .configurationDisplayName(L10n.t("CPE 状态", "CPE Status", language: widgetLanguage))
        .description(L10n.t(
            "显示蜂窝信号、上下行速率与流量，不包含账号信息。",
            "Shows cellular signal, upload/download speeds, and traffic without account credentials.",
            language: widgetLanguage
        ))
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

enum WidgetKind {
    static let status = "FiberHomeCPEManagerStatus"
}

@main
struct FiberHomeCPEManagerWidgetBundle: WidgetBundle {
    var body: some Widget { FiberHomeCPEManagerStatusWidget() }
}

// MARK: - Background & Palette

/// The system supplies the widget container; we only add a matching tint. Liquid Glass is
/// not available to widget containers, so no `glassEffect` is used here.
struct WidgetBackground: View {
    var body: some View {
        if #available(macOS 26.0, *) {
            ContainerRelativeShape().fill(.clear)
        } else {
            ContainerRelativeShape().fill(.regularMaterial)
        }
    }
}

enum StatusTone {
    case positive, warning, destructive, neutral
}

private enum WidgetPalette {
    private static func dynamic(light: NSColor, dark: NSColor) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
        })
    }

    private static func srgb(_ hex: UInt32, alpha: CGFloat = 1) -> NSColor {
        let r = CGFloat((hex >> 16) & 0xFF) / 255
        let g = CGFloat((hex >> 8) & 0xFF) / 255
        let b = CGFloat(hex & 0xFF) / 255
        return NSColor(srgbRed: r, green: g, blue: b, alpha: alpha)
    }

    // Shadcn-aligned semantic tokens (Emerald / Amber / Red / Zinc)
    static let positiveInk = dynamic(light: srgb(0x047857), dark: srgb(0x34D399))
    static let positiveFill = dynamic(light: srgb(0x047857, alpha: 0.11), dark: srgb(0x064E3B, alpha: 0.55))
    static let positiveBorder = dynamic(light: srgb(0x047857, alpha: 0.24), dark: srgb(0x059669, alpha: 0.55))

    static let warningInk = dynamic(light: srgb(0xB45309), dark: srgb(0xFBBF24))
    static let warningFill = dynamic(light: srgb(0xD97706, alpha: 0.12), dark: srgb(0x78350F, alpha: 0.45))
    static let warningBorder = dynamic(light: srgb(0xD97706, alpha: 0.28), dark: srgb(0xD97706, alpha: 0.55))

    static let destructiveInk = dynamic(light: srgb(0xDC2626), dark: srgb(0xF87171))
    static let destructiveFill = dynamic(light: srgb(0xDC2626, alpha: 0.10), dark: srgb(0x7F1D1D, alpha: 0.45))
    static let destructiveBorder = dynamic(light: srgb(0xDC2626, alpha: 0.24), dark: srgb(0xDC2626, alpha: 0.55))

    static let neutralFill = Color.primary.opacity(0.06)
    static let neutralBorder = Color.primary.opacity(0.11)

    static let wellFill = Color.primary.opacity(0.05)
    static let wellBorder = Color.primary.opacity(0.08)
    static let divider = Color.primary.opacity(0.10)

    static func dot(for tone: StatusTone) -> Color {
        switch tone {
        case .positive: positiveInk
        case .warning: warningInk
        case .destructive: destructiveInk
        case .neutral: .secondary
        }
    }

    static func pillInk(for tone: StatusTone) -> Color {
        switch tone {
        case .positive: positiveInk
        case .warning: warningInk
        case .destructive: destructiveInk
        case .neutral: .secondary
        }
    }

    static func pillFill(for tone: StatusTone) -> Color {
        switch tone {
        case .positive: positiveFill
        case .warning: warningFill
        case .destructive: destructiveFill
        case .neutral: neutralFill
        }
    }

    static func pillBorder(for tone: StatusTone) -> Color {
        switch tone {
        case .positive: positiveBorder
        case .warning: warningBorder
        case .destructive: destructiveBorder
        case .neutral: neutralBorder
        }
    }
}

// MARK: - Views

struct StatusWidgetView: View {
    let snapshot: WidgetSnapshot?
    var fallbackLanguage: AppLanguage? = nil
    @Environment(\.widgetFamily) private var family

    private var lang: AppLanguage {
        snapshot?.language ?? fallbackLanguage ?? SharedSnapshotStore().readLanguage() ?? L10n.current
    }

    var body: some View {
        switch family {
        case .systemSmall: small
        case .systemLarge: large
        default: medium
        }
    }

    // MARK: Small — signal, hero download well, status pill

    private var small: some View {
        VStack(alignment: .leading, spacing: 6) {
            header(compact: true, signalHeight: 10, ratSize: 12)
            Spacer(minLength: 2)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 3) {
                    Text("↓")
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundStyle(.secondary)
                    Text(L10n.t("下行速率", "Download", language: lang))
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
                ValueWithUnit(value: downloadFormatted?.value, unit: downloadFormatted?.unit, size: 24)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 9)
            .padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(WidgetPalette.wellFill))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(WidgetPalette.wellBorder, lineWidth: 0.75))
            Spacer(minLength: 2)
            Text(footnote)
                .font(.system(size: 9.5, weight: .medium))
                .foregroundStyle(.tertiary)
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityText)
    }

    // MARK: Medium — 2x2 structured metric wells

    private var medium: some View {
        VStack(alignment: .leading, spacing: 6) {
            header(compact: false, signalHeight: 10.5, ratSize: 12.5)
            VStack(spacing: 6) {
                HStack(spacing: 6) {
                    metricWell(
                        title: L10n.t("下行速率", "Download", language: lang),
                        indicator: .arrow("↓"),
                        kind: .rate,
                        value: metric(\.downloadBps),
                        large: false
                    )
                    metricWell(
                        title: L10n.t("上行速率", "Upload", language: lang),
                        indicator: .arrow("↑"),
                        kind: .rate,
                        value: metric(\.uploadBps),
                        large: false
                    )
                }
                HStack(spacing: 6) {
                    metricWell(
                        title: L10n.t("今日流量", "Today", language: lang),
                        indicator: .symbol("sun.max"),
                        kind: .bytes,
                        value: metric(\.todayBytes),
                        large: false
                    )
                    metricWell(
                        title: L10n.t("本月流量", "Month", language: lang),
                        indicator: .symbol("calendar"),
                        kind: .bytes,
                        value: metric(\.monthBytes),
                        large: false
                    )
                }
            }
            HStack(spacing: 8) {
                Text(modelName)
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 4)
                Text(footnote)
                    .font(.system(size: 9.5))
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityText)
    }

    // MARK: Large — header, 2x2 metric wells, metadata pills, freshness

    private var large: some View {
        VStack(alignment: .leading, spacing: 10) {
            header(compact: false, signalHeight: 13, ratSize: 15)
            Rectangle()
                .fill(WidgetPalette.divider)
                .frame(height: 1)
            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    metricWell(
                        title: L10n.t("下行速率", "Download", language: lang),
                        indicator: .arrow("↓"),
                        kind: .rate,
                        value: metric(\.downloadBps),
                        large: true
                    )
                    metricWell(
                        title: L10n.t("上行速率", "Upload", language: lang),
                        indicator: .arrow("↑"),
                        kind: .rate,
                        value: metric(\.uploadBps),
                        large: true
                    )
                }
                HStack(spacing: 8) {
                    metricWell(
                        title: L10n.t("今日流量", "Today", language: lang),
                        indicator: .symbol("sun.max"),
                        kind: .bytes,
                        value: metric(\.todayBytes),
                        large: true
                    )
                    metricWell(
                        title: L10n.t("本月流量", "Month", language: lang),
                        indicator: .symbol("calendar"),
                        kind: .bytes,
                        value: metric(\.monthBytes),
                        large: true
                    )
                }
            }
            Rectangle()
                .fill(WidgetPalette.divider)
                .frame(height: 1)
            HStack(spacing: 6) {
                MetadataPill(title: modelName, systemImage: "wifi.router")
                Spacer(minLength: 4)
                if let count = live?.deviceCount {
                    MetadataPill(
                        title: L10n.t("\(count) 台在线", "\(count) online", language: lang),
                        systemImage: "laptopcomputer.and.iphone"
                    )
                }
            }
            Text(footnote)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.tertiary)
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityText)
    }

    // MARK: Shared pieces

    private func header(compact: Bool, signalHeight: CGFloat, ratSize: CGFloat) -> some View {
        HStack(spacing: compact ? 4 : 6) {
            HStack(spacing: compact ? 4 : 5) {
                SignalGlyph(level: bars, height: signalHeight)
                Text(network)
                    .font(.system(size: ratSize, weight: .bold))
                    .foregroundStyle(live == nil ? .secondary : .primary)
                    .lineLimit(1)
            }
            .layoutPriority(1)
            Spacer(minLength: 4)
            StatusPill(title: uplinkTitle, tone: statusTone, dotColor: lampColor, compact: compact)
        }
    }

    private enum MetricKind { case rate, bytes }
    private enum MetricIndicator { case arrow(String), symbol(String) }

    private func metricWell(
        title: String,
        indicator: MetricIndicator,
        kind: MetricKind,
        value: Double?,
        large: Bool
    ) -> some View {
        let formatted: (value: String, unit: String)? = switch kind {
        case .rate: MetricFormatter.bitRate(value)
        case .bytes: MetricFormatter.bytes(value)
        }
        return VStack(alignment: .leading, spacing: large ? 5 : 1.5) {
            HStack(spacing: 3) {
                switch indicator {
                case .arrow(let glyph):
                    Text(glyph)
                        .font(.system(size: large ? 10.5 : 9.5, weight: .bold))
                        .foregroundStyle(.secondary)
                case .symbol(let name):
                    Image(systemName: name)
                        .font(.system(size: large ? 9.5 : 8.5, weight: .medium))
                        .foregroundStyle(.secondary)
                }
                Text(title)
                    .font(.system(size: large ? 10.5 : 9, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            ValueWithUnit(value: formatted?.value, unit: formatted?.unit, size: large ? 22 : 15.5)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .padding(.horizontal, large ? 11 : 8)
        .padding(.vertical, large ? 10 : 4.5)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(WidgetPalette.wellFill))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(WidgetPalette.wellBorder, lineWidth: 0.75))
    }

    // MARK: Data accessors

    private var live: WidgetSnapshot? { snapshot?.isLive == true ? snapshot : nil }
    private var bars: Int? { live?.signalBars }
    private var network: String { live?.network ?? "—" }
    private var downloadFormatted: (value: String, unit: String)? { MetricFormatter.bitRate(live?.downloadBps) }

    private var uplinkTitle: String {
        guard let snapshot else { return L10n.t("待连接", "Offline", language: lang) }
        switch snapshot.state {
        case .unconfigured:
            return L10n.t("待连接", "Offline", language: lang)
        case .disconnected:
            return L10n.t("未连接", "Disconnected", language: lang)
        case .connected, .stale:
            return snapshot.uplinkTitle.isEmpty
                ? L10n.t("待连接", "Offline", language: lang)
                : snapshot.uplinkTitle
        }
    }

    private var modelName: String {
        guard let model = snapshot?.model, !model.isEmpty, model != "—" else {
            return "FiberHomeCPEManager"
        }
        return model
    }

    private var statusTone: StatusTone {
        if let live {
            return live.uplinkAvailable ? .positive : .destructive
        }
        if snapshot?.state == .stale {
            return .warning
        }
        return .neutral
    }

    /// Semantic status indicator color: green/red only when live, warm amber when stale,
    /// and `.secondary` when unconfigured or disconnected.
    private var lampColor: Color {
        WidgetPalette.dot(for: statusTone)
    }

    private func metric(_ keyPath: KeyPath<WidgetSnapshot, Double?>) -> Double? {
        guard let live else { return nil }
        return live[keyPath: keyPath]
    }

    private var footnote: String {
        guard let snapshot else {
            return L10n.t("打开 FiberHomeCPEManager 连接", "Open app to connect", language: lang)
        }
        switch snapshot.state {
        case .connected:
            let timeText = snapshot.updated.formatted(date: .omitted, time: .shortened)
            return L10n.t("更新于 \(timeText)", "Updated \(timeText)", language: lang)
        case .stale:
            return L10n.t("数据可能已过期", "Data may be stale", language: lang)
        case .disconnected:
            return L10n.t("未连接", "Disconnected", language: lang)
        case .unconfigured:
            return L10n.t("打开 FiberHomeCPEManager 连接", "Open app to connect", language: lang)
        }
    }

    private var accessibilityText: String {
        let separator = L10n.t("，", ", ", language: lang)
        guard let live else {
            if snapshot?.state == .stale {
                return ["FiberHomeCPEManager", modelName, footnote].joined(separator: separator)
            }
            return ["FiberHomeCPEManager", footnote].joined(separator: separator)
        }
        let noData = L10n.t("无数据", "No data", language: lang)
        let downRate = MetricFormatter.bitRate(live.downloadBps).map { "\($0.value) \($0.unit)" } ?? noData
        let uplinkStatus = live.uplinkAvailable
            ? L10n.t("上行可用", "Uplink available", language: lang)
            : L10n.t("上行不可用", "Uplink unavailable", language: lang)

        var parts = [
            "FiberHomeCPEManager",
            live.network,
            L10n.t("下行速率 \(downRate)", "Download \(downRate)", language: lang)
        ]

        if family == .systemMedium || family == .systemLarge {
            let upRate = MetricFormatter.bitRate(live.uploadBps).map { "\($0.value) \($0.unit)" } ?? noData
            let todayTraffic = MetricFormatter.bytes(live.todayBytes).map { "\($0.value) \($0.unit)" } ?? noData
            let monthTraffic = MetricFormatter.bytes(live.monthBytes).map { "\($0.value) \($0.unit)" } ?? noData

            parts.append(L10n.t("上行速率 \(upRate)", "Upload \(upRate)", language: lang))
            parts.append(L10n.t("今日流量 \(todayTraffic)", "Today \(todayTraffic)", language: lang))
            parts.append(L10n.t("本月流量 \(monthTraffic)", "Month \(monthTraffic)", language: lang))
            parts.append(L10n.t("型号 \(modelName)", "Model \(modelName)", language: lang))
            if let count = live.deviceCount {
                parts.append(L10n.t(
                    "\(count) 台在线",
                    count == 1 ? "1 device online" : "\(count) devices online",
                    language: lang
                ))
            }
        }

        parts.append(uplinkStatus)
        parts.append(footnote)
        return parts.joined(separator: separator)
    }
}

// MARK: - Components

/// Semantic status capsule matching the app's ShadcnBadge aesthetic.
struct StatusPill: View {
    let title: String
    let tone: StatusTone
    let dotColor: Color
    var compact: Bool = false

    var body: some View {
        HStack(spacing: compact ? 3.5 : 4.5) {
            Circle()
                .fill(dotColor)
                .frame(width: compact ? 5.5 : 6, height: compact ? 5.5 : 6)
            Text(title)
                .font(.system(size: compact ? 9 : 10, weight: .semibold))
                .foregroundStyle(WidgetPalette.pillInk(for: tone))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .padding(.horizontal, compact ? 6 : 7.5)
        .padding(.vertical, compact ? 2 : 2.5)
        .background(Capsule(style: .continuous).fill(WidgetPalette.pillFill(for: tone)))
        .overlay(Capsule(style: .continuous).strokeBorder(WidgetPalette.pillBorder(for: tone), lineWidth: 0.75))
    }
}

/// Compact metadata pill used in the Large widget footer.
struct MetadataPill: View {
    let title: String
    let systemImage: String

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: systemImage)
                .font(.system(size: 9.5, weight: .medium))
                .foregroundStyle(.secondary)
            Text(title)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .padding(.horizontal, 7.5)
        .padding(.vertical, 3.5)
        .background(Capsule(style: .continuous).fill(WidgetPalette.wellFill))
        .overlay(Capsule(style: .continuous).strokeBorder(WidgetPalette.wellBorder, lineWidth: 0.75))
    }
}

/// Small, static four-bar glyph matching the menu-bar icon.
struct SignalGlyph: View {
    let level: Int?
    var height: CGFloat = 10

    var body: some View {
        let barWidth: CGFloat = height >= 12 ? 2.5 : 2.2
        HStack(alignment: .bottom, spacing: 1.8) {
            ForEach(0..<4, id: \.self) { index in
                RoundedRectangle(cornerRadius: 0.9, style: .continuous)
                    .fill(index < (level ?? 0) ? Color.primary : Color.primary.opacity(0.20))
                    .frame(width: barWidth, height: height * CGFloat(index + 1) / 4 + 1)
            }
        }
        .frame(height: height + 1, alignment: .bottom)
    }
}

/// Tabular numeral readout; omits the unit entirely when no value is available.
struct ValueWithUnit: View {
    let value: String?
    let unit: String?
    var size: CGFloat = 20

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 2) {
            Text(value ?? "—")
                .font(.system(size: size, weight: .semibold).monospacedDigit())
                .foregroundStyle(value == nil ? .secondary : .primary)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            if let value, !value.isEmpty, let unit, !unit.isEmpty {
                Text(unit)
                    .font(.system(size: max(9, size * 0.42), weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
    }
}
