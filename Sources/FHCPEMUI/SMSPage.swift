import SwiftUI
import FHCPECore

/// SMS page with shadcn thread cards, high-contrast IM message bubbles, and crisp bottom composer.
public struct SMSPage: View {
    public enum Route: Equatable { case threads, thread, compose }

    public let threads: [SMSThread]
    public let route: Route
    public let selectedThread: SMSThread?
    public let busy: Bool
    public let lastSync: Date?
    public let isLive: Bool
    @Binding public var draftNumber: String
    @Binding public var draftBody: String
    @Binding public var replyBody: String
    public let onReload: () -> Void
    public let onSend: () -> Void
    public let onSelect: (SMSThread) -> Void
    public let onBack: () -> Void
    public let onCompose: () -> Void
    public let onMarkRead: (SMSThread) -> Void
    public let onSendReply: (SMSThread, String) -> Void

    public init(threads: [SMSThread], route: Route, selectedThread: SMSThread?,
                busy: Bool,
                lastSync: Date? = nil, isLive: Bool = true,
                draftNumber: Binding<String>, draftBody: Binding<String>,
                replyBody: Binding<String>,
                onReload: @escaping () -> Void, onSend: @escaping () -> Void,
                onSelect: @escaping (SMSThread) -> Void, onBack: @escaping () -> Void,
                onCompose: @escaping () -> Void, onMarkRead: @escaping (SMSThread) -> Void,
                onSendReply: @escaping (SMSThread, String) -> Void) {
        self.threads = threads; self.route = route; self.selectedThread = selectedThread
        self.busy = busy
        self.lastSync = lastSync; self.isLive = isLive
        self._draftNumber = draftNumber; self._draftBody = draftBody
        self._replyBody = replyBody
        self.onReload = onReload; self.onSend = onSend
        self.onSelect = onSelect; self.onBack = onBack
        self.onCompose = onCompose; self.onMarkRead = onMarkRead
        self.onSendReply = onSendReply
    }

    private var activeThread: SMSThread? {
        guard isLive else { return nil }
        if let selectedThread { return selectedThread }
        let trimmed = draftNumber.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return threads.first { $0.phone == trimmed }
    }

    public var body: some View {
        VStack(spacing: 0) {
            if isLive {
                switch route {
                case .threads:
                    threadList
                case .thread, .compose:
                    imWindow
                }
            } else {
                disconnectedState
            }
        }
    }

    private var disconnectedState: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            ShadcnEmptyState(
                symbol: "wifi.slash",
                title: L10n.t("设备已断开连接", "Device Disconnected"),
                subtitle: L10n.t("连接设备后可读取和发送短信。", "Connect to your CPE to read and send SMS messages.")
            )
            .padding(.horizontal, Theme.contentPadding)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Level 1: Conversations

