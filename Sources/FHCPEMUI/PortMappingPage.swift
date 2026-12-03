import SwiftUI
import FHCPECore

public struct PortMappingPage: View {
    @Bindable public var model: ShellModel
    @State private var deletingEntry: PortMappingEntry?
    public init(model: ShellModel) { self.model = model }

    private var entries: [PortMappingEntry] { model.portMappings }
    private var wans: [WANConnectionRef] { model.wanConnections }
    private var busy: Bool { model.advancedBusy || model.advancedSaving }
    private var isLive: Bool { model.data.isLive }
    private var canWrite: Bool { isLive && !busy }
    private var canOpenAction: Bool { canWrite && !model.portMappingEditorPresented && deletingEntry == nil }
    private var availableWANs: [WANConnectionRef] { model.availablePortMappingWANs }
    private var canAdd: Bool { canOpenAction && !availableWANs.isEmpty }
    private var editorWANs: [WANConnectionRef] { model.editingPortMapping == nil ? availableWANs : wans }
    private var editorInput: PortMappingInput? { model.portMappingDraft.input(wans: editorWANs) }
    private var validationError: String? {
        guard let input = editorInput else {
            return L10n.t("请填写完整端口配置并选择可用的 WAN 连接。",
                          "Fill in valid port numbers and select an available WAN connection.")
        }
        return input.validationError
    }

    public var body: some View {
        VStack(spacing: 0) {
            SubpageBar(
                title: L10n.t("端口映射", "Port Mapping"),
                actionSymbol: canAdd ? "plus" : nil,
                actionLabel: L10n.t("添加端口映射", "Add Port Rule"),
                onAction: { model.presentPortMappingEditor(nil) },
                onBack: model.closePortMapping
            )
            if isLive { onlineContent } else { AdvancedSettingsDisconnectedState() }
        }
        .sheet(isPresented: $model.portMappingEditorPresented, onDismiss: model.dismissPortMappingEditor) {
            PortMappingForm(
                draft: $model.portMappingDraft,
                wans: editorWANs,
                devices: model.devices,
                editing: model.editingPortMapping != nil,
                locked: busy,
                saving: model.advancedSaving,
                error: isLive ? validationError : L10n.t("连接暂时中断，恢复后可继续保存。",
                                                         "Connection interrupted; you can save once reconnected."),
                canSave: canWrite && validationError == nil,
                onCancel: model.dismissPortMappingEditor,
                onSave: saveEditor
            )
        }
        .confirmationDialog(
            L10n.t("删除端口映射？", "Delete Port Rule?"),
            isPresented: Binding(
                get: { deletingEntry != nil },
                set: { if !$0 { deletingEntry = nil } }
            ),
            titleVisibility: .visible,
            presenting: deletingEntry
        ) { entry in
            Button(L10n.t("删除", "Delete"), role: .destructive) {
                deletingEntry = nil
                model.performAdvancedMutation { try await model.deletePortMapping(entry) }
            }
            .disabled(!canWrite)
            Button(L10n.t("取消", "Cancel"), role: .cancel) { deletingEntry = nil }
        } message: { entry in
            Text("\(entry.localIP) (\(entry.proto.title) \(entry.externalRange) → \(entry.internalRange))")
        }
    }

    private func saveEditor() {
        guard canWrite, validationError == nil, let input = editorInput else { return }
        let entry = model.editingPortMapping
        model.performAdvancedMutation({
            if let entry { try await model.updatePortMapping(entry, input) }
            else { try await model.addPortMapping(input) }
        }, onSuccess: model.dismissPortMappingEditor)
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
                            PortMappingRow(
                                entry: entry,
                                canInteract: canOpenAction && knowsWAN(entry),
                                onEdit: { model.presentPortMappingEditor(entry) },
                                onToggle: { value in
                                    model.performAdvancedMutation { try await model.setPortMappingEnabled(entry, value) }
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
            symbol: "arrow.left.arrow.right",
            title: L10n.t("没有端口映射规则", "No Port Mapping Rules"),
            subtitle: availableWANs.isEmpty
                ? L10n.t("当前没有可添加端口映射的 WAN 连接。", "No WAN slots are available for new rules.")
                : L10n.t("点击右上角 + 添加一条端口转发规则。", "Click + in the top right to add a forwarding rule."),
            actionTitle: canAdd ? L10n.t("添加规则", "Add Rule") : nil,
            onAction: canAdd ? { model.presentPortMappingEditor(nil) } : nil
        )
    }

    private func knowsWAN(_ entry: PortMappingEntry) -> Bool {
        wans.contains { $0.id == entry.wan.id }
    }
}

private struct PortMappingRow: View {
    let entry: PortMappingEntry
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
                    HStack(spacing: 5) {
                        Text(entry.localIP)
                            .font(.system(size: 12, weight: .semibold).monospacedDigit())
                            .foregroundStyle(ShadcnTokens.foreground)
                            .lineLimit(1)
                        ShadcnBadge(entry.proto.title, variant: .secondary, compact: true)
                    }
                    Text(L10n.t(
                        "外 \(entry.externalRange) → 内 \(entry.internalRange)",
                        "Ext \(entry.externalRange) → Int \(entry.internalRange)"
                    ))
                    .font(.system(size: 10, weight: .medium).monospacedDigit())
                    .foregroundStyle(ShadcnTokens.mutedForeground)
                    .lineLimit(1)
                    Text(entry.wan.title)
                        .font(.system(size: 9.5, weight: .regular))
                        .foregroundStyle(ShadcnTokens.subtleForeground)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!canInteract)
            .accessibilityLabel(L10n.t("编辑端口映射 \(entry.localIP)", "Edit port rule \(entry.localIP)"))

