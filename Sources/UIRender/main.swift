import AppKit
import ScreenCaptureKit
import SwiftUI
import FHCPECore
import FHCPEMUI

/// Development-only renderer. Mounts the real macOS Desktop SwiftUI window and captures
/// only its own synthetic window via ScreenCaptureKit so compositor-backed Liquid Glass,
/// native traffic lights, and visual effects match the shipped app bundle.
@main
struct UIRender {
    @MainActor private static var previewWindow: NSWindow?

    @MainActor
    static func main() {
        let args = CommandLine.arguments
        if let langArg = args.first(where: { $0.hasPrefix("--lang=") }) {
            let code = String(langArg.dropFirst("--lang=".count)).lowercased()
            if code.hasPrefix("en") {
                L10n.overrideLanguage = .en
            } else if code.hasPrefix("zh") {
                L10n.overrideLanguage = .zhHans
            } else {
                fputs("UIRender: unsupported --lang value '\(code)' (use zh or en)\n", stderr)
                exit(1)
            }
        }
        if args.contains("--always-scrollbars") {
            var arguments = UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain)
            arguments["AppleShowScrollBars"] = "Always"
            UserDefaults.standard.setVolatileDomain(arguments, forName: UserDefaults.argumentDomain)
        }
        var size = NSSize(width: Theme.desktopDefaultWidth, height: Theme.desktopDefaultHeight)
        if let option = args.first(where: { $0.hasPrefix("--size=") }) {
            let parts = option.dropFirst("--size=".count).split(separator: "x", omittingEmptySubsequences: false)
            guard parts.count == 2, let width = Int(parts[0]), let height = Int(parts[1]),
                  CGFloat(width) >= Theme.desktopMinWidth, CGFloat(height) >= Theme.desktopMinHeight else {
                fputs("UIRender: expected --size=WIDTHxHEIGHT (minimum \(Int(Theme.desktopMinWidth))x\(Int(Theme.desktopMinHeight)))\n", stderr)
                exit(1)
            }
            size = NSSize(width: width, height: height)
        }

        let app = NSApplication.shared
        // Match the packaged desktop app's activation policy (.regular) so active window chrome,
        // native traffic lights, and macOS Liquid Glass backdrop match the real shipped .app.
        app.setActivationPolicy(.regular)
        if args.contains("--interactive-preview") || ProcessInfo.processInfo.environment["FHCPEM_INTERACTIVE_PREVIEW"] == "1" {
            if args.contains("--dark") {
                app.appearance = NSAppearance(named: .darkAqua)
            } else if args.contains("--light") {
                app.appearance = NSAppearance(named: .aqua)
            }
            installPreviewMenu()
            do {
                let model = try Fixtures().connected()
                let window = DesktopShellView(model: model).makeWindow(size: size)
                window.title = L10n.t("FiberHome CPE Manager · 模拟数据预览", "FiberHome CPE Manager · Preview")
                window.center()
                window.makeKeyAndOrderFront(nil)
                previewWindow = window
                app.activate(ignoringOtherApps: true)
                app.run()
            } catch {
                fputs("UIRender: failed to build preview fixture: \(error)\n", stderr)
                exit(1)
            }
            return
        }