    private var threadList: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                PanelHeading(L10n.t("短信会话", "Messages"))
                if let count = unreadTotal {
                    ShadcnBadge("\(count)", variant: .accent, compact: true)
                        .accessibilityLabel(L10n.t("\(count) 条未读", "\(count) unread"))
                }
                if let lastSync {
                    Text(L10n.t("同步 \(Self.syncTimeFormatter.string(from: lastSync))",
                                "Synced \(Self.syncTimeFormatter.string(from: lastSync))"))
                        .font(.system(size: 9.5, weight: .medium).monospacedDigit())
                        .foregroundStyle(ShadcnTokens.subtleForeground)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
                Spacer(minLength: 4)
                Button(action: onReload) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 11, weight: .semibold))
                }
                .buttonStyle(ShadcnButtonStyle(.outline, size: .iconSm, pill: true))
                .help(L10n.t("重新读取短信", "Reload messages"))
                .accessibilityLabel(L10n.t("重新读取短信", "Reload messages"))

                Button(action: onCompose) {
                    Image(systemName: "square.and.pencil")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(ShadcnTokens.accentInk)
                }
                .buttonStyle(ShadcnButtonStyle(.outline, size: .iconSm, pill: true))
                .help(L10n.t("新消息", "New message"))
                .accessibilityLabel(L10n.t("新消息", "New message"))
            }
            .padding(.horizontal, Theme.contentPadding)
            .padding(.top, 10)
            .padding(.bottom, 8)

            if threads.isEmpty {
                emptyState
            } else {
                ScrollView(.vertical) {
                    ShadcnCard(padding: 4, spacing: 0) {
                        ForEach(threads) { thread in
                            SMSThreadRow(
                                thread: thread,
                                initial: initial(of: thread.phone),
                                timeText: shortTime(thread.lastMessage?.date),
                                isLive: isLive
                            ) {
                                onSelect(thread)
                                onMarkRead(thread)
                            }
                            if thread.id != threads.last?.id {
                                ShadcnSeparator(leadingInset: 48, trailingInset: 8)
                            }
                        }
                    }
                    .padding(.horizontal, Theme.contentPadding)
                    .padding(.bottom, Theme.contentPadding)
                }
                .scrollIndicators(.automatic)
            }
        }
    }

    private var unreadTotal: Int? {
        let total = threads.reduce(0) { $0 + $1.unreadCount }
        return total > 0 ? total : nil
    }

    // MARK: - Level 2: IM Chat Window

    private var imWindow: some View {
        VStack(spacing: 0) {
            imHeaderBar

            ScrollViewReader { proxy in
                ScrollView(.vertical) {
                    if let thread = activeThread, !thread.messages.isEmpty {
                        LazyVStack(spacing: 10) {
                            ForEach(thread.messages) { message in
                                bubble(message)
                                    .id(message.id)
                            }
                        }
                        .padding(.horizontal, Theme.contentPadding)
                        .padding(.vertical, 10)
                    } else {
                        imEmptyConversationState
                    }
                }
                .scrollIndicators(.automatic)
                .scrollClipDisabled(false)
                .modifier(MessageInitialScrollAnchor())
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    imInputBar
                        .fixedSize(horizontal: false, vertical: true)
                }
                .task(id: activeThread.map { "\($0.id):\($0.messages.last?.id ?? "")" }) {
                    await Task.yield()
                    guard !Task.isCancelled else { return }
                    scrollToBottom(proxy)
                }
            }
            .frame(maxHeight: .infinity)
        }
    }

    private var imHeaderBar: some View {
        VStack(spacing: 0) {
            Group {
                if let selectedThread {
                    SymmetricSMSHeaderLayout(spacing: 8, maximumCenterWidth: 220) {
                        imBackButton
                        imThreadTitle(selectedThread)
                        imReloadButton
                    }
                } else {
                    HStack(spacing: 8) {
                        imBackButton
                        imRecipientInput.frame(maxWidth: .infinity)
                    }
                }
            }
            .padding(.horizontal, Theme.contentPadding)
            .padding(.vertical, 8)

            ShadcnSeparator()
        }
    }

    private var imBackButton: some View {
        Button(action: onBack) {
            HStack(spacing: 3) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 10, weight: .semibold))
                Text(L10n.t("会话", "Chats"))
                    .font(.system(size: 11, weight: .medium))
            }
        }
        .buttonStyle(ShadcnButtonStyle(.outline, size: .sm, pill: true))
        .accessibilityLabel(L10n.t("返回短信会话列表", "Back to messages"))
    }

    private var imReloadButton: some View {
        Button(action: onReload) {
            Image(systemName: "arrow.clockwise")
                .font(.system(size: 11, weight: .semibold))
        }
        .buttonStyle(ShadcnButtonStyle(.outline, size: .iconSm, pill: true))
        .help(L10n.t("同步最新短信", "Sync messages"))
        .accessibilityLabel(L10n.t("同步最新短信", "Sync messages"))
    }

    private func imThreadTitle(_ thread: SMSThread) -> some View {
        VStack(spacing: 1) {
            ViewThatFits(in: .horizontal) {
                imPhoneText(thread.phone)
                OverflowPhoneTitle(phone: thread.phone)
                    .frame(height: 16)
                    .accessibilityIdentifier("sms.phoneOverflow")
                    .id(thread.id)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 16)
            Text(L10n.t("共 \(thread.messages.count) 条消息",
                        thread.messages.count == 1 ? "1 message" : "\(thread.messages.count) messages"))
                .font(.system(size: 9.5, weight: .medium))
                .foregroundStyle(ShadcnTokens.mutedForeground)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
    }

    private func imPhoneText(_ phone: String) -> some View {
        Text(phone)
            .font(.system(size: 12.5, weight: .semibold))
            .foregroundStyle(ShadcnTokens.foreground)
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
    }

    private var imRecipientInput: some View {
        let shape = RoundedRectangle(cornerRadius: ShadcnTokens.Radius.control, style: .continuous)
        return SymmetricSMSHeaderLayout(spacing: 6) {
            Text(L10n.t("收件人:", "To:"))
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(ShadcnTokens.mutedForeground)
            TextField(L10n.t("输入号码，例如 10010", "Phone number, e.g. 10010"), text: $draftNumber)
                .textFieldStyle(.plain)
                .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                .foregroundStyle(ShadcnTokens.foreground)
                .multilineTextAlignment(.center)
                .accessibilityLabel(L10n.t("接收号码", "Recipient phone number"))
            if !draftNumber.isEmpty {
                Button { draftNumber = "" } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 10.5))
                        .foregroundStyle(ShadcnTokens.subtleForeground)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L10n.t("清除接收号码", "Clear recipient"))
            } else {
                Color.clear.frame(width: 0, height: 0)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 9)
        .frame(height: 28)
        .background(ShadcnTokens.inputBackground, in: shape)
        .overlay(shape.strokeBorder(ShadcnTokens.accentBorder, lineWidth: 1))
    }

    private var imEmptyConversationState: some View {
        let target = draftNumber.trimmingCharacters(in: .whitespacesAndNewlines)
        return ShadcnEmptyState(
            symbol: "message.and.waveform",
            title: target.isEmpty
                ? L10n.t("新建短信会话", "New Message")
                : L10n.t("发送至 \(target)", "Send to \(target)"),
            subtitle: target.isEmpty
                ? L10n.t("在顶部填写接收号码，通过下方输入框直接发送。",
                         "Enter a recipient above and type your message below.")
                : L10n.t("暂无历史消息，发送后将在此处显示对话记录。",
                         "No previous messages. Sent replies will appear here.")
        )
        .padding(.top, 24)
    }

    private var imInputBar: some View {
        let textBinding = Binding<String>(
            get: { selectedThread != nil ? replyBody : (draftBody.isEmpty ? replyBody : draftBody) },
            set: { newValue in
                replyBody = newValue
                draftBody = newValue
            }
        )
        let currentText = textBinding.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let targetPhone = (selectedThread?.phone ?? draftNumber).trimmingCharacters(in: .whitespacesAndNewlines)
        let canSend = isLive && !busy && !currentText.isEmpty && !targetPhone.isEmpty
        let placeholder = targetPhone.isEmpty
            ? L10n.t("输入短信内容…", "Write a message…")
            : L10n.t("发送给 \(targetPhone)…", "Message \(targetPhone)…")
        let barShape = Capsule(style: .circular)

        return HStack(spacing: 6) {
            TextField(placeholder, text: textBinding)
                .textFieldStyle(.plain)
                .font(.system(size: 12, weight: .regular))
                .foregroundStyle(ShadcnTokens.foreground)
                .onSubmit { submitIMMessage() }
                .accessibilityLabel(L10n.t("短信内容", "Message text"))

            Text(L10n.t("\(textBinding.wrappedValue.count) 字", "\(textBinding.wrappedValue.count) chars"))
                .font(.system(size: 9.5, weight: .medium).monospacedDigit())
                .foregroundStyle(ShadcnTokens.subtleForeground)
                .lineLimit(1)
                .fixedSize()

            Button { submitIMMessage() } label: {
                if busy {
                    ProgressView().controlSize(.mini)
                } else {
                    Image(systemName: "arrow.up")
                        .font(.system(size: 11, weight: .bold))
                }
            }
            .buttonStyle(ShadcnButtonStyle(.accent, size: .iconSm, pill: true))
            .disabled(!canSend)
            .accessibilityLabel(L10n.t("发送短信", "Send SMS"))
        }
        .padding(.leading, 13)
        .padding(.trailing, 5)
        .frame(height: 34)
        .background(ShadcnTokens.card, in: barShape)
        .overlay(barShape.strokeBorder(ShadcnTokens.borderStrong, lineWidth: 1))
        .shadow(color: ShadcnTokens.shadow, radius: 4, x: 0, y: 1)
        .padding(.horizontal, Theme.contentPadding)
        .padding(.top, 6)
        .padding(.bottom, 6)
    }

    private func submitIMMessage() {
        guard isLive, !busy else { return }
        let body = (selectedThread != nil ? replyBody : (draftBody.isEmpty ? replyBody : draftBody))
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty else { return }
        if let thread = activeThread {
            replyBody = body
            onSendReply(thread, body)
        } else {
            draftBody = body
            onSend()
        }
    }

    private func scrollToBottom(_ proxy: ScrollViewProxy) {
        if let last = activeThread?.messages.last {
            proxy.scrollTo(last.id, anchor: .bottom)
        }
    }

    private func bubble(_ message: SMSMessage) -> some View {
        let bubbleShape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return HStack(alignment: .bottom, spacing: 0) {
            if message.isSent { Spacer(minLength: 42) }
            VStack(alignment: message.isSent ? .trailing : .leading, spacing: 3) {
                Text(message.body)
                    .font(.system(size: 11.5, weight: .regular))
                    .lineSpacing(2.5)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 8)
                    .background(
                        bubbleShape.fill(message.isSent ? ShadcnTokens.accent : ShadcnTokens.card)
                    )
                    .overlay(
                        bubbleShape.strokeBorder(
                            message.isSent ? ShadcnTokens.accent : ShadcnTokens.border,
                            lineWidth: 1
                        )
                    )
                    .shadow(color: ShadcnTokens.shadow, radius: 2, x: 0, y: 1)
                    .foregroundStyle(message.isSent ? Color.white : ShadcnTokens.foreground)
                HStack(spacing: 4) {
                    if message.isSent {
                        Text(message.id.hasPrefix("local-sent-")
                             ? L10n.t("发送中", "Sending")
                             : L10n.t("已发送", "Sent"))
                            .font(.system(size: 9, weight: .medium))
                            .foregroundStyle(ShadcnTokens.subtleForeground)
                    }
                    Text(shortTime(message.date))
                        .font(.system(size: 9.5, weight: .medium).monospacedDigit())
                        .foregroundStyle(ShadcnTokens.mutedForeground)
                        .lineLimit(1)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            if !message.isSent { Spacer(minLength: 42) }
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(L10n.t(
            "\(message.isSent ? "已发送" : "已接收")，\(message.body)",
            "\(message.isSent ? "Sent" : "Received"), \(message.body)"
        ))
    }

    // MARK: - Helpers

    private var emptyState: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            ShadcnEmptyState(
                symbol: "bubble.left.and.bubble.right",
                title: L10n.t("没有可读取的短信", "No Messages"),
                subtitle: L10n.t("设备暂未返回任何短信会话。", "No SMS conversations were returned by the device."),
                actionTitle: L10n.t("重新读取", "Reload"),
                onAction: onReload
            )
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func initial(of phone: String) -> String {
        if let first = phone.first, first.isNumber { return String(first) }
        return String(phone.prefix(1))
    }

    private func shortTime(_ raw: String?) -> String {
        guard let raw, raw.count >= 16 else { return raw ?? "" }
        let parts = raw.split(separator: " ")
        guard parts.count == 2 else { return raw }
        let date = String(parts[0]), time = String(parts[1])
        let hhmm = String(time.prefix(5))
        if date == Self.dayFormatter.string(from: Date()) { return hhmm }
        let pieces = date.split(separator: "/")
        return pieces.count == 3 ? "\(pieces[1])/\(pieces[2]) \(hhmm)" : date
    }

    private static let syncTimeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        return formatter
    }()

    private static let dayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy/MM/dd"
        return formatter
    }()
}

