import SwiftUI
import Foundation
import FHCPECore

public enum AppNoticeTone: Equatable, Sendable { case info, success, error }

public struct AppNotice: Identifiable {
    public let id: UUID
    public let message: String
    public let tone: AppNoticeTone
    let expiresAt: TimeInterval
    let actionTitle: String?
    let action: (@MainActor () -> Void)?
}

/// One in-memory lifetime for every notification, including while a page is hidden.
@MainActor @Observable public final class AppNoticeCenter {
    public private(set) var notices: [AppNotice] = []
    @ObservationIgnored private var expiryTask: Task<Void, Never>?
    @ObservationIgnored private let now: () -> TimeInterval
    @ObservationIgnored private let lifetime: TimeInterval
    @ObservationIgnored private let automaticDismissal: Bool

    public convenience init() { self.init(lifetime: 10) }

    init(lifetime: TimeInterval = 10, now: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime },
         automaticDismissal: Bool = true) {
        self.lifetime = lifetime; self.now = now; self.automaticDismissal = automaticDismissal
    }

    deinit { expiryTask?.cancel() }

    public func show(_ message: String, tone: AppNoticeTone = .info,
                     actionTitle: String? = nil, action: (@MainActor () -> Void)? = nil) {
        guard !message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        notices.removeAll { $0.message == message && $0.tone == tone }
        notices.append(AppNotice(id: UUID(), message: message, tone: tone, expiresAt: now() + lifetime,
                                 actionTitle: actionTitle, action: action))
        scheduleExpiry()
    }

    public func dismiss(_ id: UUID) {
        notices.removeAll { $0.id == id }
        scheduleExpiry()
    }

    func expire() {
        let instant = now()
        notices.removeAll { $0.expiresAt <= instant }
        scheduleExpiry()
    }

    private func scheduleExpiry() {
        expiryTask?.cancel()
        expiryTask = nil
        guard automaticDismissal, let deadline = notices.map(\.expiresAt).min() else { return }
        let delay = max(0, deadline - now())
        expiryTask = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(delay)) }
            catch { return }
            guard !Task.isCancelled else { return }
            self?.expire()
        }
    }
}

private struct AppNoticeCenterKey: EnvironmentKey {
    static let defaultValue: AppNoticeCenter? = nil
}

extension EnvironmentValues {
    var appNotices: AppNoticeCenter? {
        get { self[AppNoticeCenterKey.self] }
        set { self[AppNoticeCenterKey.self] = newValue }
    }
}

extension View {
    func appReminder(_ message: String?, tone: AppNoticeTone = .error) -> some View {
        modifier(AppReminder(message: message, tone: tone))
    }

    /// Sheets inherit the center but need their own overlay above the sheet's content.
    func appNoticeOverlay(top: CGFloat = 8) -> some View {
        modifier(AppNoticeOverlay(top: top))
    }
}

private struct AppReminder: ViewModifier {
    @Environment(\.appNotices) private var center
    let message: String?
    let tone: AppNoticeTone
    private struct Value: Equatable { let message: String?; let tone: AppNoticeTone }

    func body(content: Content) -> some View {
        content.onChange(of: Value(message: message, tone: tone), initial: true) { _, value in
            if let message = value.message { center?.show(message, tone: value.tone) }
        }
    }
}

private struct AppNoticeOverlay: ViewModifier {
    @Environment(\.appNotices) private var center
    let top: CGFloat
    func body(content: Content) -> some View {
        content.overlay(alignment: .top) {
            if let center {
                AppNoticeStack(center: center)
                    .padding(.horizontal, Theme.contentPadding)
                    .padding(.top, top)
            }
        }
    }
}

struct AppNoticeStack: View {
    @Bindable var center: AppNoticeCenter
    @State private var contentHeight: CGFloat = 0

    var body: some View {
        Group {
            if !center.notices.isEmpty {
                if contentHeight > 200 {
                    ScrollView(.vertical) { bubbles }
                        .scrollIndicators(.hidden)
                        .frame(height: 200)
                } else {
                    bubbles
                }
            }
        }
        .onChange(of: center.notices.isEmpty) { _, isEmpty in
            if isEmpty { contentHeight = 0 }
        }
    }

    private var bubbles: some View {
        VStack(spacing: 6) {
            ForEach(center.notices.reversed()) { notice in bubble(notice) }
        }
        .padding(.vertical, 4)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
    }

    private func bubble(_ notice: AppNotice) -> some View {
        let style: (fg: Color, tint: Color, border: Color, symbol: String) = switch notice.tone {
        case .info: (LiquidTokens.signalInk, LiquidTokens.signal.opacity(0.10), LiquidTokens.signalBorder, "info.circle.fill")
        case .success: (LiquidTokens.jadeInk, LiquidTokens.jadeFill, LiquidTokens.jadeBorder, "checkmark.circle.fill")
        case .error: (LiquidTokens.vermilionInk, LiquidTokens.vermilionFill, LiquidTokens.vermilionBorder, "exclamationmark.octagon.fill")
        }
        let shape = RoundedRectangle(cornerRadius: LiquidTokens.Radius.card, style: .continuous)
        return HStack(alignment: .top, spacing: 8) {
            Image(systemName: style.symbol)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(style.fg)
                .frame(height: 20)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                Text(notice.message)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(LiquidTokens.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                    .padding(.top, 2)
                if let title = notice.actionTitle, let action = notice.action {
                    Button(title) { center.dismiss(notice.id); action() }
                        .buttonStyle(LiquidButtonStyle(.glass, size: .xs, pill: true))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button { center.dismiss(notice.id) } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(LiquidTokens.inkSecondary)
                    .frame(width: 20, height: 20)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(L10n.t("关闭提醒", "Dismiss notification"))
            .accessibilityLabel(L10n.t("关闭提醒", "Dismiss notification"))
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .liquidGlass(in: shape, tint: style.tint, fallbackFill: LiquidTokens.cardProminent, shadowRadius: 10)
        .overlay(shape.strokeBorder(style.border, lineWidth: 0.85))
    }
}