        Task { @MainActor in
            await run(args: args, size: size)
            exit(0)
        }
        app.run()
    }

    @MainActor
    private static func installPreviewMenu() {
        let mainMenu = NSMenu()
        let appItem = NSMenuItem()
        mainMenu.addItem(appItem)
        let appMenu = NSMenu(title: "UIRender")
        appItem.submenu = appMenu
        appMenu.addItem(NSMenuItem(title: L10n.t("退出预览", "Quit Preview"),
                                   action: #selector(NSApplication.terminate(_:)),
                                   keyEquivalent: "q"))

        let editItem = NSMenuItem()
        mainMenu.addItem(editItem)
        let editMenu = NSMenu(title: L10n.t("编辑", "Edit"))
        editItem.submenu = editMenu
        editMenu.addItem(NSMenuItem(title: L10n.t("剪切", "Cut"), action: #selector(NSText.cut(_:)), keyEquivalent: "x"))
        editMenu.addItem(NSMenuItem(title: L10n.t("拷贝", "Copy"), action: #selector(NSText.copy(_:)), keyEquivalent: "c"))
        editMenu.addItem(NSMenuItem(title: L10n.t("粘贴", "Paste"), action: #selector(NSText.paste(_:)), keyEquivalent: "v"))
        editMenu.addItem(NSMenuItem(title: L10n.t("全选", "Select All"), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a"))
        NSApp.mainMenu = mainMenu
    }

    @MainActor
    static func run(args: [String], size: NSSize) async {
        let outDir = args.dropFirst().first { !$0.hasPrefix("--") } ?? "./render"
        let dark = args.contains("--dark")
        NSApp.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        do {
            try FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)
        } catch {
            fputs("UIRender: failed to create output directory '\(outDir)': \(error)\n", stderr)
            exit(1)
        }

        let pages = args.first { $0.hasPrefix("--pages=") }
            .map { Set($0.dropFirst("--pages=".count).split(separator: ",").map(String.init)) }
        let renderer = Renderer(outputDirectory: outDir, dark: dark, pages: pages, size: size)
        do {
            try await renderer.renderAll()
            print("wrote \(renderer.written.count) images to \(outDir)")
            for path in renderer.written { print(path) }
            let report = (outDir as NSString).appendingPathComponent("layout.json")
            let data = try JSONSerialization.data(withJSONObject: renderer.layoutMetrics,
                                                  options: [.prettyPrinted, .sortedKeys])
            try data.write(to: URL(fileURLWithPath: report), options: .atomic)
        } catch {
            fputs("UIRender: render/write failed: \(error)\n", stderr)
            exit(1)
        }
        if !renderer.layoutIssues.isEmpty {
            for issue in renderer.layoutIssues { print("LAYOUT FAIL: \(issue)") }
            exit(2)
        }
    }
}

private enum RenderError: Error, LocalizedError {
    case windowNotFound(String)
    case bitmapCreationFailed(String)
    case pngEncodingFailed(String)
    var errorDescription: String? {
        switch self {
        case .windowNotFound(let name): "Cannot locate renderer window for \(name)"
        case .bitmapCreationFailed(let name): "Failed to create bitmap for \(name)"
        case .pngEncodingFailed(let name): "Failed to encode PNG for \(name)"
        }
    }
}

@MainActor
final class Renderer {
    let outputDirectory: String
    let dark: Bool
    let pages: Set<String>?
    let size: NSSize
    var written: [String] = []
    var layoutMetrics: [[String: Any]] = []
    var layoutIssues: [String] = []
    let fixtures = Fixtures()

    init(outputDirectory: String, dark: Bool, pages: Set<String>?, size: NSSize) {
        self.outputDirectory = outputDirectory
        self.dark = dark
        self.pages = pages
        self.size = size
    }

    func renderAll() async throws {
        LiquidTokens.applyTheme(.chatGPTGlass, customColors: CustomThemeColors())

        let desktopPages: [(String, DesktopSection)] = [
            ("desktop-01-home", .overview),
            ("desktop-02-sms", .sms),
            ("desktop-03-cellular", .cellular),
            ("desktop-04-devices", .devices),
            ("desktop-05-manage", .router)
        ]
        for (name, section) in desktopPages {
            let model = try fixtures.connected()
            model.desktopSection = section
            try await renderDesktop(name, model: model)
        }
        try await renderDesktop("desktop-collapsed", model: try fixtures.connected(), sidebarVisible: false)

        if pages?.contains("desktop-offline") == true {
            let model = ShellModel(route: .main)
            model.desktopSection = .overview
            model.lanAddress = "192.168.8.1"
        model.customThemeColors = CustomThemeColors()
            try await renderDesktop("desktop-offline", model: model)
        }
        if pages?.contains("desktop-rebooting") == true {
            let model = ShellModel(route: .main)
            model.desktopSection = .router
            model.rebooting = true
            model.lanAddress = "192.168.8.1"
        model.customThemeColors = CustomThemeColors()
            try await renderDesktop("desktop-rebooting", model: model)
        }
        if pages?.contains("sms-compose") == true {
            let model = try fixtures.connected()
            model.desktopSection = .sms
            model.smsRoute = .compose
            model.draftNumber = "10010"
            model.draftBody = L10n.t("流量查询", "Check data usage")
            try await renderDesktop("sms-compose", model: model)
        }
        if pages?.contains("sms-retry") == true {
            let model = try fixtures.connected()
            model.desktopSection = .sms
            model.selectedThreadID = model.threads.first?.id
            model.replyBody = L10n.t("查询本月剩余流量", "Check remaining monthly data")
            model.failedSMS = (model.threads.first?.phone ?? "10010", model.replyBody)
            try await renderDesktop("sms-retry", model: model)
        }

        let settingsPages: [(String, DesktopSettingsSheet.Route, AppThemePreset)] = [
            ("settings-01-main", .main, .chatGPTGlass),
            ("settings-02-theme", .theme, .chatGPTGlass),
            ("settings-03-manual", .manual, .custom)
        ]
        for (name, route, preset) in settingsPages where shouldRender(name) {
            let model = try fixtures.connected()
            model.themePreset = preset
            LiquidTokens.applyTheme(preset, customColors: model.customThemeColors)
            try await renderSettings(name, model: model, route: route)
            LiquidTokens.applyTheme(.chatGPTGlass, customColors: CustomThemeColors())
        }

        for (renderName, preset) in [("theme-warm-oat", AppThemePreset.warmOat),
                                     ("theme-quiet-quartz", AppThemePreset.quietQuartz)] where shouldRender(renderName) {
            LiquidTokens.applyTheme(preset)
            let model = try fixtures.connected()
            model.themePreset = preset
            model.desktopSection = .overview
            try await renderDesktop(renderName, model: model)
            LiquidTokens.applyTheme(.chatGPTGlass)
        }

        try await renderDesktop("desktop-08-connect", model: fixtures.firstRun())
    }

    private func shouldRender(_ name: String) -> Bool {
        pages?.contains(name) != false
    }

    func renderDesktop(_ name: String, model: ShellModel, sidebarVisible: Bool = true) async throws {
        guard shouldRender(name) else { return }
        let window = DesktopShellView(model: model, sidebarVisible: sidebarVisible).makeWindow(size: size)
        try await capture(name, window: window, expectedSize: size)
    }

    func renderSettings(_ name: String, model: ShellModel, route: DesktopSettingsSheet.Route) async throws {
        // Present the real macOS .sheet attached to DesktopShellView — identical to the shipped app.
        model.desktopSection = .overview
        model.desktopSettingsRoute = route
        let hostWindow = DesktopShellView(model: model).makeWindow(size: size)
        defer {
            model.desktopSettingsPresented = false
            hostWindow.close()
        }
        hostWindow.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        hostWindow.center()
        hostWindow.makeKeyAndOrderFront(nil)
        if !NSApp.isActive { NSApp.activate(ignoringOtherApps: true) }
        hostWindow.contentViewController?.view.layoutSubtreeIfNeeded()
        model.desktopSettingsPresented = true

        let deadline = ContinuousClock.now.advanced(by: .seconds(2))
        while hostWindow.attachedSheet == nil, ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(25))
        }
        guard let sheetWindow = hostWindow.attachedSheet else {
            throw RenderError.windowNotFound(name)
        }
        sheetWindow.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        let expectedSheetSize = NSSize(width: DesktopSettingsSheet.sheetWidth, height: DesktopSettingsSheet.sheetHeight)
        if abs(sheetWindow.frame.size.width - expectedSheetSize.width) > 1
            || abs(sheetWindow.frame.size.height - expectedSheetSize.height) > 1 {
            layoutIssues.append("\(name): requested sheet \(NSStringFromSize(expectedSheetSize)), got \(NSStringFromSize(sheetWindow.frame.size))")
        }
        // On macOS, ScreenCaptureKit captures an attached sheet together with its host window
        // composite, so configure the bitmap dimensions to match hostWindow (zero letterboxing).
        try await capture(
            name,
            window: sheetWindow,
            expectedSize: expectedSheetSize,
            captureFrameSize: hostWindow.frame.size,
            closeOnExit: false
        )
    }

    func capture(
        _ name: String,
        window: NSWindow,
        expectedSize: NSSize?,
        captureFrameSize: NSSize? = nil,
        closeOnExit: Bool = true
    ) async throws {
        defer { if closeOnExit { window.close() } }
        window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        if closeOnExit {
            window.center()
            window.makeKeyAndOrderFront(nil)
        }
        guard let hosting = window.contentViewController?.view ?? window.contentView else {
            throw RenderError.windowNotFound(name)
        }
        if !NSApp.isActive { NSApp.activate(ignoringOtherApps: true) }
        hosting.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(450))
        hosting.layoutSubtreeIfNeeded()

        if let expectedSize,
           abs(window.frame.size.width - expectedSize.width) > 1 || abs(window.frame.size.height - expectedSize.height) > 1 {
            layoutIssues.append("\(name): requested \(NSStringFromSize(expectedSize)), got \(NSStringFromSize(window.frame.size))")
        }
        for scroller in scrollViews(in: hosting) {
            guard let document = scroller.documentView, scroller.contentSize.width > 0 else { continue }
            let extra = document.frame.width - scroller.contentSize.width
            let insets = scroller.contentInsets
            let frame = scroller.convert(scroller.bounds, to: hosting)
            if !hosting.bounds.insetBy(dx: -1, dy: -1).contains(frame) {
                layoutIssues.append("\(name): scroll view \(NSStringFromRect(frame)) extends outside the window")
            }
            layoutMetrics.append([
                "page": name,
                "window": NSStringFromSize(window.frame.size),
                "scrollFrame": NSStringFromRect(frame),
                "document": NSStringFromRect(document.frame),
                "viewport": NSStringFromSize(scroller.contentSize),
                "unobscuredHeight": scroller.contentSize.height - insets.top - insets.bottom,
                "topInset": insets.top, "bottomInset": insets.bottom,
                "horizontalOverflow": extra,
                "verticalOverflow": max(0, document.frame.height + insets.top + insets.bottom - scroller.contentSize.height)
            ])
            if extra > 2 { layoutIssues.append("\(name): horizontal overflow \(extra) pt") }
        }

        let rep: NSBitmapImageRep
        if #available(macOS 14.4, *) {
            // cacheDisplay omits compositor-backed Liquid Glass and NSVisualEffectView layers.
            let content = try await SCShareableContent.currentProcess
            guard let ownWindow = content.windows.first(where: { $0.windowID == window.windowNumber }) else {
                throw RenderError.windowNotFound(name)
            }
            let filter = SCContentFilter(desktopIndependentWindow: ownWindow)
            let config = SCStreamConfiguration()
            let outputSize = captureFrameSize ?? window.frame.size
            config.width = Int(outputSize.width * window.backingScaleFactor)
            config.height = Int(outputSize.height * window.backingScaleFactor)
            config.showsCursor = false
            config.ignoreShadowsSingleWindow = true
            config.ignoreGlobalClipSingleWindow = true
            let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
            rep = NSBitmapImageRep(cgImage: image)
        } else {
            guard let bitmap = hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds) else {
                throw RenderError.bitmapCreationFailed(name)
            }
            hosting.cacheDisplay(in: hosting.bounds, to: bitmap)
            rep = bitmap
        }
        guard let data = rep.representation(using: .png, properties: [:]) else {
            throw RenderError.pngEncodingFailed(name)
        }
        let path = (outputDirectory as NSString).appendingPathComponent("\(name).png")
        try data.write(to: URL(fileURLWithPath: path), options: .atomic)
        written.append(path)
    }

    private func scrollViews(in view: NSView) -> [NSScrollView] {
        let own = (view as? NSScrollView).map { [$0] } ?? []
        return own + view.subviews.flatMap { scrollViews(in: $0) }
    }
}

// MARK: - Synthetic Fixtures

@MainActor
struct Fixtures {
    func snapshot() -> DeviceSnapshot {
        var s = DeviceSnapshot()
        s.model = "LG6851F"
        s.firmware = "RP0112"
        s.network = "5G"
        s.activeTech = .nr
        s.nrMode = "SA"
        s.manufacturer = "FiberHome"
        s.operatorName = "Unicom"
        s.smsCount = 28
        s.uptime = "18460"
        s.wanConnected = true
        s.ethernetConnected = false
        s.ethernetAddress = nil
        s.wanAddress = "198.51.100.21"
        s.uplinkEvidence = L10n.t("蜂窝已连接 · 以太网未接入", "Cellular Connected · Ethernet Unplugged")
        s.temperature = "31.7"
        s.plmn = "46001"
        s.uplink = .cellular
        s.uplinkAvailable = true
        s.signalBars = 4
        s.nr.rsrp = "-83"
        s.nr.rssi = "-68"
        s.nr.qci = "8"
        s.nr.cqi = "12"
        s.nr.power = "-1"
        s.nr.dlAmbrKbps = 512000
        s.nr.ulAmbrKbps = 102400
        s.nr.rsrq = "-12"
        s.nr.sinr = "7"
        s.nr.band = "n78"
        s.nr.pci = "101"
        s.nr.cell = "70000000001"
        s.nr.tac = "42"
        s.nr.plmn = "46001"
        s.nr.arfcn = "634464"
        s.downloadBps = 102_400_000
        s.uploadBps = 12_800_000
        s.todayBytes = 9_420_000_000
        s.monthBytes = 126_800_000_000
        s.devicesKnown = true
        s.deviceCount = 9
        return s
    }

    func devices() -> [ConnectedDevice] {
        [
            .init(id: "1", name: "MacBook Pro", ip: "192.168.8.101", access: .wired, mac: "02:00:00:00:00:10", deviceType: "laptop", onlineSeconds: 18420),
            .init(id: "2", name: "iPhone", ip: "192.168.8.102", access: .wifi5G, deviceType: "phone", onlineSeconds: 9240),
            .init(id: "3", name: "Demo-Device-b42402", ip: "192.168.8.103", access: .wifi24G, hostname: "Demo-Device-2841e0", onlineSeconds: 3600),
            .init(id: "4", name: L10n.t("客厅电视", "Living Room TV"), ip: "192.168.8.104", access: .wired, deviceType: "tv", onlineSeconds: 43200),
            .init(id: "5", name: "Demo-Device-ecbea2", ip: "192.168.8.105", access: .wifi24G, deviceType: "game", onlineSeconds: 1800),
            .init(id: "6", name: "MacBook Air", ip: "192.168.8.109", access: .wifi5G, deviceType: "laptop", onlineSeconds: 7200),
            .init(id: "7", name: L10n.t("客厅平板", "iPad Air"), ip: "192.168.8.110", access: .wifi5G, deviceType: "tablet", onlineSeconds: 5400),
            .init(id: "8", name: "Demo-Device-43d125", ip: "192.168.8.111", access: .wired, deviceType: "desktop", onlineSeconds: 86400),
            .init(id: "9", name: "Demo-Device-b98d85", ip: "192.168.8.112", access: .wifi24G, onlineSeconds: 900)
        ]
    }

    func cells() -> [CellRecord] {
        [
            .init(tech: .nr, band: "N78", pci: "101", channel: "634464", rsrp: "-83", sinr: "7", state: .serving),
            .init(tech: .nr, band: "N78", pci: "102", channel: "634464", rsrp: "-89", sinr: "1", state: .neighbor),
            .init(tech: .nr, band: "N78", pci: "103", channel: "634464", rsrp: "-101", sinr: "-8", state: .neighbor)
        ]
    }

    func settings() -> DeviceSettings {
        var s = DeviceSettings()
        s.currentWANDevice = UplinkTarget.cellularDevice
        s.aggregationEnabled = false
        s.wifi = [
            .init(id: 1, ssid: "FHCPEM-DEMO-2G", enabled: true, band: "2.4G", security: "WPA2-PSK"),
            .init(id: 2, ssid: "FHCPEM-DEMO-WIFI", enabled: false, band: "2.4G", security: "WPA2-PSK"),
            .init(id: 5, ssid: "FHCPEM-DEMO-5G", enabled: true, band: "5G", security: "WPA3-SAE"),
            .init(id: 6, ssid: "FHCPEM-DEMO-5G-B", enabled: false, band: "5G", security: "WPA2-PSK")
        ]
        s.rebootEnabled = true
        s.rebootTime = "04:30"
        s.rebootWeekday = "Sunday"
        s.ledOn = true
        s.fanMode = "2"
        s.mloGroups = 0
        return s
    }

    func threads() -> [SMSThread] {
        [
            SMSThread(phone: "10010", messages: [
                .init(id: "1", sender: "10010",
                      body: L10n.t("合成测试通知 32fc：演示套餐剩余 42 GB，仅用于界面与测试。",
                                   "Synthetic notice 32fc: 42 GB remaining on demo plan (UI fixture only)."),
                      date: "2026/10/09 10:12:00", isRead: true),
                .init(id: "send-1", sender: "10010",
                      body: L10n.t("流量查询", "Check balance"),
                      date: "2026/10/09 13:58:10", isRead: true, isSent: true, childnode: "1"),
                .init(id: "2", sender: "10010",
                      body: L10n.t("合成测试通知 2a90：演示套餐剩余 42 GB，仅用于界面与测试。",
                                   "Synthetic notice 2a90: 42 GB remaining on demo plan (UI fixture only)."),
                      date: "2026/10/09 13:58:55", isRead: false)
            ]),
            SMSThread(phone: L10n.t("安全验证", "Security"), messages: [
                .init(id: "4", sender: L10n.t("安全验证", "Security"),
                      body: L10n.t("【示例服务】登录验证码 482910，5 分钟内有效（仅用于界面演示）。",
                                   "[Demo] Your verification code is 482910. Valid for 5 min (UI fixture)."),
                      date: "2026/10/09 14:02:15", isRead: false)
            ]),
            SMSThread(phone: L10n.t("服务通知", "Carrier Notice"), messages: [
                .init(id: "3", sender: L10n.t("服务通知", "Carrier Notice"),
                      body: L10n.t("您的设备已完成固件升级。", "Your device firmware update has completed."),
                      date: "2026/10/08 09:00:00", isRead: true)
            ])
        ]
    }

    func connected() throws -> ShellModel {
        let model = ShellModel(route: .main, tab: 0,
                               data: PageData(snapshot: snapshot(), devices: devices(), stale: false, connected: true),
                               devices: devices(), cells: cells(), lockMode: .automatic)
        model.reservations = [try DHCPReservation(mac: "02:00:00:00:00:10", ip: "192.168.8.101")]
        model.reserveIP = { _, _ in }
        model.removeReservation = { _ in }
        model.radioLocks = RadioLockState(
            cells: [LockedCell(index: 1, act: 2, arfcn: 634464, pci: 101)],
            lteBands: [1, 3, 8],
            nrBands: [41, 78]
        )
        model.settings = settings()
        let wan = WANConnectionRef(device: 1, link: .ipoe, name: "1_INTERNET_R_VID_", enabled: true)
        model.mobileNetwork = MobileNetworkState(airplaneMode: false, cellularDataEnabled: true,
                                                 antennaEnabled: true, antennaType: .n78n77, cellularWAN: wan)
        model.wanConnections = [wan]
        model.ddnsLoaded = true; model.portMappingsLoaded = true
        model.ddnsEntries = [DDNSEntry(wan: wan, index: 1, provider: "dyndns", hostname: "example.invalid",
                                       username: "example", password: "fixture-only", enabled: false)]
        model.portMappings = [PortMappingEntry(wan: wan, index: 1, localIP: "192.168.8.120",
                                               internalPort: 8080, internalEnd: 8080,
                                               externalPort: 18080, externalEnd: 18080,
                                               proto: .tcp, enabled: false)]
        model.threads = threads()
        model.smsLastSync = Date()
        model.lanAddress = "192.168.8.1"
        model.customThemeColors = CustomThemeColors()
        model.setThemePreset = { [weak model] preset in
            model?.themePreset = preset
            LiquidTokens.applyTheme(preset)
        }
        model.setCustomThemeColors = { [weak model] colors in
            model?.customThemeColors = colors
            model?.themePreset = .custom
            LiquidTokens.applyTheme(.custom, customColors: colors)
        }
        // 31 samples spanning the full 90-second window at 3-second intervals (-90s … Now).
        model.throughputHistory = [
            .init(downloadBps: 38_000_000, uploadBps: 7_200_000),
            .init(downloadBps: 44_500_000, uploadBps: 8_100_000),
            .init(downloadBps: 52_000_000, uploadBps: 9_400_000),
            .init(downloadBps: 49_200_000, uploadBps: 8_600_000),
            .init(downloadBps: 64_800_000, uploadBps: 10_200_000),
            .init(downloadBps: 78_500_000, uploadBps: 11_800_000),
            .init(downloadBps: 92_000_000, uploadBps: 13_400_000),
            .init(downloadBps: 84_600_000, uploadBps: 12_000_000),
            .init(downloadBps: 71_000_000, uploadBps: 10_500_000),
            .init(downloadBps: 66_400_000, uploadBps: 9_800_000),
            .init(downloadBps: 82_000_000, uploadBps: 11_400_000),
            .init(downloadBps: 108_500_000, uploadBps: 15_200_000),
            .init(downloadBps: 126_000_000, uploadBps: 17_600_000),
            .init(downloadBps: 132_400_000, uploadBps: 18_200_000),
            .init(downloadBps: 119_000_000, uploadBps: 16_100_000),
            .init(downloadBps: 104_500_000, uploadBps: 14_300_000),
            .init(downloadBps: 89_000_000, uploadBps: 12_500_000),
            .init(downloadBps: 76_200_000, uploadBps: 10_800_000),
            .init(downloadBps: 83_400_000, uploadBps: 11_600_000),
            .init(downloadBps: 97_800_000, uploadBps: 13_200_000),
            .init(downloadBps: 114_000_000, uploadBps: 15_400_000),
            .init(downloadBps: 121_600_000, uploadBps: 16_800_000),
            .init(downloadBps: 108_000_000, uploadBps: 14_500_000),
            .init(downloadBps: 94_200_000, uploadBps: 12_900_000),
            .init(downloadBps: 88_500_000, uploadBps: 11_700_000),
            .init(downloadBps: 99_400_000, uploadBps: 13_100_000),
            .init(downloadBps: 112_800_000, uploadBps: 14_900_000),
            .init(downloadBps: 118_200_000, uploadBps: 15_600_000),
            .init(downloadBps: 106_000_000, uploadBps: 13_900_000),
            .init(downloadBps: 98_600_000, uploadBps: 12_400_000),
            .init(downloadBps: 102_400_000, uploadBps: 12_800_000)
        ]
        return model
    }

    func firstRun() -> ShellModel {
        ShellModel(route: .connect)
    }
}