private struct SMSThreadRow: View {
    let thread: SMSThread
    let initial: String
    let timeText: String
    let isLive: Bool
    let onSelect: () -> Void
    @State private var hovering = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: ShadcnTokens.Radius.control, style: .continuous)
        Button {
            guard isLive else { return }
            onSelect()
        } label: {
            HStack(alignment: .top, spacing: 10) {
                ZStack(alignment: .topTrailing) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(thread.unreadCount > 0 ? ShadcnTokens.accentFill : ShadcnTokens.muted)
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(thread.unreadCount > 0 ? ShadcnTokens.accentBorder : ShadcnTokens.border, lineWidth: 0.75)
                        Text(initial)
                            .font(.system(size: 12.5, weight: .bold))
                            .foregroundStyle(thread.unreadCount > 0 ? ShadcnTokens.accentInk : ShadcnTokens.mutedForeground)
                    }
                    .frame(width: 32, height: 32)
                    if thread.unreadCount > 0 {
                        Circle()
                            .fill(ShadcnTokens.accent)
                            .frame(width: 8, height: 8)
                            .overlay(Circle().strokeBorder(ShadcnTokens.card, lineWidth: 1.5))
                            .offset(x: 2, y: -2)
                    }
                }

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 5) {
                        Text(thread.phone)
                            .font(.system(size: 12.5, weight: thread.unreadCount > 0 ? .bold : .semibold))
                            .foregroundStyle(ShadcnTokens.foreground)
                            .lineLimit(1)
                        if thread.messages.count > 1 {
                            ShadcnBadge("\(thread.messages.count)", variant: .secondary, compact: true)
                        }
                        Spacer(minLength: 4)
                        Text(timeText)
                            .font(.system(size: 10, weight: .medium).monospacedDigit())
                            .foregroundStyle(ShadcnTokens.subtleForeground)
                            .fixedSize()
                    }
                    Text(thread.preview)
                        .font(.system(size: 11, weight: thread.unreadCount > 0 ? .medium : .regular))
                        .foregroundStyle(thread.unreadCount > 0 ? ShadcnTokens.foreground : ShadcnTokens.mutedForeground)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 8)
            .background(hovering ? ShadcnTokens.cardHover : .clear, in: shape)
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