            Toggle(L10n.t("端口映射启用", "Enable port rule"), isOn: Binding(
                get: { entry.enabled },
                set: { value in
                    guard canInteract else { return }
                    onToggle(value)
                }
            ))
            .labelsHidden()
            .toggleStyle(ShadcnSwitchStyle())
            .disabled(!canInteract)
            .accessibilityLabel(L10n.t("端口映射 \(entry.localIP) 启用", "Enable port rule \(entry.localIP)"))

            Button(action: onDelete) {
                Image(systemName: "trash")
                    .font(.system(size: 10.5, weight: .medium))
            }
            .buttonStyle(ShadcnButtonStyle(.ghost, size: .iconSm))
            .disabled(!canInteract)
            .help(L10n.t("删除端口映射", "Delete port rule"))
            .accessibilityLabel(L10n.t("删除端口映射 \(entry.localIP)", "Delete port rule \(entry.localIP)"))
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 7)
        .background(hovering ? ShadcnTokens.cardHover : .clear, in: shape)
        .onHover { hovering = $0 }
    }
}

private struct PortMappingForm: View {
    @Binding var draft: PortMappingDraft
    let wans: [WANConnectionRef]
    let devices: [ConnectedDevice]
    let editing: Bool
    let locked: Bool
    let saving: Bool
    let error: String?
    let canSave: Bool
    let onCancel: () -> Void
    let onSave: () -> Void

    private var onlineDevices: [ConnectedDevice] {
        devices.filter { !$0.ip.isEmpty && $0.ip != "—" }
    }

    var body: some View {
        ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: 11) {
                Text(editing ? L10n.t("编辑端口映射", "Edit Port Rule") : L10n.t("添加端口映射", "Add Port Rule"))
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
                    .disabled(locked || editing)
                }

                field(L10n.t("内网 IP", "Local IP")) {
                    HStack(spacing: 6) {
                        PanelTextField(text: $draft.localIP, placeholder: "192.168.8.120", monospaced: true)
                            .disabled(locked)
                        Menu {
                            ForEach(onlineDevices) { device in
                                Button("\(device.name) · \(device.ip)") { draft.localIP = device.ip }
                            }
                        } label: {
                            Image(systemName: "desktopcomputer")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(ShadcnTokens.foreground)
                                .frame(width: 28, height: 28)
                                .background(ShadcnTokens.inputBackground, in: RoundedRectangle(cornerRadius: ShadcnTokens.Radius.control, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: ShadcnTokens.Radius.control, style: .continuous)
                                    .strokeBorder(ShadcnTokens.border, lineWidth: 1))
                        }
                        .menuStyle(.borderlessButton)
                        .fixedSize()
                        .disabled(locked || onlineDevices.isEmpty)
                        .help(L10n.t("从在线设备选择 IP", "Pick IP from connected devices"))
                    }
                }

                HStack(spacing: 8) {
                    field(L10n.t("内部起始端口", "Internal Start")) {
                        PanelTextField(text: $draft.internalPort, placeholder: "8080", monospaced: true)
                            .disabled(locked)
                    }
                    field(L10n.t("结束端口", "End")) {
                        PanelTextField(text: $draft.internalEnd, placeholder: "8080", monospaced: true)
                            .disabled(locked)
                    }
                }

                HStack(spacing: 8) {
                    field(L10n.t("外部起始端口", "External Start")) {
                        PanelTextField(text: Binding(get: { draft.externalPort }, set: { draft.setExternalPort($0) }),
                                       placeholder: "18080", monospaced: true)
                            .disabled(locked)
                    }
                    field(L10n.t("结束端口", "End")) {
                        PanelTextField(text: $draft.externalEnd, placeholder: "18080", monospaced: true)
                            .disabled(locked)
                    }
                }

                field(L10n.t("协议", "Protocol")) {
                    ShadcnTabs(
                        items: PortMappingProtocol.allCases.map { .init(id: $0, title: $0.title) },
                        selection: $draft.proto
                    )
                    .disabled(locked)
                }

                Toggle(isOn: $draft.enabled) {
                    Text(L10n.t("启用此条规则", "Enable this rule"))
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
