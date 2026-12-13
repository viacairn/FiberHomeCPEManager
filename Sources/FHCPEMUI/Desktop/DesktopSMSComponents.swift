import SwiftUI
import FHCPECore

struct SMSMessageBubble: View {
    let message: SMSMessage
    let timeText: String

    var body: some View {
        let bubbleShape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        HStack(alignment: .bottom, spacing: 0) {
            if message.isSent { Spacer(minLength: 0) }
            VStack(alignment: message.isSent ? .trailing : .leading, spacing: 3) {
                Text(message.body)
                    .font(.system(size: 12, weight: .regular))
                    .lineSpacing(2.5)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8.5)
                    .background(
                        bubbleShape
                            .fill(message.isSent ? LiquidTokens.signal : LiquidTokens.cardProminent)
                            .shadow(color: LiquidTokens.shadow, radius: 3, x: 0, y: 1)
                    )
                    .overlay(
                        bubbleShape.strokeBorder(
                            message.isSent ? LiquidTokens.specularTop.opacity(0.25) : LiquidTokens.border,
                            lineWidth: 0.85
                        )
                    )
                    .foregroundStyle(message.isSent ? LiquidTokens.signalForeground : LiquidTokens.ink)
                HStack(spacing: 4) {
                    if message.isSent {
                        Text(message.id.hasPrefix("local-sent-")
                             ? L10n.t("发送中", "Sending")
                             : L10n.t("已发送", "Sent"))
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundStyle(LiquidTokens.inkTertiary)
                    }
                    Text(timeText)
                        .font(.system(size: 9.5, weight: .medium).monospacedDigit())
                        .foregroundStyle(LiquidTokens.inkSecondary)
                        .lineLimit(1)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .containerRelativeFrame(.horizontal, alignment: message.isSent ? .trailing : .leading) { width, _ in width * 0.72 }
            if !message.isSent { Spacer(minLength: 0) }
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(L10n.t(
            "\(message.isSent ? "已发送" : "已接收")，\(message.body)",
            "\(message.isSent ? "Sent" : "Received"), \(message.body)"
        ))
    }
}

struct SMSThreadRow: View {
    let thread: SMSThread
    let initial: String
    let timeText: String
    let isLive: Bool
    var isSelected: Bool = false
    let onSelect: () -> Void
    @State private var hovering = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: LiquidTokens.Radius.control, style: .continuous)
        Button {
            guard isLive else { return }
            onSelect()
        } label: {
            HStack(alignment: .top, spacing: 10) {
                ZStack(alignment: .topTrailing) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(thread.unreadCount > 0 || isSelected ? LiquidTokens.signalFill : LiquidTokens.well)
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .strokeBorder(thread.unreadCount > 0 || isSelected ? LiquidTokens.signalBorder : LiquidTokens.border, lineWidth: 0.75)
                        Text(initial)
                            .font(.system(size: 12.5, weight: .bold))
                            .foregroundStyle(thread.unreadCount > 0 || isSelected ? LiquidTokens.signalInk : LiquidTokens.inkSecondary)
                    }
                    .frame(width: 32, height: 32)
                    if thread.unreadCount > 0 {
                        Circle()
                            .fill(LiquidTokens.signal)
                            .frame(width: 8, height: 8)
                            .overlay(Circle().strokeBorder(LiquidTokens.cardProminent, lineWidth: 1.5))
                            .offset(x: 2, y: -2)
                    }
                }

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 5) {
                        Text(thread.phone)
                            .font(.system(size: 12.5, weight: thread.unreadCount > 0 ? .bold : .semibold))
                            .foregroundStyle(LiquidTokens.ink)
                            .lineLimit(1)
                        if thread.messages.count > 1 {
                            LiquidBadge("\(thread.messages.count)", tone: .neutral, compact: true)
                        }
                        Spacer(minLength: 4)
                        Text(timeText)
                            .font(.system(size: 10, weight: .medium).monospacedDigit())
                            .foregroundStyle(LiquidTokens.inkTertiary)
                            .fixedSize()
                    }
                    Text(thread.preview)
                        .font(.system(size: 11, weight: thread.unreadCount > 0 ? .medium : .regular))
                        .foregroundStyle(thread.unreadCount > 0 ? LiquidTokens.ink : LiquidTokens.inkSecondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 8)
            .background(isSelected ? LiquidTokens.signalFill : (hovering ? LiquidTokens.cardHover : .clear), in: shape)
            .overlay(shape.strokeBorder(isSelected ? LiquidTokens.signalBorder : .clear, lineWidth: 0.75))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityLabel("\(thread.phone), \(thread.preview)")
        .accessibilityValue(thread.unreadCount > 0
                            ? L10n.t("\(thread.unreadCount) 条未读", "\(thread.unreadCount) unread")
                            : "")
    }
}

struct MessageInitialScrollAnchor: ViewModifier {
    @ViewBuilder func body(content: Content) -> some View {
        if #available(macOS 15.0, *) {
            content
                .defaultScrollAnchor(.bottom, for: .initialOffset)
                .defaultScrollAnchor(.top, for: .alignment)
        } else {
            content
        }
    }
}