private struct SymmetricSMSHeaderLayout: Layout {
    var spacing: CGFloat
    var maximumCenterWidth: CGFloat = .infinity

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard subviews.count == 3 else { return .zero }
        let leading = subviews[0].sizeThatFits(.unspecified)
        let trailing = subviews[2].sizeThatFits(.unspecified)
        let sideWidth = max(leading.width, trailing.width)
        let idealCenter = subviews[1].sizeThatFits(.unspecified)
        let idealWidth = 2 * (sideWidth + spacing) + min(maximumCenterWidth, idealCenter.width)
        let width = proposal.width ?? idealWidth
        let center = subviews[1].sizeThatFits(ProposedViewSize(
            width: centerWidth(in: width, sideWidth: sideWidth), height: nil))
        return CGSize(width: width, height: max(center.height, max(leading.height, trailing.height)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 3 else { return }
        let sideWidth = max(subviews[0].sizeThatFits(.unspecified).width,
                            subviews[2].sizeThatFits(.unspecified).width)
        subviews[0].place(at: CGPoint(x: bounds.minX, y: bounds.midY), anchor: .leading, proposal: .unspecified)
        subviews[1].place(at: CGPoint(x: bounds.midX, y: bounds.midY), anchor: .center,
                          proposal: ProposedViewSize(width: centerWidth(in: bounds.width, sideWidth: sideWidth),
                                                     height: bounds.height))
        subviews[2].place(at: CGPoint(x: bounds.maxX, y: bounds.midY), anchor: .trailing, proposal: .unspecified)
    }

    private func centerWidth(in width: CGFloat, sideWidth: CGFloat) -> CGFloat {
        max(0, min(maximumCenterWidth, width - 2 * (sideWidth + spacing)))
    }
}

private struct MessageInitialScrollAnchor: ViewModifier {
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
