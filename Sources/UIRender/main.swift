import AppKit
import SwiftUI
import FHCPECore
import FHCPEMUI

/// Development-only renderer. Mounts the macOS Desktop SwiftUI shell offscreen and writes PNGs
/// so layout and visual alignment can be inspected without Screen Recording permission.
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
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        if args.contains("--interactive-preview") || ProcessInfo.processInfo.environment["FHCPEM_INTERACTIVE_PREVIEW"] == "1" {
            app.setActivationPolicy(.regular)
            let model = Fixtures().connected()
            let controller = NSHostingController(rootView: DesktopShellView(model: model))
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: Theme.desktopDefaultWidth, height: Theme.desktopDefaultHeight),
                styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                backing: .buffered, defer: false
            )
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            window.title = L10n.t("FiberHome CPE Manager · 模拟数据预览", "FiberHome CPE Manager · Preview")
            window.contentViewController = controller
            window.center()
            window.makeKeyAndOrderFront(nil)
            previewWindow = window
            app.activate(ignoringOtherApps: true)
            app.run()
            return
        }

        let outDir = args.dropFirst().first { !$0.hasPrefix("--") } ?? "./render"
        let dark = args.contains("--dark")
        do {
            try FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)
        } catch {
            fputs("UIRender: failed to create output directory '\(outDir)': \(error)\n", stderr)
            exit(1)
        }

        let pages = args.first { $0.hasPrefix("--pages=") }
            .map { Set($0.dropFirst("--pages=".count).split(separator: ",").map(String.init)) }
        let renderer = Renderer(outputDirectory: outDir, dark: dark, pages: pages)
        do {
            try renderer.renderAll()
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
        if !renderer.horizontalOverflow.isEmpty {
            for issue in renderer.horizontalOverflow { print("LAYOUT FAIL: \(issue)") }
            exit(2)
        }
    }
}

