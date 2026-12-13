import SwiftUI
import AppKit
import FHCPECore
import FHCPEMUI

// MARK: - App entry

/// Entry point.
///
/// Plain AppKit `NSApplication` + `AppDelegate` hosting `DesktopShellView` inside an
/// `NSHostingController` so window sizing, keyboard shortcuts, and menus stay deterministic.
@main
struct FiberHomeCPEManagerApp {
    /// The delegate must stay alive for the process lifetime; `NSApplication.delegate` is
    /// weak, so without this strong reference it would be released immediately and no
    /// delegate method would ever fire.
    @MainActor private static let delegate = AppDelegate()

    @MainActor static func main() {
        let app = NSApplication.shared
        app.delegate = delegate
        app.setActivationPolicy(.regular)
        app.run()
    }
}


/// Owns the formal Desktop macOS window (`DesktopShellView`), native macOS menu bar,
/// keyboard shortcuts, and lifecycle for FiberHome CPE Manager.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuItemValidation {
    private var desktopWindow: NSWindow?
    private var store: AppStore?
    private var keyMonitor: Any?
    private var trackingMenus = Set<ObjectIdentifier>()
    private var menuObservers: [NSObjectProtocol] = []
    private var languageObserver: NSObjectProtocol?

    func applicationDidFinishLaunching(_ notification: Notification) {
        DesktopAppearance.applySaved()
        NSApp.setActivationPolicy(.regular)
        let store = AppStore()
        self.store = store
        wireWindowCallbacks(store: store)
        installMainMenu()
        installKeyboardShortcuts()
        store.startRefresh()
        store.restoreSavedSessionIfRequested()
        observeMenuTracking()
        observeLanguageChanges()
        openDesktopWindow()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        openDesktopWindow()
        return true
    }

    func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
        guard let store else { return nil }
        let menu = NSMenu()
        let data = store.model.data
        let header = NSMenuItem(
            title: data.connected ? "\(data.network) · \(data.statusText)" : L10n.t("未连接", "Disconnected"),
            action: nil, keyEquivalent: ""
        )
        header.isEnabled = false
        menu.addItem(header)
        menu.addItem(.separator())

        let openItem = NSMenuItem(title: L10n.t("打开桌面主窗口", "Open Desktop Window"),
                                  action: #selector(openDesktopWindowFromMenu), keyEquivalent: "")
        openItem.target = self
        menu.addItem(openItem)

        let refreshItem = NSMenuItem(title: L10n.t("刷新遥测数据", "Refresh Telemetry"),
                                     action: #selector(refreshFromMenu), keyEquivalent: "")
        refreshItem.target = self
        menu.addItem(refreshItem)
        return menu
    }

    private func wireWindowCallbacks(store: AppStore) {
        store.model.openDesktopWindow = { [weak self] in
            self?.openDesktopWindow()
        }
        store.model.setThemePreset = { [weak self] preset in
            self?.store?.setThemePreset(preset)
        }
        store.model.setCustomThemeColors = { [weak self] colors in
            self?.store?.setCustomThemeColors(colors)
        }
        store.model.reloginAction = { [weak self] in
            self?.relogin()
        }
        store.model.forgetCredentialAction = { [weak self] in
            self?.forgetCredential()
        }
    }

    // MARK: Desktop Window

    func openDesktopWindow() {
        guard let store else { return }

        if let existing = desktopWindow {
            if existing.isMiniaturized {
                existing.deminiaturize(nil)
            }
            existing.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            store.setDesktopWindowVisible(true)
            return
        }

        let window = DesktopShellView(model: store.model).makeWindow()
        window.delegate = self
        if !window.setFrameUsingName("FiberHomeCPEManagerDesktopWindowV7") {
            window.center()
        }
        window.setFrameAutosaveName("FiberHomeCPEManagerDesktopWindowV7")
        self.desktopWindow = window
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        store.setDesktopWindowVisible(true)
    }

    func windowDidBecomeKey(_ notification: Notification) {
        if (notification.object as? NSWindow) === desktopWindow {
            store?.setDesktopWindowVisible(true)
        }
    }

    func windowWillClose(_ notification: Notification) {
        if (notification.object as? NSWindow) === desktopWindow {
            store?.setDesktopWindowVisible(false)
        }
    }

    func windowDidMiniaturize(_ notification: Notification) {
        if (notification.object as? NSWindow) === desktopWindow {
            store?.setDesktopWindowVisible(false)
        }
    }

    func windowDidDeminiaturize(_ notification: Notification) {
        if (notification.object as? NSWindow) === desktopWindow {
            store?.setDesktopWindowVisible(true)
        }
    }

    func applicationDidHide(_ notification: Notification) {
        store?.setDesktopWindowVisible(false)
    }

    func applicationDidUnhide(_ notification: Notification) {
        if let window = desktopWindow, window.isVisible, !window.isMiniaturized {
            store?.setDesktopWindowVisible(true)
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor); self.keyMonitor = nil }
        menuObservers.forEach(NotificationCenter.default.removeObserver)
        menuObservers.removeAll()
        if let languageObserver {
            NotificationCenter.default.removeObserver(languageObserver)
            self.languageObserver = nil
        }
        store?.shutdown()
    }

    private func observeLanguageChanges() {
        languageObserver = NotificationCenter.default.addObserver(
            forName: .appLanguageDidChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.installMainMenu()
            }
        }
    }

    private func observeMenuTracking() {
        for name in [NSMenu.didBeginTrackingNotification, NSMenu.didEndTrackingNotification] {
            menuObservers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                guard let menu = note.object as? NSMenu else { return }
                let identity = ObjectIdentifier(menu)
                MainActor.assumeIsolated {
                    guard let self else { return }
                    if name == NSMenu.didBeginTrackingNotification {
                        self.trackingMenus.insert(identity)
                    } else {
                        self.trackingMenus.remove(identity)
                    }
                }
            })
        }
    }

    /// Installs the full native macOS menu bar (App, Router, Edit, View, Window).
    private func installMainMenu() {
        let mainMenu = NSMenu()

        // MARK: App Menu
        let appMenuItem = NSMenuItem()
        mainMenu.addItem(appMenuItem)
        let appMenu = NSMenu(title: "FiberHome CPE Manager")
        appMenuItem.submenu = appMenu

        let aboutItem = NSMenuItem(title: L10n.t("关于 FiberHome CPE Manager", "About FiberHome CPE Manager"),
                                   action: #selector(openSettingsFromMenu), keyEquivalent: "")
        aboutItem.target = self
        appMenu.addItem(aboutItem)

        let settingsItem = NSMenuItem(title: L10n.t("设置…", "Settings…"),
                                      action: #selector(openSettingsFromMenu), keyEquivalent: ",")
        settingsItem.target = self
        appMenu.addItem(settingsItem)

        appMenu.addItem(.separator())
        appMenu.addItem(NSMenuItem(title: L10n.t("隐藏 FiberHome CPE Manager", "Hide FiberHome CPE Manager"),
                                   action: #selector(NSApplication.hide(_:)), keyEquivalent: "h"))
        let hideOthers = NSMenuItem(title: L10n.t("隐藏其他", "Hide Others"),
                                    action: #selector(NSApplication.hideOtherApplications(_:)), keyEquivalent: "h")
        hideOthers.keyEquivalentModifierMask = [.command, .option]
        appMenu.addItem(hideOthers)
        appMenu.addItem(NSMenuItem(title: L10n.t("全部显示", "Show All"),
                                   action: #selector(NSApplication.unhideAllApplications(_:)), keyEquivalent: ""))
        appMenu.addItem(.separator())

        let quit = NSMenuItem(title: L10n.t("退出 FiberHome CPE Manager", "Quit FiberHome CPE Manager"),
                              action: #selector(NSApplication.terminate(_:)),
                              keyEquivalent: "q")
        quit.target = NSApp
        appMenu.addItem(quit)

        // MARK: File / Router Menu
        let fileMenuItem = NSMenuItem()
        mainMenu.addItem(fileMenuItem)
        let fileMenu = NSMenu(title: L10n.t("路由器", "Router"))
        fileMenuItem.submenu = fileMenu

        let openWindow = NSMenuItem(title: L10n.t("打开桌面主窗口", "Open Desktop Window"),
                                    action: #selector(openDesktopWindowFromMenu), keyEquivalent: "o")
        openWindow.target = self
        fileMenu.addItem(openWindow)

        let refresh = NSMenuItem(title: L10n.t("刷新遥测数据", "Refresh Telemetry"),
                                 action: #selector(refreshFromMenu), keyEquivalent: "r")
        refresh.target = self
        fileMenu.addItem(refresh)

        fileMenu.addItem(.separator())

        let reloginItem = NSMenuItem(title: L10n.t("重新登录 / 切换路由器…", "Sign In Again…"),
                                     action: #selector(relogin), keyEquivalent: "L")
        reloginItem.keyEquivalentModifierMask = [.command, .shift]
        reloginItem.target = self
        fileMenu.addItem(reloginItem)

        let forgetItem = NSMenuItem(title: L10n.t("清除已保存的密码", "Forget Saved Password"),
                                    action: #selector(forgetCredential), keyEquivalent: "")
        forgetItem.target = self
        fileMenu.addItem(forgetItem)

        fileMenu.addItem(.separator())
        let close = NSMenuItem(title: L10n.t("关闭窗口", "Close Window"),
                               action: #selector(closeActiveWindowFromMenu),
                               keyEquivalent: "w")
        close.target = self
        fileMenu.addItem(close)

        // MARK: Edit Menu
        let editItem = NSMenuItem()
        mainMenu.addItem(editItem)
        let editMenu = NSMenu(title: L10n.t("编辑", "Edit"))
        editItem.submenu = editMenu
        editMenu.addItem(NSMenuItem(title: L10n.t("撤销", "Undo"), action: Selector(("undo:")), keyEquivalent: "z"))
        editMenu.addItem(NSMenuItem(title: L10n.t("重做", "Redo"), action: Selector(("redo:")), keyEquivalent: "Z"))
        editMenu.addItem(.separator())
        editMenu.addItem(NSMenuItem(title: L10n.t("剪切", "Cut"), action: #selector(NSText.cut(_:)), keyEquivalent: "x"))
        editMenu.addItem(NSMenuItem(title: L10n.t("拷贝", "Copy"), action: #selector(NSText.copy(_:)), keyEquivalent: "c"))
        editMenu.addItem(NSMenuItem(title: L10n.t("粘贴", "Paste"), action: #selector(NSText.paste(_:)), keyEquivalent: "v"))
        editMenu.addItem(NSMenuItem(title: L10n.t("全选", "Select All"), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a"))

        // MARK: View Menu
        let viewItem = NSMenuItem()
        mainMenu.addItem(viewItem)
        let viewMenu = NSMenu(title: L10n.t("显示", "View"))
        viewItem.submenu = viewMenu

        let sidebarItem = NSMenuItem(title: L10n.t("切换侧边栏", "Toggle Sidebar"),
                                     action: #selector(toggleSidebarFromMenu), keyEquivalent: "s")
        sidebarItem.keyEquivalentModifierMask = [.command, .control]
        sidebarItem.target = self
        viewMenu.addItem(sidebarItem)
        viewMenu.addItem(.separator())

        let sectionItems: [(DesktopSection, String)] = [
            (.overview, "1"), (.sms, "2"), (.cellular, "3"),
            (.devices, "4"), (.router, "5")
        ]
        for (section, key) in sectionItems {
            let item = NSMenuItem(title: section.title, action: #selector(selectDesktopSectionFromMenu(_:)), keyEquivalent: key)
            item.target = self
            item.representedObject = section.rawValue
            viewMenu.addItem(item)
        }

        // MARK: Window Menu
        let windowItem = NSMenuItem()
        mainMenu.addItem(windowItem)
        let windowMenu = NSMenu(title: L10n.t("窗口", "Window"))
        windowItem.submenu = windowMenu
        windowMenu.addItem(NSMenuItem(title: L10n.t("最小化", "Minimize"), action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m"))
        windowMenu.addItem(NSMenuItem(title: L10n.t("缩放", "Zoom"), action: #selector(NSWindow.performZoom(_:)), keyEquivalent: ""))
        windowMenu.addItem(.separator())
        windowMenu.addItem(NSMenuItem(title: L10n.t("前置全部窗口", "Bring All to Front"), action: #selector(NSApplication.arrangeInFront(_:)), keyEquivalent: ""))
        NSApp.windowsMenu = windowMenu

        NSApp.mainMenu = mainMenu
    }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        guard let store else { return false }
        let sheetOpen = desktopWindow?.attachedSheet != nil
        let isConnectedRoute = store.model.route != .connect
        switch menuItem.action {
        case #selector(openDesktopWindowFromMenu):
            return true
        case #selector(closeActiveWindowFromMenu):
            return NSApp.keyWindow != nil && !sheetOpen
        case #selector(openSettingsFromMenu):
            return !sheetOpen
        case #selector(refreshFromMenu):
            return isConnectedRoute && !sheetOpen && !store.model.busy && !store.model.rebooting
        case #selector(relogin):
            return !sheetOpen && !store.model.busy
        case #selector(forgetCredential):
            return !sheetOpen && (store.model.isRememberingCredential || store.hasStoredCredential)
        case #selector(toggleSidebarFromMenu), #selector(selectDesktopSectionFromMenu(_:)):
            return isConnectedRoute && !sheetOpen
        default:
            return true
        }
    }

    @objc private func closeActiveWindowFromMenu() {
        guard desktopWindow?.attachedSheet == nil else { return }
        NSApp.keyWindow?.performClose(nil)
    }

    @objc private func openDesktopWindowFromMenu() {
        openDesktopWindow()
    }

    @objc private func openSettingsFromMenu() {
        guard desktopWindow?.attachedSheet == nil else { return }
        openDesktopWindow()
        store?.model.desktopSettingsPresented = true
    }

    @objc private func refreshFromMenu() {
        guard let store, desktopWindow?.attachedSheet == nil,
              store.model.route != .connect, !store.model.busy, !store.model.rebooting else { return }
        Task { [weak self] in await self?.store?.refreshOnce(includeSettings: true) }
    }

    @objc private func toggleSidebarFromMenu() {
        guard let store, desktopWindow?.attachedSheet == nil, store.model.route != .connect else { return }
        store.model.sidebarVisible.toggle()
    }

    @objc private func selectDesktopSectionFromMenu(_ sender: NSMenuItem) {
        guard desktopWindow?.attachedSheet == nil,
              let raw = sender.representedObject as? String,
              let section = DesktopSection(rawValue: raw),
              store?.model.route != .connect else { return }
        store?.model.desktopSection = section
        openDesktopWindow()
    }

    /// Keyboard shortcuts for the Desktop macOS window.
    private func installKeyboardShortcuts() {
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            guard self.trackingMenus.isEmpty else { return event }
            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            let chars = event.charactersIgnoringModifiers?.lowercased()
            let desktopActive = self.desktopWindow?.isKeyWindow == true
            let sheetOpen = self.desktopWindow?.attachedSheet != nil
            let isConnectedRoute = self.store?.model.route != .connect

            if flags == .command, chars == "o" {
                self.openDesktopWindow()
                return nil
            }
            if flags == .command, chars == ",", !sheetOpen {
                self.openDesktopWindow()
                self.store?.model.desktopSettingsPresented = true
                return nil
            }
            if flags == .command, chars == "q" {
                NSApp.terminate(nil)
                return nil
            }
            if flags == [.command, .control], chars == "s",
               desktopActive, !sheetOpen, isConnectedRoute {
                self.store?.model.sidebarVisible.toggle()
                return nil
            }
            if flags == .command, let characters = chars,
               desktopActive, !sheetOpen, isConnectedRoute {
                let sections: [DesktopSection] = [.overview, .sms, .cellular, .devices, .router]
                if let digit = Int(characters), (1...sections.count).contains(digit) {
                    self.store?.model.desktopSection = sections[digit - 1]
                    return nil
                }
                if characters == "r", self.store?.model.busy != true, self.store?.model.rebooting != true {
                    Task { [weak self] in await self?.store?.refreshOnce(includeSettings: true) }
                    return nil
                }
            }
            return event
        }
    }

    @objc private func forgetCredential() {
        guard let store, store.model.isRememberingCredential || store.hasStoredCredential else { return }
        let alert = NSAlert()
        alert.messageText = L10n.t("清除已保存的密码？", "Forget saved password?")
        alert.informativeText = L10n.t("将删除钥匙串中的密码。当前会话保持连接，下次启动需要手动登录。",
                                      "This deletes the Keychain entry. The current session stays connected. Sign in manually on next launch.")
        alert.addButton(withTitle: L10n.t("清除", "Forget")).hasDestructiveAction = true
        alert.addButton(withTitle: L10n.t("取消", "Cancel"))
        if alert.runModal() == .alertFirstButtonReturn {
            store.forgetCredential()
        }
    }

    @objc private func relogin() {
        guard let store, !store.model.busy else { return }
        if store.model.route != .connect {
            let alert = NSAlert()
            alert.messageText = L10n.t("切换路由器或重新登录？", "Switch router or sign in again?")
            alert.informativeText = L10n.t("将退出当前会话并清除未发送的短信和未保存的设备设置。已保存的钥匙串密码不变。",
                                          "Ends the session and discards unsent messages and unsaved router edits. Saved passwords stay in Keychain.")
            alert.addButton(withTitle: L10n.t("继续", "Continue")).hasDestructiveAction = true
            alert.addButton(withTitle: L10n.t("取消", "Cancel"))
            guard alert.runModal() == .alertFirstButtonReturn else { return }
        }
        store.model.desktopSettingsPresented = false
        store.relogin()
        openDesktopWindow()
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}


// MARK: - Store

/// Owns the session and refresh cadence. All device work happens
/// in `DeviceSession`; this type only translates results into view state.
@MainActor @Observable final class AppStore {
    let model = ShellModel()
    private var session: DeviceSession?
    private var refreshTask: Task<Void, Never>?
    private var authenticationTask: Task<Void, Never>?
    private var connectionTask: Task<Void, Never>?
    private var generation = UUID()
    private var currentCredentials: Credentials?
    private var activeSessionID: UUID?
    /// Invalidated on every outage as well as reconnect. Late secondary reads cannot
    /// repopulate a page after its live data has been erased.
    private var dataEpoch = UUID()
    private var uplinkOperationID: UUID?
    private var radioReadInFlight = false
    private var radioReadGeneration = 0
    private var radioReadTask: Task<Void, Never>?
    private var mobileReadInFlight = false
    private var mobileReadGeneration = 0
    private var ddnsReadInFlight = false
    private var ddnsReadGeneration = 0
    private var portMappingReadInFlight = false
    private var portMappingReadGeneration = 0
    private var reservationReadGeneration = 0
    private var advancedMutationInFlight = false
    private var lastThroughputSampleAt: ContinuousClock.Instant?
    /// Settings are a separate data source from the traffic sample. Background reads
    /// never toggle the switches or replace an equal value; only a user write sets
    /// settingsBusy. This is what stopped the control page from flickering every second.
    private var settingsReadInFlight = false
    private var settingsGeneration = 0
    private var lastSettingsReadAt = Date.distantPast
    private static let settingsRefreshInterval = SessionRefreshPolicy.dataInterval
    /// SMS is polled through the device API while its page is visible. Nothing is written to
    /// disk: the array is in-memory state, refreshed from get_sms_data.
    private var smsRefreshQueue = SMSRefreshQueue()
    private var lastSMSReadAt = Date.distantPast
    private var desktopWindowVisible = false

    private let keychain = CredentialStore()
    private let preferences: Preferences
    private let autoStartRefresh: Bool
    private let reconnectInitialDelay: Duration
    private let reconnectRetryDelay: Duration
    private var languageObserver: NSObjectProtocol?

    var language: AppLanguage
    var stale = false
    var keychainLoadFailed = false

    // MARK: Lifecycle

    init(preferences: Preferences = Preferences(),
         autoStartRefresh: Bool = true,
         reconnectInitialDelay: Duration = .seconds(8),
         reconnectRetryDelay: Duration = .seconds(2)) {
        self.preferences = preferences
        self.autoStartRefresh = autoStartRefresh
        self.reconnectInitialDelay = reconnectInitialDelay
        self.reconnectRetryDelay = reconnectRetryDelay
        self.language = preferences.language
        model.themePreset = preferences.themePreset
        model.customThemeColors = preferences.customThemeColors
        LiquidTokens.applyTheme(preferences.themePreset, customColors: preferences.customThemeColors)
        model.isRememberingCredential = preferences.rememberConnection
        model.draftAddress = GatewayDetector.detectDefaultGateway() ?? model.draftAddress
        wireCallbacks()
        observeLanguageChanges()
    }

    func shutdown() {
        if let languageObserver {
            NotificationCenter.default.removeObserver(languageObserver)
            self.languageObserver = nil
        }
        disconnectSession(preservingDraft: false)
    }

    var themePreset: AppThemePreset { model.themePreset }
    var customThemeColors: CustomThemeColors { model.customThemeColors }

    func setThemePreset(_ preset: AppThemePreset) {
        preferences.themePreset = preset
        model.themePreset = preset
        LiquidTokens.applyTheme(preset, customColors: model.customThemeColors)
    }

    func setCustomThemeColors(_ colors: CustomThemeColors) {
        preferences.customThemeColors = colors
        preferences.themePreset = .custom
        model.customThemeColors = colors
        model.themePreset = .custom
        LiquidTokens.applyTheme(.custom, customColors: colors)
    }

    func setLanguage(_ newLanguage: AppLanguage) {
        preferences.language = newLanguage
        language = newLanguage
    }

    private func observeLanguageChanges() {
        languageObserver = NotificationCenter.default.addObserver(
            forName: .appLanguageDidChange,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            let updated = notification.object as? AppLanguage
            MainActor.assumeIsolated {
                self?.handleLanguageDidChange(updated)
            }
        }
    }

    private func handleLanguageDidChange(_ updated: AppLanguage?) {
        let resolved = updated ?? preferences.language
        if language != resolved {
            language = resolved
        }
    }

    private func wireCallbacks() {
        model.connect = { [weak self] in self?.connect() }
        model.onDevicesSelected = { [weak self] in self?.reloadReservations() }
        model.rebootDevice = { [weak self] in self?.rebootDevice() }
        model.switchUplink = { [weak self] target in self?.switchUplink(target) }
        model.savePassword = preferences.rememberConnection
        model.detectGateway = { [weak self] in
            self?.model.draftAddress = GatewayDetector.detectDefaultGateway() ?? "192.168.8.1"
        }
        model.openCellular = { [weak self] in
            self?.model.route = .cellular
            self?.reloadRadioLocks()
        }
        model.closeCellular = { [weak self] in self?.model.route = .main }
        model.setCellLockEnabled = { [weak self] enabled in
            self?.mutateRadioLocks(enabled
                ? L10n.t("已开启小区锁定", "Cell lock enabled")
                : L10n.t("已关闭小区锁定", "Cell lock disabled")) { try await $0.setCellLockEnabled(enabled) }
        }
        model.setBandLockEnabled = { [weak self] enabled, lte, nr in
            self?.mutateRadioLocks(enabled
                ? L10n.t("已开启频段锁定", "Band lock enabled")
                : L10n.t("已关闭频段锁定", "Band lock disabled")) { try await $0.setBandLockEnabled(enabled, lte: lte, nr: nr) }
        }
        model.addLockedCell = { [weak self] cell in
            self?.mutateRadioLocks(L10n.t("已添加候选小区", "Candidate cell added")) { try await $0.addLockedCell(cell) }
        }
        model.updateLockedCell = { [weak self] cell in
            self?.mutateRadioLocks(L10n.t("已更新候选小区", "Candidate cell updated")) { try await $0.updateLockedCell(cell) }
        }
        model.deleteLockedCell = { [weak self] cell in
            self?.mutateRadioLocks(L10n.t("已删除候选小区", "Candidate cell removed")) { try await $0.deleteLockedCell(cell) }
        }
        model.disableLocks = { [weak self] in
            self?.mutateRadioLocks(L10n.t("已关闭全部锁定", "All radio locks disabled")) { try await $0.disableRadioLocks() }
        }
        model.setAirplaneMode = { [weak self] enabled in
            self?.mutateMobileNetwork(enabled
                ? L10n.t("已开启飞行模式", "Airplane mode enabled")
                : L10n.t("已关闭飞行模式", "Airplane mode disabled")) {
                try await $0.setAirplaneMode(enabled)
            }
        }
        model.setCellularData = { [weak self] enabled in
            self?.mutateMobileNetwork(enabled
                ? L10n.t("已开启蜂窝数据", "Cellular data enabled")
                : L10n.t("已关闭蜂窝数据", "Cellular data disabled")) {
                try await $0.setCellularData(enabled)
            }
        }
        model.saveAntenna = { [weak self] enabled, type in
            self?.mutateMobileNetwork(enabled
                ? L10n.format("已启用外置天线（%@）", "External antenna enabled (%@)", type.title)
                : L10n.t("已关闭外置天线", "External antenna disabled")) {
                try await $0.setAntenna(enabled: enabled, type: type)
            }
        }
        model.openDDNS = { [weak self] in
            guard let self, self.model.data.isLive else { return }
            self.model.route = .ddns
            self.reloadDDNS()
        }
        model.closeDDNS = { [weak self] in
            self?.model.route = .main
        }
        model.reloadDDNS = { [weak self] in
            self?.reloadDDNS()
        }
        model.saveDDNS = { [weak self] entry, input in
            guard let self else { throw CancellationError() }
            try await self.saveDDNS(entry, input)
        }
        model.deleteDDNS = { [weak self] entry in
            guard let self else { throw CancellationError() }
            try await self.deleteDDNS(entry)
        }
        model.setDDNSEnabled = { [weak self] entry, enabled in
            guard let self else { throw CancellationError() }
            try await self.setDDNSEnabled(entry, enabled)
        }
        model.openPortMapping = { [weak self] in
            guard let self, self.model.data.isLive else { return }
            self.model.route = .portMapping
            self.reloadPortMappings()
        }
        model.closePortMapping = { [weak self] in
            self?.model.route = .main
        }
        model.reloadPortMappings = { [weak self] in
            self?.reloadPortMappings()
        }
        model.addPortMapping = { [weak self] input in
            guard let self else { throw CancellationError() }
            try await self.addPortMapping(input)
        }
        model.updatePortMapping = { [weak self] entry, input in
            guard let self else { throw CancellationError() }
            try await self.updatePortMapping(entry, input)
        }
        model.deletePortMapping = { [weak self] entry in
            guard let self else { throw CancellationError() }
            try await self.deletePortMapping(entry)
        }
        model.setPortMappingEnabled = { [weak self] entry, enabled in
            guard let self else { throw CancellationError() }
            try await self.setPortMappingEnabled(entry, enabled)
        }
        model.removeReservation = { [weak self] device in
            guard let self else { throw CancellationError() }
            try await self.removeReservation(for: device)
        }
        model.reserveIP = { [weak self] device, ip in
            guard let self else { throw CancellationError() }
            try await self.reserveIP(for: device, ip: ip)
        }
        model.quit = { NSApp.terminate(nil) }
        model.reloadMessages = { [weak self] in self?.reloadMessages() }
        model.refreshCells = { [weak self] in self?.refreshCells() }
        model.applyLock = { [weak self] cell in self?.applyLock(to: cell) }
        model.sendSMS = { [weak self] in self?.sendSMS() }
        model.toggleSSID = { [weak self] network, enabled in
            self?.toggleSSID(network, enabled: enabled)
        }
        model.renameSSID = { [weak self] network, name in
            self?.renameSSID(network, name: name)
        }
        model.saveReboot = { [weak self] enabled, time, weekday in
            self?.saveReboot(enabled: enabled, time: time, weekday: weekday)
        }
        model.saveLED = { [weak self] enabled in self?.saveLED(enabled) }
        model.saveFan = { [weak self] mode in self?.saveFan(mode) }
        model.markThreadRead = { [weak self] thread in self?.markThreadRead(thread) }
        model.sendReply = { [weak self] thread, body in
            self?.sendReply(to: thread, body: body)
        }
        model.refreshNow = { [weak self] in
            Task { await self?.refreshOnce(includeSettings: true) }
        }
        model.onDevicesSelected = { [weak self] in
            self?.reloadReservations()
        }
        model.onControlsSelected = { [weak self] in
            self?.reloadSettings(quiet: true)
            self?.reloadDDNS(quiet: true)
            self?.reloadPortMappings(quiet: true)
        }
        model.onSMSSelected = { [weak self] in
            self?.markVisibleThreadRead()
            self?.reloadMessages(quiet: true)
        }
        model.onRadioSelected = { [weak self] in
            self?.reloadRadioLocks()
            self?.reloadMobileNetwork(quiet: true)
        }
        model.onNetworkServicesSelected = { [weak self] in
            self?.reloadDDNS(quiet: true)
            self?.reloadPortMappings(quiet: true)
        }
    }

    func activate() {
        // Opening the window must not cancel a protected read already in flight.
        startRefresh()
    }

    func setDesktopWindowVisible(_ visible: Bool) {
        desktopWindowVisible = visible
        guard visible else { return }
        activate()
        if model.route != .connect, model.desktopSection == .sms {
            markVisibleThreadRead()
            reloadMessages(quiet: true)
        }
    }

    private var visibleSMSConversationID: String? {
        guard desktopWindowVisible && model.route != .connect && model.desktopSection == .sms else { return nil }
        if model.smsRoute == .compose {
            let number = model.draftNumber.trimmingCharacters(in: .whitespacesAndNewlines)
            return number.isEmpty ? nil : number
        }
        return model.activeThreadID
    }

    private func markVisibleThreadRead() {
        guard let phone = visibleSMSConversationID,
              let thread = model.threads.first(where: { $0.id == phone }) else { return }
        markThreadRead(thread)
    }

    // MARK: Connection

    /// Explicit sign-in returns the user to `ConnectPage` to switch routers or accounts.
    func relogin() {
        guard !model.busy else { return }
        let credential = currentCredentials
        disconnectSession(preservingDraft: true)
        currentCredentials = nil
        model.route = .connect
        model.connectError = nil
        if let credential {
            model.draftAddress = (try? DeviceAddress(credential.address))?.draftText ?? credential.address
            model.draftUsername = credential.username
            model.draftPassword = ""
        } else {
            loadSavedCredentialIfAny()
        }
    }

    /// True once this process has asked for the stored credential.
    private var didAttemptKeychainLoad = false
    /// What the keychain is known to hold, so an unchanged login never touches it again.
    private var keychainSnapshot: Credentials?

    /// True while a credential is (supposed to be) in the Keychain.
    var isRememberingCredential: Bool { preferences.rememberConnection }

    /// True when a Keychain entry currently exists on disk (including post-upgrade unreadable items).
    var hasStoredCredential: Bool { keychain.exists() }

    private func setRememberConnection(_ enabled: Bool) {
        preferences.rememberConnection = enabled
        if model.isRememberingCredential != enabled {
            model.isRememberingCredential = enabled
        }
    }

    /// Removes the stored credential and turns the opt-in off while preserving an active session.
    func forgetCredential() {
        keychainSnapshot = nil
        setRememberConnection(false)
        model.savePassword = false
        model.draftPassword = ""
        if session == nil {
            currentCredentials = nil
        }
        do {
            try keychain.delete()
            model.notices.show(L10n.t("已清除保存的密码，下次需要手动登录",
                                      "Saved password cleared. Manual sign-in will be required next time."),
                               tone: .success)
        } catch {
            model.notices.show(L10n.format("未能清除钥匙串条目：%@",
                                           "Failed to clear Keychain item: %@",
                                           error.localizedDescription),
                               tone: .error)
        }
    }

    /// Silent sign-in on launch for users who ticked the Keychain box.
    func restoreSavedSessionIfRequested() {
        guard preferences.rememberConnection else { return }
        loadSavedCredentialIfAny()
        guard !model.draftPassword.isEmpty, !model.data.connected else { return }
        connect()
    }

    /// Loads a remembered credential at most once, and only if the user previously opted
    /// in. Never called from refresh paths.
    ///
    /// Why so conservative: the app is sandboxed and ad-hoc signed, so each rebuild changes
    /// its code signature and the keychain ACL stops matching. macOS then asks for
    /// authorization for an old item. The store forbids authentication UI; an unavailable
    /// item therefore returns an error once and leaves the user on the connection form.
    private func loadSavedCredentialIfAny() {
        guard !didAttemptKeychainLoad else { return }
        didAttemptKeychainLoad = true
        guard preferences.rememberConnection || model.savePassword else { return }
        do {
            if let saved = try keychain.load() {
                model.draftAddress = (try? DeviceAddress(saved.address))?.draftText ?? saved.address
                model.draftUsername = saved.username
                model.draftPassword = saved.password
                currentCredentials = saved
                keychainSnapshot = saved
            }
        } catch {
            // A denied or missing item is not fatal: fall back to manual entry.
            keychainLoadFailed = true
            setRememberConnection(false)
            model.savePassword = false
            model.notices.show(L10n.t("无法读取已保存的连接，请重新输入密码。",
                                      "Could not load saved connection. Please re-enter your password."),
                               tone: .error)
        }
    }

    /// True when retyping is the right recovery. Code 1 (already signed in elsewhere) and
    /// network errors keep the entered password; wrong-password and lockout do not.
    private static func isCredentialFailure(_ error: Error) -> Bool {
        guard let error = error as? CPEError else { return false }
        switch error {
        case .authentication:
            return true
        case .loginRejected(let message):
            let lowered = message.lowercased()
            return message.contains("密码") || message.contains("次数")
                || lowered.contains("password") || lowered.contains("attempts")
        default:
            return false
        }
    }

    func connect() {
        guard !model.busy else { return }
        model.connectError = nil
        let addressText = model.draftAddress
        let username = model.draftUsername
        let password = PasswordInput.halfWidth(model.draftPassword).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !password.isEmpty else {
            model.connectError = L10n.t("请输入密码", "Please enter the password.")
            return
        }
        let address: DeviceAddress
        do { address = try DeviceAddress(addressText) }
        catch { model.connectError = error.localizedDescription; return }

        let credentials = Credentials(address: address.url.absoluteString, username: username, password: password)
        disconnectSession(preservingDraft: true)
        currentCredentials = nil
        let id = UUID(); generation = id
        model.busy = true
        model.connectError = nil
        let next = DeviceSession(address: address)
        session = next
        activeSessionID = id

        connectionTask = Task { [weak self] in
            guard let self else { return }
            do {
                let reading = try await next.connect(username: username, password: password)
                guard self.generation == id else { await next.close(); return }
                self.currentCredentials = credentials
                self.model.lanAddress = address.hostText
                self.apply(reading)
                self.model.data.connected = true
                self.model.route = .main
                self.model.tab = 0
                self.model.busy = false
                self.stale = false
                self.persistCredential(credentials)
                // Clear the password from the text field once the session is live; the
                // session keeps its own copy for reconnects, and a failed attempt must not
                // leave a secret sitting in a visible field.
                self.model.draftPassword = ""
                self.startRefresh(delayFirstTick: true)
                // Conversations come from `get_sms_data`; load them once the session is live
                // so the SMS tab is populated before the user opens it.
                self.reloadMessages()
                self.reloadSettings()
                self.reloadRadioLocks()
                self.reloadReservations()
                self.reloadActiveSectionIfNeeded()
            } catch {
                guard self.generation == id else { return }
                self.refreshTask?.cancel(); self.refreshTask = nil
                self.model.busy = false
                self.stale = true
                // A rejected credential must not stay in the field: the next click would
                // resend the same wrong text, and three failures trigger the firmware's
                // one-minute lockout. Clear only for credential/lockout failures, not for
                // a network outage the user cannot fix by retyping.
                let clearPassword = Self.isCredentialFailure(error)
                if clearPassword { self.model.draftPassword = "" }
                self.model.connectError = error.localizedDescription
                    + (clearPassword ? L10n.t(" 密码已清空，请重新输入。", " Password cleared; please re-enter.") : "")
                self.session = nil
                self.activeSessionID = nil
                self.model.route = .connect
                await next.close()
            }
        }
    }

    /// Switches the uplink mode, surviving the LAN drop that a WAN change can cause.
    func switchUplink(_ target: UplinkTarget) {
        guard target.isSupported, !model.settingsBusy else { return }
        guard let session, let id = activeSessionID, let credentials = currentCredentials, model.data.isLive else { return }
        let epoch = dataEpoch
        let operationID = UUID()
        uplinkOperationID = operationID
        refreshTask?.cancel(); refreshTask = nil
        model.settingsBusy = true
        model.uplinkSwitchTarget = target
        model.notices.show(L10n.format("正在切换到%@…", "Switching to %@…", target.title), tone: .info)

        Task { [weak self] in
            guard let self else { return }
            defer {
                if self.uplinkOperationID == operationID {
                    self.uplinkOperationID = nil
                    self.model.settingsBusy = false; self.model.uplinkSwitchTarget = nil
                    self.startRefresh()
                }
            }
            do {
                let applied = try await session.setUplink(target)
                var settings = try await session.readSettings()
                guard self.generation == id, self.activeSessionID == id,
                      self.uplinkOperationID == operationID else { return }
                if self.dataEpoch != epoch || !self.model.data.isLive {
                    let reading = try await session.refresh()
                    guard self.generation == id, self.activeSessionID == id else { return }
                    self.apply(reading)
                    self.stale = false
                    self.reloadMessages(quiet: true); self.reloadRadioLocks()
                }
                if applied {
                    switch target {
                    case .cellular, .ethernet:
                        settings.currentWANDevice = target == .cellular
                            ? UplinkTarget.cellularDevice : UplinkTarget.ethernetDevice
                        settings.aggregationEnabled = false
                    case .aggregation:
                        settings.aggregationEnabled = true
                    case .cellularPreferred, .ethernetPreferred:
                        break
                    }
                }
                self.model.settings = settings
                self.lastSettingsReadAt = Date()
                self.model.settingsBusy = false
                self.model.uplinkSwitchTarget = nil
                self.model.notices.show(
                    applied ? L10n.format("已切换到%@", "Switched to %@", target.title)
                            : L10n.t("设备未确认切换结果", "Device did not confirm the switch."),
                    tone: applied ? .success : .error
                )
            } catch {
                guard self.generation == id, self.activeSessionID == id,
                      self.uplinkOperationID == operationID else { return }
                if error as? CPEError == .authentication {
                    self.handleSessionFailure(error, id: id, epoch: self.dataEpoch)
                    return
                }
                guard error is URLError else {
                    self.model.settingsBusy = false; self.model.uplinkSwitchTarget = nil
                    self.model.notices.show(L10n.format("切换失败：%@", "Switch failed: %@", error.localizedDescription), tone: .error)
                    self.reloadSettings(quiet: true)
                    return
                }
                // A WAN change can take the LAN/Wi-Fi path down for a few seconds, which
                // kills this session; reconnect before deciding the switch failed.
                self.invalidateDeviceData()
                self.model.settingsBusy = true; self.model.uplinkSwitchTarget = target
                self.model.notices.show(L10n.t("切换中连接中断，正在重连…", "Connection dropped during switch. Reconnecting…"), tone: .info)
                let recovered = await self.reconnect(using: credentials, replacing: id)
                guard self.uplinkOperationID == operationID else { return }
                self.uplinkOperationID = nil
                self.model.settingsBusy = false
                self.model.uplinkSwitchTarget = nil
                if let (recoveredID, reading) = recovered, self.activeSessionID == recoveredID {
                    self.finishReconnect(reading: reading)
                    self.model.notices.show(L10n.t("连接已恢复，请确认上行模式", "Connection restored. Please verify the uplink mode."), tone: .success)
                } else if self.activeSessionID == id {
                    self.startRefresh()
                    self.model.notices.show(L10n.format("切换后无法连接设备：%@", "Unable to reach device after switching: %@", error.localizedDescription), tone: .error)
                }
            }
        }
    }

    /// Shared recovery after an uplink switch or a router reboot.
    /// Returns the new session ID and initial reading without running secondary reloads
    /// while the caller still holds `settingsBusy` / `uplinkOperationID`.
    private func reconnect(using credentials: Credentials, replacing originalID: UUID,
                           attempts: Int = 6, initialDelay: Duration = .zero) async -> (id: UUID, reading: SessionReading)? {
        guard let address = try? DeviceAddress(credentials.address) else { return nil }
        do { try await Task.sleep(for: initialDelay) } catch { return nil }
        for _ in 0..<attempts {
            guard generation == originalID, activeSessionID == originalID, !Task.isCancelled else { return nil }
            try? await Task.sleep(for: reconnectRetryDelay)
            guard generation == originalID, activeSessionID == originalID, !Task.isCancelled else { return nil }
            let fresh = DeviceSession(address: address)
            do {
                let reading = try await fresh.connect(username: credentials.username,
                                                      password: credentials.password)
                guard generation == originalID, activeSessionID == originalID else { await fresh.close(); return nil }
                refreshTask?.cancel(); refreshTask = nil
                await session?.close()
                session = fresh
                let newID = UUID()
                activeSessionID = newID
                generation = newID
                dataEpoch = UUID()
                return (newID, reading)
            } catch {
                await fresh.close()
                if Self.isCredentialFailure(error) { break }
                if case CPEError.loginRejected = error { break }
                continue
            }
        }
        return nil
    }

    /// Applies a reconnected session's reading and kicks off all post-reconnect reloads
    /// once `uplinkOperationID` and `model.settingsBusy` have been cleared by the caller.
    private func finishReconnect(reading: SessionReading) {
        apply(reading)
        model.data.connected = true
        stale = false
        reloadSettings()
        reloadRadioLocks()
        reloadReservations()
        reloadMessages()
        reloadActiveSectionIfNeeded()
        startRefresh(delayFirstTick: true)
    }

    private func reloadActiveSectionIfNeeded() {
        switch model.desktopSection {
        case .router:
            reloadDDNS(quiet: true)
            reloadPortMappings(quiet: true)
        case .cellular:
            reloadMobileNetwork(quiet: true)
        case .devices:
            reloadReservations()
        case .sms, .overview:
            break
        }
    }

    /// Persists the credential only when the user asked for it.
    ///
    /// The previous version called `delete()` on every successful connect when "remember"
    /// was off, which meant a keychain round-trip (and possibly an approval prompt) for
    /// every connection. Now a connect with the box unchecked touches nothing.
    private func persistCredential(_ credentials: Credentials) {
        // The login page's checkbox is the source of truth for this connection; the stored
        // preference is only the initial state of that checkbox.
        let wasRemembering = preferences.rememberConnection
        let wantsPersistence = model.savePassword
        setRememberConnection(wantsPersistence)
        guard wantsPersistence else {
            // Unchecking is an explicit "forget me": remove any previous item.
            if wasRemembering { try? keychain.delete(); keychainSnapshot = nil }
            return
        }
        guard keychainSnapshot != credentials else { return }
        do {
            try keychain.save(credentials)
            keychainSnapshot = credentials
        } catch {
            // A Keychain failure must not break a working session; report it instead.
            setRememberConnection(false)
            model.savePassword = false
            model.notices.show(L10n.format("未能写入钥匙串：%@", "Failed to save to Keychain: %@", error.localizedDescription), tone: .error)
        }
    }

    private func disconnectSession(preservingDraft: Bool, resetPages: Bool = true) {
        generation = UUID()
        authenticationTask?.cancel(); authenticationTask = nil
        connectionTask?.cancel(); connectionTask = nil
        refreshTask?.cancel(); refreshTask = nil
        let previous = session
        session = nil
        activeSessionID = nil
        uplinkOperationID = nil
        model.busy = false
        invalidateDeviceData()
        if resetPages { model.resetSession() }
        if !preservingDraft { model.draftPassword = "" }
        if let previous { Task { await previous.close() } }
    }

    private func isCurrent(_ id: UUID, epoch: UUID) -> Bool {
        belongsToConnection(id, epoch: epoch) && !Task.isCancelled
    }

    private func belongsToConnection(_ id: UUID, epoch: UUID) -> Bool {
        generation == id && activeSessionID == id && dataEpoch == epoch
    }

    private func invalidateDeviceData() {
        dataEpoch = UUID()
        model.data = PageData(snapshot: nil)
        model.lanAddress = ""
        model.throughputHistory = []
        lastThroughputSampleAt = nil
        settingsGeneration += 1
        radioReadGeneration += 1
        radioReadTask = nil
        settingsReadInFlight = false; smsRefreshQueue = SMSRefreshQueue(); radioReadInFlight = false
        mobileReadGeneration += 1
        ddnsReadGeneration += 1
        portMappingReadGeneration += 1
        reservationReadGeneration += 1
        mobileReadInFlight = false; ddnsReadInFlight = false; portMappingReadInFlight = false
        advancedMutationInFlight = false
        model.advancedBusy = false
        model.smsBusy = false; model.settingsBusy = false; model.lockBusy = false
        reservationInFlight = false
        lastSettingsReadAt = .distantPast; lastSMSReadAt = .distantPast
        stale = true
    }

    /// Returns true when the caller must stop publishing its result or reminder.
    @discardableResult
    private func handleSessionFailure(_ error: Error, id: UUID, epoch: UUID, primaryRead: Bool = false) -> Bool {
        guard isCurrent(id, epoch: epoch) else { return true }
        if error is CancellationError || (error as? URLError)?.code == .cancelled { return true }
        if let cpe = error as? CPEError, cpe == .busy { return true }
        if error as? CPEError == .authentication {
            renewAuthentication(id: id)
            return true
        }
        if primaryRead || error is URLError {
            let wasLive = model.data.isLive
            invalidateDeviceData()
            if wasLive {
                model.notices.show(L10n.t("连接暂时中断，正在等待设备恢复。",
                                          "Connection interrupted. Waiting for device to recover."),
                                   tone: .info)
            }
            if let session { Task { await session.resetTrafficBaseline() } }
            return true
        }
        return false
    }

    /// A single silent handshake per authentication failure; failed renewal needs sign-in.
    private func renewAuthentication(id: UUID) {
        guard authenticationTask == nil else { return }
        guard let session, let credentials = currentCredentials else {
            disconnectSession(preservingDraft: true, resetPages: false)
            model.route = .connect
            model.connectError = L10n.t("登录已失效，请重新登录。", "Session expired. Please sign in again.")
            return
        }
        refreshTask?.cancel(); refreshTask = nil
        model.busy = true
        authenticationTask = Task { [weak self] in
            guard let self else { return }
            var renewed = false
            defer {
                if self.activeSessionID == id {
                    self.authenticationTask = nil; self.model.busy = false
                    self.startRefresh(delayFirstTick: renewed)
                }
            }
            do {
                let reading = try await session.connect(username: credentials.username, password: credentials.password)
                guard self.activeSessionID == id, !Task.isCancelled else { return }
                renewed = true
                self.apply(reading)
                self.stale = false
                self.reloadSettings(quiet: true)
                self.reloadRadioLocks(); self.reloadReservations()
                self.reloadMessages(quiet: true)
                if self.model.mobileNetwork == nil { self.reloadMobileNetwork(quiet: true) }
                self.reloadActiveSectionIfNeeded()
            } catch {
                guard self.activeSessionID == id, !Task.isCancelled else { return }
                self.disconnectSession(preservingDraft: true, resetPages: false)
                self.model.busy = false
                self.model.route = .connect
                self.model.connectError = L10n.t("自动重新登录失败，请重新登录。", "Automatic sign-in failed. Please sign in again.")
            }
        }
    }

    func rebootDevice() {
        guard let session, let id = activeSessionID, let credentials = currentCredentials,
              model.data.isLive, !model.settingsBusy, uplinkOperationID == nil else { return }
        let operationID = UUID()
        uplinkOperationID = operationID
        refreshTask?.cancel(); refreshTask = nil
        model.settingsBusy = true; model.rebooting = true
        Task { [weak self] in
            guard let self else { return }
            defer {
                if self.uplinkOperationID == operationID {
                    self.uplinkOperationID = nil
                    self.model.settingsBusy = false; self.model.rebooting = false
                    self.model.statusMessage = nil
                    self.startRefresh()
                }
            }
            do {
                do { try await session.rebootDevice() }
                catch is URLError {
                    // The router can close HTTP as soon as it accepts the reboot.
                }
                guard self.activeSessionID == id, self.uplinkOperationID == operationID else { return }
                self.invalidateDeviceData()
                self.model.settingsBusy = true
                let rebootMessage = L10n.t("正在重启路由器，等待重新连接…", "Rebooting router, waiting to reconnect…")
                self.model.statusMessage = rebootMessage
                self.model.notices.show(rebootMessage, tone: .info)
                let recovered = await self.reconnect(using: credentials, replacing: id,
                                                     attempts: 45, initialDelay: self.reconnectInitialDelay)
                guard self.uplinkOperationID == operationID else { return }
                self.uplinkOperationID = nil
                self.model.settingsBusy = false
                self.model.rebooting = false
                self.model.statusMessage = nil
                if let (recoveredID, reading) = recovered, self.activeSessionID == recoveredID {
                    self.finishReconnect(reading: reading)
                    self.model.notices.show(L10n.t("路由器已重新连接", "Router reconnected"), tone: .success)
                } else if self.activeSessionID == id {
                    self.startRefresh()
                    self.model.notices.show(L10n.t("暂未连接到路由器，将继续自动重试。",
                                                   "Unable to reach router yet. Continuing to retry automatically."),
                                            tone: .error)
                }
            } catch {
                guard self.activeSessionID == id else { return }
                if !self.handleSessionFailure(error, id: id, epoch: self.dataEpoch) {
                    self.model.notices.show(L10n.format("重启失败：%@", "Reboot failed: %@", error.localizedDescription), tone: .error)
                }
            }
        }
    }

    private func reloadReservations() {
        guard let session, let id = activeSessionID, model.data.isLive, !reservationInFlight else { return }
        let epoch = dataEpoch
        reservationReadGeneration += 1
        let readGeneration = reservationReadGeneration
        Task { [weak self] in
            guard let self else { return }
            do {
                let reservations = try await session.readReservations()
                guard self.isCurrent(id, epoch: epoch), readGeneration == self.reservationReadGeneration else { return }
                if self.model.reservations != reservations {
                    self.model.reservations = reservations
                }
            } catch {
                guard readGeneration == self.reservationReadGeneration else { return }
                self.handleSessionFailure(error, id: id, epoch: epoch)
            }
        }
    }

    // MARK: Refresh

    /// Polls telemetry every 3 seconds so the 90-second traffic waveform stays continuous.
    /// Only one request batch is ever started by this loop; LocalTransport serialises the device calls.
    func startRefresh(delayFirstTick: Bool = false) {
        guard autoStartRefresh, refreshTask == nil, session != nil, !model.busy else { return }
        refreshTask = Task { [weak self] in
            let clock = ContinuousClock()
            if delayFirstTick {
                guard let self else { return }
                let interval = SessionRefreshPolicy.sampleInterval(connected: self.model.data.connected)
                try? await clock.sleep(for: interval)
            }
            while !Task.isCancelled {
                guard let self, self.session != nil else { return }
                let started = clock.now
                await self.refreshOnce()
                let interval = SessionRefreshPolicy.sampleInterval(connected: self.model.data.connected)
                try? await clock.sleep(until: started.advanced(by: interval))
            }
        }
    }

    /// One traffic sample. Settings are read separately when relevant:
    /// - on entering Router / Cellular workspaces
    /// - on a manual refresh (⌘R / refresh button)
    /// - every 3 s while Router / Cellular is visible, silently
    ///
    /// A background read never sets settingsBusy, so switches never dim/flicker.
    func refreshOnce(includeSettings: Bool = false) async {
        guard let session, let id = activeSessionID, !model.busy, uplinkOperationID == nil else { return }
        let epoch = dataEpoch
        let wasLive = model.data.isLive
        let previousSMSCount = model.data.snapshot?.smsCount
        do {
            let reading = try await session.refresh()
            guard isCurrent(id, epoch: epoch) else { return }
            apply(reading)
            stale = false
            if !model.data.connected { model.data.connected = true }
            let controlsVisible = desktopWindowVisible && model.route != .connect
                && (model.desktopSection == .router || model.desktopSection == .cellular)
            let cellularVisible = desktopWindowVisible && model.route != .connect && model.desktopSection == .cellular
            let settingsDue = !wasLive || includeSettings
                || (controlsVisible
                    && Date().timeIntervalSince(lastSettingsReadAt) >= Self.settingsRefreshInterval)
            if settingsDue {
                reloadSettings(quiet: !includeSettings)
                if cellularVisible || includeSettings { reloadMobileNetwork(quiet: !includeSettings) }
            }
            if !wasLive || includeSettings {
                reloadReservations()
                if model.route == .ddns || (desktopWindowVisible && model.desktopSection == .router) {
                    reloadDDNS(quiet: !includeSettings)
                }
                if model.route == .portMapping || (desktopWindowVisible && model.desktopSection == .router) {
                    reloadPortMappings(quiet: !includeSettings)
                }
            }
            // The SMS page hits `get_sms_data` every 3 seconds while visible,
            // AND immediately whenever the device's reported `smsCount` changes.
            let smsVisible = desktopWindowVisible && model.route != .connect && model.desktopSection == .sms
            let smsCountChanged = reading.snapshot.smsCount != previousSMSCount
            if !wasLive || smsCountChanged || (smsVisible && SMSRefreshPolicy.isDue(lastRead: lastSMSReadAt)) {
                reloadMessages(quiet: true)
            }
            if !wasLive || (includeSettings && (model.route == .cellular || (desktopWindowVisible && model.desktopSection == .cellular))) {
                reloadRadioLocks()
            }
        } catch CPEError.busy {
            return
        } catch {
            handleSessionFailure(error, id: id, epoch: epoch, primaryRead: true)
        }
    }

    private func apply(_ reading: SessionReading) {
        let firstLiveReading = !model.data.isLive
        let nextData = PageData(snapshot: reading.snapshot, devices: reading.devices,
                                stale: false, connected: true)
        if model.data != nextData { model.data = nextData }
        let now = ContinuousClock.now
        let replaceLatest = lastThroughputSampleAt.map { now - $0 < .milliseconds(1_500) } ?? false
        if reading.snapshot.downloadBps != nil && reading.snapshot.uploadBps != nil {
            model.recordThroughput(downloadBps: reading.snapshot.downloadBps,
                                   uploadBps: reading.snapshot.uploadBps,
                                   replaceLatest: replaceLatest)
            if !replaceLatest { lastThroughputSampleAt = now }
        }
        // Assigning an equal array still re-renders every row; an open context menu is rebuilt
        // by that and closes, so publish only real changes.
        if model.devices != reading.devices { model.devices = reading.devices }
        let nextCells = reading.snapshot.cells.isEmpty
            ? servingOnly(reading.snapshot)
            : reading.snapshot.cells
        if model.cells != nextCells { model.cells = nextCells }
        let nextLockMode = model.radioLocks?.mode ?? reading.snapshot.lockMode
        if model.lockMode != nextLockMode { model.lockMode = nextLockMode }
        let nextLanAddress = currentCredentials.flatMap { try? DeviceAddress($0.address).hostText } ?? ""
        if model.lanAddress != nextLanAddress { model.lanAddress = nextLanAddress }
        if model.statusMessage != nil { model.statusMessage = nil }
        // Prime the in-memory controls state as soon as this connection is usable.
        // The first Controls click must not be the first mobile-network API request.
        if firstLiveReading { reloadMobileNetwork(quiet: true) }
    }

    /// Until the scan contract is verified, the discoverable list contains only the
    /// serving cell the device reports — never invented neighbours.
    private func servingOnly(_ snapshot: DeviceSnapshot) -> [CellRecord] {
        let radio = snapshot.servingRadio
        guard let band = radio.band, let pci = radio.pci else { return [] }
        return [CellRecord(tech: snapshot.activeTech == .unknown ? .nr : snapshot.activeTech,
                           band: band, pci: pci, channel: radio.arfcn,
                           rsrp: radio.rsrp, sinr: radio.sinr, state: .serving)]
    }

    // MARK: Secondary actions

    /// Enables/disables one SSID. The switch is optimistic in the UI, then the device is
    /// re-read; a rejected write snaps it back with an error reminder.
    private func toggleSSID(_ network: WiFiNetwork, enabled: Bool) {
        mutateSettings(enabled
            ? L10n.format("已开启 %@", "Enabled %@", network.ssid)
            : L10n.format("已关闭 %@", "Disabled %@", network.ssid)) { session in
            try await session.setSSIDEnabled(index: network.id, enabled: enabled)
        }
    }

    private func renameSSID(_ network: WiFiNetwork, name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        mutateSettings(L10n.format("已将 %@ 重命名为 %@", "Renamed %@ to %@", network.ssid, trimmed)) { session in
            try await session.renameSSID(index: network.id, ssid: trimmed)
        }
    }

    private func saveReboot(enabled: Bool, time: String, weekday: String) {
        mutateSettings(L10n.t("已保存定时重启计划", "Scheduled reboot saved")) { session in
            try await session.setTimedReboot(enabled: enabled, time: time, weekday: weekday)
        }
    }

    private func saveLED(_ enabled: Bool) {
        mutateSettings(enabled
            ? L10n.t("已开启机身指示灯", "Device LED enabled")
            : L10n.t("已关闭机身指示灯", "Device LED disabled")) { session in
            try await session.setLEDEnabled(enabled)
        }
    }

    private func saveFan(_ mode: FanMode) {
        mutateSettings(L10n.format("风扇已切换为%@", "Fan mode set to %@", mode.title)) { session in
            try await session.setFanMode(mode)
        }
    }

    func refreshCells() {
        guard let session, let id = activeSessionID, model.data.isLive else { return }
        let epoch = dataEpoch
        reloadRadioLocks()
        Task { [weak self] in
            guard let self else { return }
            do {
                let cells = try await session.discoverableCells()
                guard self.isCurrent(id, epoch: epoch) else { return }
                self.model.cells = cells
            } catch {
                guard !self.handleSessionFailure(error, id: id, epoch: epoch) else { return }
                self.model.cells = []
                self.model.notices.show(L10n.format("小区读取失败：%@", "Failed to read cells: %@", error.localizedDescription), tone: .error)
            }
        }
    }

    /// Loads conversations through the firmware's own get_sms_data method.
    ///
    /// - Parameters:
    ///   - quiet: background poll. It never sets smsBusy, so the reply field and buttons do
    ///     not flicker. The array is in-memory only — no local storage.
    ///
    /// Sent messages are appended optimistically, because the firmware can take a moment to
    /// include them in get_sms_data. A reload merges the device list with those pending
    /// local bubbles instead of replacing them, so the just-sent message never disappears
    /// and then reappears ("发送后不同步").
    func reloadMessages(quiet: Bool = false) {
        guard session != nil, activeSessionID != nil, model.data.isLive else {
            if !quiet {
                model.notices.show(L10n.t("未连接", "Disconnected"), tone: .error)
            }
            return
        }
        smsRefreshQueue.request(quiet: quiet)
        runNextSMSRead()
    }

    /// Every SMS read shares one queue. Requests arriving during a send/read are merged
    /// into one follow-up read, so the count-change and post-send triggers cannot be lost.
    private func runNextSMSRead() {
        guard let session, let id = activeSessionID, model.data.isLive,
              let request = smsRefreshQueue.beginNext(isSending: model.smsBusy) else { return }
        let epoch = dataEpoch
        if !request.quiet { model.smsBusy = true }
        Task { [weak self] in
            guard let self else { return }
            defer {
                if self.belongsToConnection(id, epoch: epoch) {
                    self.smsRefreshQueue.finish()
                    if !request.quiet { self.model.smsBusy = false }
                    self.runNextSMSRead()
                }
            }
            do {
                let threads = try await session.threads()
                guard self.isCurrent(id, epoch: epoch), self.model.data.isLive else { return }
                let merged = SMSThreadMerge.merge(threads: threads, keepingLocal: self.model.threads)
                let changed = self.model.threads != merged
                if changed { self.model.threads = merged }
                if let sel = self.model.selectedThreadID, !merged.contains(where: { $0.id == sel }) {
                    self.model.selectedThreadID = nil
                }
                self.lastSMSReadAt = Date()
                if changed || self.model.smsLastSync == nil || !request.quiet {
                    self.model.smsLastSync = self.lastSMSReadAt
                }
                self.markVisibleThreadRead()
            } catch {
                guard self.isCurrent(id, epoch: epoch) else { return }
                self.lastSMSReadAt = Date()
                guard !self.handleSessionFailure(error, id: id, epoch: epoch) else { return }
                if request.quiet && !self.model.threads.isEmpty { return }
                self.model.threads = []; self.model.smsLastSync = nil
                self.model.selectedThreadID = nil; self.model.smsRoute = .threads
                self.model.notices.show(L10n.format("短信读取失败：%@", "Failed to read SMS: %@", error.localizedDescription), tone: .error)
            }
        }
    }

    /// A sent message appears in the conversation immediately, with a local id. The next
    /// device read either confirms it (same body, isSent) and drops the local copy, or keeps
    /// it until the firmware catches up.
    private func appendSentMessage(to phone: String, body: String) {
        let text = body.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        let message = SMSMessage(id: "local-sent-\(UUID().uuidString)",
                                 sender: phone, body: text,
                                 date: Self.smsDateFormatter.string(from: Date()),
                                 isRead: true, isSent: true)
        if let index = model.threads.firstIndex(where: { $0.phone == phone }) {
            model.threads[index].messages.append(message)
            model.threads[index].messages.sort {
                SMSThreadMerge.sortableDateKey($0.date) < SMSThreadMerge.sortableDateKey($1.date)
            }
        } else {
            model.threads.append(SMSThread(phone: phone, messages: [message]))
        }
        model.threads.sort {
            let leftDate = SMSThreadMerge.sortableDateKey($0.lastMessage?.date ?? "")
            let rightDate = SMSThreadMerge.sortableDateKey($1.lastMessage?.date ?? "")
            if leftDate != rightDate { return leftDate > rightDate }
            return $0.phone < $1.phone
        }
    }

    private static let smsDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy/MM/dd HH:mm:ss"
        return formatter
    }()

    /// Clears the visible conversation's badge immediately, then writes those exact
    /// received nodes to the device. Merging a stale read cannot undo the local change.
    func markThreadRead(_ thread: SMSThread) {
        guard let session, let id = activeSessionID, model.data.isLive,
              visibleSMSConversationID == thread.id,
              let index = model.threads.firstIndex(where: { $0.id == thread.id }) else { return }
        let epoch = dataEpoch
        // Resolve current state rather than the row's captured value. Multiple UI/poll
        // callbacks then see the first optimistic update and do not repeat the write.
        let unread = model.threads[index].messages.filter { !$0.isRead && !$0.isSent }
        let nodes = unread.map { $0.childnode ?? $0.id }
        guard !nodes.isEmpty else { return }
        model.threads[index] = SMSThreadMerge.settingRead(true, for: unread, in: model.threads[index])
        Task { [weak self] in
            guard let self else { return }
            do { try await session.markRead(nodes) }
            catch {
                guard self.isCurrent(id, epoch: epoch) else { return }
                if let index = self.model.threads.firstIndex(where: { $0.id == thread.id }) {
                    self.model.threads[index] = SMSThreadMerge.settingRead(false, for: unread,
                                                                         in: self.model.threads[index])
                }
                guard !self.handleSessionFailure(error, id: id, epoch: epoch) else { return }
                self.model.notices.show(L10n.format("未能标记已读：%@", "Failed to mark as read: %@", error.localizedDescription), tone: .error)
                return
            }
        }
    }

    /// Reads Wi-Fi / reboot / LED / fan / MLO settings from the device.
    ///
    /// - Parameter quiet: background read. It never sets settingsBusy (so switches stay
    ///   interactive), never clears user-facing feedback, and only reports an error when
    ///   there is no previously-read settings object to keep showing.
    func reloadSettings(quiet: Bool = false) {
        guard let session, let id = activeSessionID, model.data.isLive else {
            if !quiet {
                model.notices.show(L10n.t("未连接", "Disconnected"), tone: .error)
            }
            return
        }
        let epoch = dataEpoch
        guard !settingsReadInFlight, !model.settingsBusy else { return }
        settingsReadInFlight = true
        settingsGeneration += 1
        let generationAtStart = settingsGeneration
        Task { [weak self] in
            guard let self else { return }
            do {
                let settings = try await session.readSettings()
                guard generationAtStart == self.settingsGeneration, self.isCurrent(id, epoch: epoch) else { return }
                self.settingsReadInFlight = false
                self.lastSettingsReadAt = Date()
                // Assigning an equal value would still invalidate the view and can reset a
                // SwiftUI Toggle mid-animation. Only publish a genuinely different object.
                if self.model.settings != settings {
                    self.model.settings = settings
                }
            } catch {
                guard generationAtStart == self.settingsGeneration, self.isCurrent(id, epoch: epoch) else { return }
                self.settingsReadInFlight = false
                self.lastSettingsReadAt = Date()
                guard !self.handleSessionFailure(error, id: id, epoch: epoch) else { return }
                if quiet && self.model.settings != nil { return }
                self.model.settings = nil
                self.model.notices.show(L10n.format("读取设置失败：%@", "Failed to read settings: %@", error.localizedDescription), tone: .error)
            }
        }
    }

    /// Writes share connection checks, busy state and immediate feedback.
    private enum MutationScope { case settings, radio, advanced, reservation }

    private func setMutationBusy(_ scope: MutationScope, _ busy: Bool) {
        switch scope {
        case .settings: model.settingsBusy = busy
        case .radio: model.lockBusy = busy
        case .advanced: advancedMutationInFlight = busy; updateAdvancedBusy()
        case .reservation: reservationInFlight = busy
        }
    }

    private func performMutation<Value: Sendable>(
        _ scope: MutationScope, success: String,
        action: @MainActor (DeviceSession) async throws -> Value,
        publish: @MainActor (Value) -> Void
    ) async throws {
        guard let session, let id = activeSessionID, model.data.isLive else {
            throw CPEError.unsupported(L10n.t("连接暂时中断，请恢复连接后重试。",
                                              "Connection interrupted. Please try again after reconnecting."))
        }
        let occupied = switch scope {
        case .settings: model.settingsBusy
        case .radio: model.lockBusy
        case .advanced: model.advancedBusy
        case .reservation: reservationInFlight
        }
        guard !occupied else { throw CPEError.busy }
        let epoch = dataEpoch
        setMutationBusy(scope, true)
        defer { if belongsToConnection(id, epoch: epoch) { setMutationBusy(scope, false) } }
        // Let any quiet background radio lock read exit `RadioLockService` before mutating so
        // legitimate user clicks never fail with `CPEError.busy`.
        if scope == .radio, let pendingRead = radioReadTask {
            radioReadGeneration += 1
            await pendingRead.value
            guard isCurrent(id, epoch: epoch) else { throw CancellationError() }
        }
        if scope == .settings {
            settingsGeneration += 1; settingsReadInFlight = false
            mobileReadGeneration += 1; mobileReadInFlight = false
        }
        if scope == .radio { radioReadGeneration += 1; radioReadInFlight = false; radioReadTask = nil }
        if scope == .advanced {
            ddnsReadGeneration += 1; ddnsReadInFlight = false
            portMappingReadGeneration += 1; portMappingReadInFlight = false
        }
        if scope == .reservation { reservationReadGeneration += 1 }
        do {
            let value = try await action(session)
            guard isCurrent(id, epoch: epoch) else { throw CancellationError() }
            publish(value)
            model.notices.show(success, tone: .success)
        } catch {
            handleSessionFailure(error, id: id, epoch: epoch)
            throw error
        }
    }

    private func runMutation<Value: Sendable>(
        _ scope: MutationScope, success: String,
        action: @escaping @MainActor (DeviceSession) async throws -> Value,
        publish: @escaping @MainActor (Value) -> Void
    ) {
        Task { [weak self] in
            guard let self else { return }
            do { try await self.performMutation(scope, success: success, action: action, publish: publish) }
            catch {
                guard !(error is CancellationError),
                      !(error is URLError),
                      error as? CPEError != .authentication else { return }
                self.model.notices.show(error.localizedDescription, tone: .error)
            }
        }
    }

    private func mutateSettings(_ success: String,
                                _ action: @escaping @MainActor (DeviceSession) async throws -> Bool) {
        runMutation(.settings, success: success, action: { session in
            guard try await action(session) else { throw CPEError.rejected }
            return try await session.readSettings()
        }, publish: { [weak self] settings in
            self?.model.settings = settings
            self?.lastSettingsReadAt = Date()
        })
    }

    /// Sends from the inline reply bar of a conversation.
    func sendReply(to thread: SMSThread, body: String) {
        guard let session, let id = activeSessionID, model.data.isLive else {
            model.notices.show(L10n.t("未连接", "Disconnected"), tone: .error)
            return
        }
        let epoch = dataEpoch
        let text = body.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !model.smsBusy else { return }
        model.smsBusy = true
        Task { [weak self] in
            guard let self else { return }
            do {
                try await session.sendSMS(to: thread.phone, body: text)
                guard self.isCurrent(id, epoch: epoch) else { return }
                self.model.smsBusy = false
                self.model.failedSMS = nil
                self.model.selectedThreadID = thread.phone
                self.model.replyBody = ""
                // Show the bubble immediately, then reconcile with the device twice: the
                // firmware sometimes needs a moment to list the sent message.
                self.appendSentMessage(to: thread.phone, body: text)
                self.model.smsRoute = .thread
                self.model.notices.show(L10n.t("短信已发送", "Message sent"), tone: .success)
                self.reloadMessages(quiet: true)
                try? await Task.sleep(for: .milliseconds(1_500))
                guard self.isCurrent(id, epoch: epoch) else { return }
                self.reloadMessages(quiet: true)
            } catch {
                guard self.isCurrent(id, epoch: epoch) else { return }
                self.model.failedSMS = (thread.phone, text)
                self.model.smsBusy = false
                defer { self.runNextSMSRead() }
                guard !self.handleSessionFailure(error, id: id, epoch: epoch) else { return }
                self.model.notices.show((error as? CPEError)?.errorDescription ?? error.localizedDescription, tone: .error)
            }
        }
    }

    func sendSMS() {
        guard let session, let id = activeSessionID, model.data.isLive else {
            model.notices.show(L10n.t("未连接", "Disconnected"), tone: .error)
            return
        }
        let epoch = dataEpoch
        let number = model.draftNumber.trimmingCharacters(in: .whitespacesAndNewlines)
        let body = model.draftBody.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !number.isEmpty, !body.isEmpty else {
            model.notices.show(L10n.t("请填写接收号码和短信内容", "Please enter a recipient number and message body."), tone: .error)
            return
        }
        guard !model.smsBusy else { return }
        model.smsBusy = true
        Task { [weak self] in
            guard let self else { return }
            do {
                try await session.sendSMS(to: number, body: body)
                guard self.isCurrent(id, epoch: epoch) else { return }
                self.model.smsBusy = false
                self.model.failedSMS = nil
                self.model.draftNumber = ""
                self.model.draftBody = ""
                self.appendSentMessage(to: number, body: body)
                self.model.selectedThreadID = number
                self.model.smsRoute = .thread
                self.model.notices.show(L10n.t("短信已发送", "Message sent"), tone: .success)
                self.reloadMessages(quiet: true)
                try? await Task.sleep(for: .milliseconds(1_500))
                guard self.isCurrent(id, epoch: epoch) else { return }
                self.reloadMessages(quiet: true)
            } catch {
                guard self.isCurrent(id, epoch: epoch) else { return }
                // The draft is kept so the user can retry or copy it out.
                self.model.failedSMS = (number, body)
                self.model.smsBusy = false
                defer { self.runNextSMSRead() }
                guard !self.handleSessionFailure(error, id: id, epoch: epoch) else { return }
                self.model.notices.show(L10n.format("发送失败：%@", "Failed to send message: %@", error.localizedDescription), tone: .error)
            }
        }
    }

    func applyLock(to cell: CellRecord?) {
        guard let cell, let channel = cell.channel.flatMap(Int.init), let pci = Int(cell.pci),
              cell.tech == .nr || cell.tech == .lte else {
            model.notices.show(L10n.t("缺少小区频点或 PCI，无法锁定", "Missing cell channel or PCI; cannot lock."), tone: .error)
            return
        }
        let candidate = LockedCell(index: 0, act: cell.tech == .nr ? 2 : 1, arfcn: channel, pci: pci)
        mutateRadioLocks(L10n.t("已开启小区锁定", "Cell lock enabled")) { session in
            try await session.lockCell(candidate)
        }
    }

    private func reloadRadioLocks(quiet: Bool = true) {
        guard let session, let id = activeSessionID, model.data.isLive,
              !radioReadInFlight, !model.lockBusy else { return }
        let epoch = dataEpoch
        radioReadGeneration += 1
        let readGeneration = radioReadGeneration
        radioReadInFlight = true
        let showBusy = !quiet || model.radioLocks == nil
        if showBusy { model.lockBusy = true }
        radioReadTask = Task { [weak self] in
            guard let self else { return }
            defer {
                if self.belongsToConnection(id, epoch: epoch), readGeneration == self.radioReadGeneration {
                    self.radioReadTask = nil
                }
            }
            do {
                let locks = try await session.readRadioLocks()
                guard self.isCurrent(id, epoch: epoch), readGeneration == self.radioReadGeneration else { return }
                self.radioReadInFlight = false
                if showBusy && self.model.lockBusy { self.model.lockBusy = false }
                if self.model.radioLocks != locks { self.model.radioLocks = locks }
                if self.model.lockMode != locks.mode { self.model.lockMode = locks.mode }
            } catch {
                guard self.isCurrent(id, epoch: epoch), readGeneration == self.radioReadGeneration else { return }
                self.radioReadInFlight = false
                if showBusy && self.model.lockBusy { self.model.lockBusy = false }
                guard !self.handleSessionFailure(error, id: id, epoch: epoch) else { return }
                if quiet && self.model.radioLocks != nil { return }
                self.model.radioLocks = nil; self.model.lockMode = .unknown
                self.model.notices.show(L10n.format("锁定配置读取失败：%@", "Failed to read radio locks: %@", error.localizedDescription), tone: .error)
            }
        }
    }

    private func mutateRadioLocks(_ success: String,
                                  _ action: @escaping @MainActor (DeviceSession) async throws -> RadioLockState) {
        runMutation(.radio, success: success, action: action, publish: { [weak self] locks in
            self?.model.radioLocks = locks
            self?.model.lockMode = locks.mode
        })
    }

    // MARK: Mobile network, DDNS, port mapping

    private func updateAdvancedBusy() {
        let next = advancedMutationInFlight
            || (!model.ddnsLoaded && ddnsReadInFlight)
            || (!model.portMappingsLoaded && portMappingReadInFlight)
        if model.advancedBusy != next {
            model.advancedBusy = next
        }
    }

    private func reloadMobileNetwork(quiet: Bool = true) {
        guard let session, let id = activeSessionID, model.data.isLive,
              !mobileReadInFlight, !model.settingsBusy else { return }
        let epoch = dataEpoch
        mobileReadGeneration += 1
        let readGeneration = mobileReadGeneration
        mobileReadInFlight = true
        Task { [weak self] in
            guard let self else { return }
            do {
                let state = try await session.readMobileNetwork()
                guard self.isCurrent(id, epoch: epoch), readGeneration == self.mobileReadGeneration else { return }
                self.mobileReadInFlight = false
                if self.model.mobileNetwork != state { self.model.mobileNetwork = state }
            } catch {
                guard self.isCurrent(id, epoch: epoch), readGeneration == self.mobileReadGeneration else { return }
                self.mobileReadInFlight = false
                guard !self.handleSessionFailure(error, id: id, epoch: epoch) else { return }
                if quiet {
                    if case CPEError.unsupported = error {
                        self.model.mobileNetwork = nil
                        return
                    }
                    if self.model.mobileNetwork != nil { return }
                }
                self.model.mobileNetwork = nil
                self.model.notices.show(L10n.format("移动网络读取失败：%@", "Failed to read mobile network: %@", error.localizedDescription), tone: .error)
            }
        }
    }

    private func mutateMobileNetwork(_ success: String,
                                     _ action: @escaping @MainActor (DeviceSession) async throws -> MobileNetworkState) {
        runMutation(.settings, success: success, action: action, publish: { [weak self] state in
            self?.model.mobileNetwork = state
            self?.lastSettingsReadAt = Date()
            self?.reloadRadioLocks()
        })
    }

    private func reloadDDNS(quiet: Bool = false) {
        guard let session, let id = activeSessionID, model.data.isLive,
              !ddnsReadInFlight, !advancedMutationInFlight else { return }
        let epoch = dataEpoch
        ddnsReadGeneration += 1
        let readGeneration = ddnsReadGeneration
        ddnsReadInFlight = true
        updateAdvancedBusy()
        Task { [weak self] in
            guard let self else { return }
            do {
                let wans = try await session.readWANConnections()
                let entries = try await session.readDDNS()
                guard self.isCurrent(id, epoch: epoch), readGeneration == self.ddnsReadGeneration else { return }
                self.ddnsReadInFlight = false
                if self.model.wanConnections != wans { self.model.wanConnections = wans }
                if self.model.ddnsEntries != entries { self.model.ddnsEntries = entries }
                if !self.model.ddnsLoaded { self.model.ddnsLoaded = true }
                self.updateAdvancedBusy()
            } catch {
                guard self.isCurrent(id, epoch: epoch), readGeneration == self.ddnsReadGeneration else { return }
                self.ddnsReadInFlight = false
                self.updateAdvancedBusy()
                guard !self.handleSessionFailure(error, id: id, epoch: epoch) else { return }
                if quiet && self.model.ddnsLoaded { return }
                self.model.ddnsEntries = []
                self.model.ddnsLoaded = false
                self.model.notices.show(L10n.format("DDNS 读取失败：%@", "Failed to read DDNS: %@", error.localizedDescription), tone: .error)
            }
        }
    }

    private func reloadPortMappings(quiet: Bool = false) {
        guard let session, let id = activeSessionID, model.data.isLive,
              !portMappingReadInFlight, !advancedMutationInFlight else { return }
        let epoch = dataEpoch
        portMappingReadGeneration += 1
        let readGeneration = portMappingReadGeneration
        portMappingReadInFlight = true
        updateAdvancedBusy()
        Task { [weak self] in
            guard let self else { return }
            do {
                let wans = try await session.readWANConnections()
                let entries = try await session.readPortMappings()
                guard self.isCurrent(id, epoch: epoch), readGeneration == self.portMappingReadGeneration else { return }
                self.portMappingReadInFlight = false
                if self.model.wanConnections != wans { self.model.wanConnections = wans }
                if self.model.portMappings != entries { self.model.portMappings = entries }
                if !self.model.portMappingsLoaded { self.model.portMappingsLoaded = true }
                self.updateAdvancedBusy()
            } catch {
                guard self.isCurrent(id, epoch: epoch), readGeneration == self.portMappingReadGeneration else { return }
                self.portMappingReadInFlight = false
                self.updateAdvancedBusy()
                guard !self.handleSessionFailure(error, id: id, epoch: epoch) else { return }
                if quiet && self.model.portMappingsLoaded { return }
                self.model.portMappings = []
                self.model.portMappingsLoaded = false
                self.model.notices.show(L10n.format("端口映射读取失败：%@", "Failed to read port mappings: %@", error.localizedDescription), tone: .error)
            }
        }
    }

    private func saveDDNS(_ entry: DDNSEntry?, _ input: DDNSInput) async throws {
        try await performMutation(.advanced, success: L10n.t("已保存 DDNS", "DDNS saved"), action: { session in
            if let entry { return try await session.updateDDNS(entry, with: input) }
            return try await session.addDDNS(input)
        }, publish: { model.ddnsEntries = $0; model.ddnsLoaded = true })
    }

    private func deleteDDNS(_ entry: DDNSEntry) async throws {
        try await performMutation(.advanced, success: L10n.t("已删除 DDNS", "DDNS deleted"), action: {
            try await $0.deleteDDNS(entry)
        }, publish: { model.ddnsEntries = $0 })
    }

    private func setDDNSEnabled(_ entry: DDNSEntry, _ enabled: Bool) async throws {
        try await performMutation(.advanced,
                                  success: enabled ? L10n.t("已启用 DDNS", "DDNS enabled") : L10n.t("已停用 DDNS", "DDNS disabled"),
                                  action: {
            try await $0.setDDNSEnabled(entry, enabled)
        }, publish: { model.ddnsEntries = $0 })
    }

    private func addPortMapping(_ input: PortMappingInput) async throws {
        try await performMutation(.advanced, success: L10n.t("已添加端口映射", "Port mapping added"), action: {
            try await $0.addPortMapping(input)
        }, publish: { model.portMappings = $0; model.portMappingsLoaded = true })
    }

    private func updatePortMapping(_ entry: PortMappingEntry, _ input: PortMappingInput) async throws {
        try await performMutation(.advanced, success: L10n.t("已更新端口映射", "Port mapping updated"), action: {
            try await $0.updatePortMapping(entry, with: input)
        }, publish: { model.portMappings = $0 })
    }

    private func deletePortMapping(_ entry: PortMappingEntry) async throws {
        try await performMutation(.advanced, success: L10n.t("已删除端口映射", "Port mapping deleted"), action: {
            try await $0.deletePortMapping(entry)
        }, publish: { model.portMappings = $0 })
    }

    private func setPortMappingEnabled(_ entry: PortMappingEntry, _ enabled: Bool) async throws {
        try await performMutation(.advanced,
                                  success: enabled ? L10n.t("已启用端口映射", "Port mapping enabled") : L10n.t("已停用端口映射", "Port mapping disabled"),
                                  action: {
            try await $0.setPortMappingEnabled(entry, enabled)
        }, publish: { model.portMappings = $0 })
    }

    private var reservationInFlight = false
    private func reserveIP(for device: ConnectedDevice, ip: String) async throws {
        guard let mac = device.mac else { throw DHCPReservationError.invalidMACAddress }
        try await performMutation(.reservation, success: L10n.t("已设置静态 IP", "Static IP reserved"), action: {
            try await $0.reserveIP(mac: mac, ip: ip)
        }, publish: { model.reservations = $0 })
    }

    private func removeReservation(for device: ConnectedDevice) async throws {
        guard let mac = device.mac,
              let reservation = model.reservations.first(where: {
                  $0.mac.uppercased().replacingOccurrences(of: "-", with: ":") == mac.uppercased().replacingOccurrences(of: "-", with: ":")
              }) else { return }
        try await performMutation(.reservation, success: L10n.t("已解除静态 IP 绑定", "Static IP reservation removed"), action: {
            try await $0.removeReservation(reservation)
        }, publish: { model.reservations = $0 })
    }
}
