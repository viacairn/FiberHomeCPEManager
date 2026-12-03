import SwiftUI
import FHCPECore

public struct DDNSPage: View {
    @Bindable public var model: ShellModel
    @State private var deletingEntry: DDNSEntry?
    public init(model: ShellModel) { self.model = model }

    private var entries: [DDNSEntry] { model.ddnsEntries }
    private var wans: [WANConnectionRef] { model.wanConnections }
    private var busy: Bool { model.advancedBusy || model.advancedSaving }
    private var isLive: Bool { model.data.isLive }
    private var canWrite: Bool { isLive && !busy }
    private var canOpenAction: Bool { canWrite && !model.ddnsEditorPresented && deletingEntry == nil }
    private var availableWANs: [WANConnectionRef] { model.availableDDNSWANs }
    private var canAdd: Bool { canOpenAction && !availableWANs.isEmpty }
    private var editorWANs: [WANConnectionRef] { model.editingDDNS == nil ? availableWANs : wans }
    private var editorInput: DDNSInput? { model.ddnsDraft.input(wans: editorWANs) }
    private var validationError: String? {
        guard let input = editorInput else {
            return L10n.t("请填写完整配置并选择可用的 WAN 连接。",
                          "Complete all required fields and choose an available WAN connection.")
        }
        return model.ddnsDraft.validationError ?? input.validationError
    }

    public var body: some View {
        VStack(spacing: 0) {
            SubpageBar(
                title: L10n.t("DDNS 设置", "DDNS"),
                actionSymbol: canAdd ? "plus" : nil,
                actionLabel: L10n.t("添加 DDNS", "Add DDNS"),
                onAction: { model.presentDDNSEditor(nil) },
                onBack: model.closeDDNS
            )
            if isLive { onlineContent } else { AdvancedSettingsDisconnectedState() }
        }
        .sheet(isPresented: $model.ddnsEditorPresented, onDismiss: model.dismissDDNSEditor) {
            DDNSForm(
                draft: $model.ddnsDraft,
                wans: editorWANs,
                editing: model.editingDDNS != nil,
                locked: busy,
                saving: model.advancedSaving,
                error: isLive ? validationError : L10n.t("连接暂时中断，恢复后可继续保存。",
                                                         "Connection interrupted; you can save once reconnected."),
                canSave: canWrite && validationError == nil,
                onCancel: model.dismissDDNSEditor,
                onSave: saveEditor
            )
        }
        .confirmationDialog(
            L10n.t("删除 DDNS？", "Delete DDNS Entry?"),
            isPresented: Binding(
                get: { deletingEntry != nil },
                set: { if !$0 { deletingEntry = nil } }
            ),
            titleVisibility: .visible,
            presenting: deletingEntry
        ) { entry in
            Button(L10n.t("删除", "Delete"), role: .destructive) {
                deletingEntry = nil
                model.performAdvancedMutation { try await model.deleteDDNS(entry) }
            }
            .disabled(!canWrite)
            Button(L10n.t("取消", "Cancel"), role: .cancel) { deletingEntry = nil }
        } message: { entry in
            Text(entry.hostname)
        }
    }

    private func saveEditor() {
        guard canWrite, validationError == nil, let input = editorInput else { return }
        let entry = model.editingDDNS
        model.performAdvancedMutation({
            try await model.saveDDNS(entry, input)
        }, onSuccess: model.dismissDDNSEditor)
    }