private enum RenderError: Error, LocalizedError {
    case bitmapCreationFailed(String)
    case pngEncodingFailed(String)
    var errorDescription: String? {
        switch self {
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
    var written: [String] = []
    var layoutMetrics: [[String: Any]] = []
    var horizontalOverflow: [String] = []
    let fixtures = Fixtures()

    init(outputDirectory: String, dark: Bool, pages: Set<String>?) {
        self.outputDirectory = outputDirectory
        self.dark = dark
        self.pages = pages
    }

    func renderAll() throws {
        let reservation = try DHCPReservation(mac: "02:00:00:00:00:10", ip: "192.168.8.101")
        LiquidTokens.applyTheme(.chatGPTGlass)

        let desktopPages: [(String, DesktopSection)] = [
            ("desktop-01-home", .overview),
            ("desktop-02-sms", .sms),
            ("desktop-03-cellular", .cellular),
            ("desktop-04-devices", .devices),
            ("desktop-05-manage", .router)
        ]
        for (name, section) in desktopPages {
            try render(name, width: Theme.desktopDefaultWidth, height: Theme.desktopDefaultHeight) {
                let model = fixtures.connected()
                model.desktopSection = section
                model.devices[0].mac = "02:00:00:00:00:10"
                model.reservations = [reservation]
                model.reserveIP = { _, _ in }
                model.removeReservation = { _ in }
                model.radioLocks = RadioLockState(
                    cells: [LockedCell(index: 1, act: 2, arfcn: 634464, pci: 101)],
                    lteBands: [1, 3, 8],
                    nrBands: [41, 78]
                )
                return DesktopShellView(model: model)
            }
        }
        try render("settings-01-main", width: 680, height: 404) {
            LiquidTokens.applyTheme(.chatGPTGlass)
            let model = fixtures.connected()
            model.themePreset = .chatGPTGlass
            return DesktopSettingsSheet(model: model, initialRoute: .main)
        }
        try render("settings-02-theme", width: 680, height: 368) {
            LiquidTokens.applyTheme(.chatGPTGlass)
            let model = fixtures.connected()
            model.themePreset = .chatGPTGlass
            return DesktopSettingsSheet(model: model, initialRoute: .theme)
        }
        try render("settings-03-manual", width: 680, height: 422) {
            LiquidTokens.applyTheme(.chatGPTGlass)
            let model = fixtures.connected()
            model.themePreset = .custom
            return DesktopSettingsSheet(model: model, initialRoute: .manual)
        }
        for (renderName, preset) in [("theme-warm-oat", AppThemePreset.warmOat),
                                     ("theme-quiet-quartz", AppThemePreset.quietQuartz)] {
            try render(renderName, width: Theme.desktopDefaultWidth, height: Theme.desktopDefaultHeight) {
                LiquidTokens.applyTheme(preset)
                let model = fixtures.connected()
                model.themePreset = preset
                model.desktopSection = .overview
                model.devices[0].mac = "02:00:00:00:00:10"
                model.reservations = [reservation]
                return DesktopShellView(model: model)
            }
            LiquidTokens.applyTheme(.chatGPTGlass)
        }
        try render("desktop-08-connect", width: Theme.desktopDefaultWidth, height: Theme.desktopDefaultHeight) {
            DesktopShellView(model: fixtures.firstRun())
        }
    }

    func render(_ name: String, width: CGFloat, height: CGFloat,
                settleTime: TimeInterval = 0.35,
                @ViewBuilder body: () -> some View) throws {
        guard pages?.contains(name) != false else { return }
        let root = body()
            .frame(width: width, height: height)
            .background(dark ? Color.black : Color.white)
        let controller = NSHostingController(rootView: ForcedAppearance(content: root, dark: dark))
        let hosting = controller.view
        hosting.frame = CGRect(x: 0, y: 0, width: width, height: height)
        let window = NSWindow(contentRect: hosting.frame,
                              styleMask: [.borderless],
                              backing: .buffered, defer: false)
        defer { window.orderOut(nil) }
        window.contentViewController = controller
        window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        window.orderFrontRegardless()
        hosting.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(settleTime))
        hosting.layoutSubtreeIfNeeded()
        if settleTime > 0.1 { RunLoop.main.run(until: Date().addingTimeInterval(0.15)) }

        for scroller in scrollViews(in: hosting) {
            guard let document = scroller.documentView, scroller.contentSize.width > 0 else { continue }
            let extra = document.frame.width - scroller.contentSize.width
            let insets = scroller.contentInsets
            layoutMetrics.append([
                "page": name,
                "document": NSStringFromRect(document.frame),
                "viewport": NSStringFromSize(scroller.contentSize),
                "unobscuredHeight": scroller.contentSize.height - insets.top - insets.bottom,
                "topInset": insets.top, "bottomInset": insets.bottom,
                "horizontalOverflow": extra,
                "verticalOverflow": max(0, document.frame.height + insets.top + insets.bottom - scroller.contentSize.height)
            ])
            if extra > 2 { horizontalOverflow.append("\(name): horizontal overflow \(extra) pt") }
        }

        hosting.layoutSubtreeIfNeeded()
        let bounds = hosting.bounds
        guard let rep = hosting.bitmapImageRepForCachingDisplay(in: bounds) else {
            throw RenderError.bitmapCreationFailed(name)
        }
        hosting.cacheDisplay(in: bounds, to: rep)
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

private struct ForcedAppearance<Content: View>: View {
    let content: Content
    let dark: Bool
    var body: some View {
        content
            .preferredColorScheme(dark ? .dark : .light)
            .environment(\.fhcpemGlassEnabled, false)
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
            .init(id: "1", name: "MacBook Pro", ip: "192.168.8.101", access: .wired, deviceType: "laptop", onlineSeconds: 18420),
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
            SMSThread(phone: L10n.t("服务通知", "Carrier Notice"), messages: [
                .init(id: "3", sender: L10n.t("服务通知", "Carrier Notice"),
                      body: L10n.t("您的设备已完成固件升级。", "Your device firmware update has completed."),
                      date: "2026/10/08 09:00:00", isRead: true)
            ])
        ]
    }

    func connected() -> ShellModel {
        let model = ShellModel(route: .main, tab: 0,
                               data: PageData(snapshot: snapshot(), devices: devices(), stale: false, connected: true),
                               devices: devices(), cells: cells(), lockMode: .automatic)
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
        model.throughputHistory = [
            .init(downloadBps: 42_000_000, uploadBps: 8_400_000),
            .init(downloadBps: 68_500_000, uploadBps: 11_200_000),
            .init(downloadBps: 81_200_000, uploadBps: 9_800_000),
            .init(downloadBps: 74_000_000, uploadBps: 14_500_000),
            .init(downloadBps: 118_000_000, uploadBps: 18_200_000),
            .init(downloadBps: 132_400_000, uploadBps: 15_900_000),
            .init(downloadBps: 95_600_000, uploadBps: 12_100_000),
            .init(downloadBps: 88_000_000, uploadBps: 10_400_000),
            .init(downloadBps: 109_000_000, uploadBps: 13_800_000),
            .init(downloadBps: 124_500_000, uploadBps: 16_400_000),
            .init(downloadBps: 98_200_000, uploadBps: 11_600_000),
            .init(downloadBps: 102_400_000, uploadBps: 12_800_000)
        ]
        return model
    }

    func firstRun() -> ShellModel {
        ShellModel(route: .connect)
    }
}