    private var onlineContent: some View {
        ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: 10) {
                if wans.isEmpty {
                    ShadcnAlert(
                        .info,
                        message: busy
                            ? L10n.t("正在读取 WAN 连接…", "Loading WAN connections…")
                            : L10n.t("未读取到可用的 WAN 连接。", "No available WAN connections were reported.")
                    )
                }
                if entries.isEmpty {
                    emptyState
                } else {
                    ShadcnCard(padding: 4, spacing: 0) {
                        ForEach(entries) { entry in
                            DDNSRow(
                                entry: entry,
                                canInteract: canOpenAction && knowsWAN(entry),
                                onEdit: { model.presentDDNSEditor(entry) },
                                onToggle: { value in
                                    model.performAdvancedMutation { try await model.setDDNSEnabled(entry, value) }
                                },
                                onDelete: { deletingEntry = entry }
                            )
                            if entry.id != entries.last?.id {
                                ShadcnSeparator(leadingInset: 8, trailingInset: 8)
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, Theme.contentPadding)
            .padding(.top, 10)
            .padding(.bottom, Theme.contentPadding)
        }
        .scrollIndicators(.automatic)
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private var emptyState: some View {
        ShadcnEmptyState(
            symbol: "globe",
            title: L10n.t("尚未配置 DDNS", "No DDNS Entries"),
            subtitle: availableWANs.isEmpty
                ? L10n.t("当前没有可添加 DDNS 的 WAN 连接。", "No WAN slots are available for new DDNS entries.")
                : L10n.t("点击右上角 + 添加一条动态域名记录。", "Click + in the top right to add a DDNS record."),
            actionTitle: canAdd ? L10n.t("添加 DDNS", "Add DDNS") : nil,
            onAction: canAdd ? { model.presentDDNSEditor(nil) } : nil
        )
    }

    private func knowsWAN(_ entry: DDNSEntry) -> Bool {
        wans.contains { $0.id == entry.wan.id }
    }
}

private struct DDNSRow: View {
    let entry: DDNSEntry
    let canInteract: Bool
    let onEdit: () -> Void
    let onToggle: (Bool) -> Void
    let onDelete: () -> Void
    @State private var hovering = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: ShadcnTokens.Radius.control, style: .continuous)
        HStack(spacing: 8) {
            Button(action: onEdit) {
                VStack(alignment: .leading, spacing: 2.5) {
                    Text(entry.hostname)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(ShadcnTokens.foreground)
                        .lineLimit(1)
                    Text("\(entry.providerTitle) · \(entry.wan.title)")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(ShadcnTokens.mutedForeground)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!canInteract)
            .accessibilityLabel(L10n.t("编辑 DDNS \(entry.hostname)", "Edit DDNS \(entry.hostname)"))

            Toggle(L10n.t("DDNS 启用", "Enable DDNS"), isOn: Binding(
                get: { entry.enabled },
                set: { value in
                    guard canInteract else { return }
                    onToggle(value)
                }
            ))
            .labelsHidden()
            .toggleStyle(ShadcnSwitchStyle())
            .disabled(!canInteract)
            .accessibilityLabel(L10n.t("DDNS \(entry.hostname) 启用", "Enable DDNS \(entry.hostname)"))

            Button(action: onDelete) {
                Image(systemName: "trash")
                    .font(.system(size: 10.5, weight: .medium))
            }
            .buttonStyle(ShadcnButtonStyle(.ghost, size: .iconSm))
            .disabled(!canInteract)
            .help(L10n.t("删除 DDNS", "Delete DDNS"))
            .accessibilityLabel(L10n.t("删除 DDNS \(entry.hostname)", "Delete DDNS \(entry.hostname)"))
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 7)
        .background(hovering ? ShadcnTokens.cardHover : .clear, in: shape)
        .onHover { hovering = $0 }
    }
}

private struct DDNSForm: View {
    @Binding var draft: DDNSDraft
    let wans: [WANConnectionRef]
    let editing: Bool
    let locked: Bool
    let saving: Bool
    let error: String?
    let canSave: Bool
    let onCancel: () -> Void
    let onSave: () -> Void

    private var providerOptions: [ShadcnSelect<String>.Option] {
        [
            .init(id: "dyndns", title: "DynDNS"),
            .init(id: "tzo", title: "TZO"),
            .init(id: "ORAY", title: "oray.com"),
            .init(id: "No-IP.com", title: "No-IP.com"),
            .init(id: "Others", title: L10n.t("其他", "Other"))
        ]
    }

    var body: some View {
        ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: 11) {
                Text(editing ? L10n.t("编辑 DDNS", "Edit DDNS") : L10n.t("添加 DDNS", "Add DDNS"))
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(ShadcnTokens.foreground)

                field("WAN") {
                    ShadcnSelect(
                        options: wans.map { .init(id: $0.id, title: $0.title) },
                        selection: $draft.wanID,
                        fullWidth: true,
                        popoverWidth: 260,
                        height: 30
                    )
                    .disabled(editing || locked)
                }

                field(L10n.t("服务商", "Provider")) {
                    ShadcnSelect(
                        options: providerOptions,
                        selection: $draft.providerChoice,
                        fullWidth: true,
                        popoverWidth: 200,
                        height: 30
                    )
                    .disabled(locked)
                }

                if draft.providerChoice == "Others" {
                    field(L10n.t("服务商地址", "Custom Provider")) {
                        PanelTextField(text: $draft.customProvider,
                                       placeholder: L10n.t("服务商地址", "Provider address"))
                            .disabled(locked)
                    }
                }

                field(L10n.t("域名 / 主机名", "Hostname")) {
                    PanelTextField(text: $draft.hostname, placeholder: "home.example.com")
                        .disabled(locked)
                }

                field(L10n.t("用户名", "Username")) {
                    PanelTextField(text: $draft.username, placeholder: L10n.t("DDNS 用户名", "DDNS username"))
                        .disabled(locked)
                }

                field(L10n.t("密码", "Password")) {
                    PanelTextField(text: $draft.password, placeholder: L10n.t("DDNS 密码", "DDNS password"), secure: true)
                        .disabled(locked)
                }

                Toggle(isOn: $draft.enabled) {
                    Text(L10n.t("启用此条 DDNS", "Enable this DDNS rule"))
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(ShadcnTokens.foreground)
                }
                .toggleStyle(ShadcnCheckboxStyle())
                .disabled(locked)

                if let error {
                    ShadcnAlert(.destructive, message: error)
                }

                HStack(spacing: 8) {
                    Spacer(minLength: 0)
                    Button(L10n.t("取消", "Cancel"), action: onCancel)
                        .buttonStyle(ShadcnButtonStyle(.outline, size: .sm))
                        .keyboardShortcut(.cancelAction)
                        .disabled(saving)
                    if saving { ProgressView().controlSize(.mini) }
                    Button(saving ? L10n.t("正在保存…", "Saving…") : L10n.t("保存", "Save"), action: onSave)
                        .buttonStyle(ShadcnButtonStyle(.primary, size: .sm))
                        .keyboardShortcut(.defaultAction)
                        .disabled(!canSave)
                }
                .padding(.top, 2)
            }
            .padding(Theme.contentPadding)
        }
        .scrollIndicators(.automatic)
        .frame(width: Theme.compactWidth - 32)
        .frame(maxHeight: Theme.canvasHeight)
        .background(ShadcnTokens.card)
        .interactiveDismissDisabled(saving)
        .appNoticeOverlay(top: 36)
    }

    @ViewBuilder private func field<Content: View>(_ label: String,
                                                   @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(Theme.label)
                .foregroundStyle(ShadcnTokens.mutedForeground)
            content()
        }
    }
}

struct AdvancedSettingsDisconnectedState: View {
    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            ShadcnEmptyState(
                symbol: "wifi.slash",
                title: L10n.t("设备已断开连接", "Device Disconnected"),
                subtitle: L10n.t("连接路由器后可管理此项配置。", "Connect to your CPE to manage these settings.")
            )
            .padding(.horizontal, Theme.contentPadding)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
