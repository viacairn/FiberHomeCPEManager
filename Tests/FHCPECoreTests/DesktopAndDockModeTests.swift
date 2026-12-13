import AppKit
import SwiftUI
import Testing
import Foundation
@testable import FHCPECore
@testable import FHCPEMUI
@testable import FHCPEM

@MainActor @Suite(.serialized) struct DesktopAndDockModeTests {
    @Test func throughputHistoryCapsAt90SecondsAndClearsOnSessionReset() {
        #expect(ShellModel.throughputWindowSeconds == 90)
        #expect(ShellModel.throughputSampleIntervalSeconds == 3)
        #expect(ShellModel.maxThroughputSamples == 31)

        let model = ShellModel()
        for i in 1...45 {
            model.recordThroughput(downloadBps: Double(i * 1_000_000), uploadBps: Double(i * 250_000))
        }
        #expect(model.throughputHistory.count == 31)
        #expect(model.throughputHistory.first?.downloadBps == 15_000_000)
        #expect(model.throughputHistory.last?.downloadBps == 45_000_000)

        model.resetSession()
        #expect(model.throughputHistory.isEmpty)
    }

    @Test func themePresetPreferenceDefaultsToChatGPTGlassAndPersistsAllPresetsAndCustomColors() throws {
        let suite = "fhcpem.themepref.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let prefs = Preferences(defaults: defaults)
        #expect(prefs.themePreset == .chatGPTGlass)
        #expect(AppThemePreset.builtInCases == [.chatGPTGlass, .mistBlue, .warmOat, .quietQuartz])

        for preset in AppThemePreset.allCases {
            prefs.themePreset = preset
            #expect(prefs.themePreset == preset)
            #expect(Preferences(defaults: defaults).themePreset == preset)
        }

        var custom = CustomThemeColors()
        custom.light.signal = 0x112233
        custom.dark.canvas = 0x050607
        prefs.customThemeColors = custom
        #expect(Preferences(defaults: defaults).customThemeColors == custom)
    }

    @Test func appStoreSyncsThemePresetAndManualColorsWithPreferencesModelAndLiquidTokens() throws {
        let previousTheme = LiquidTokens.currentTheme
        let previousCustom = LiquidTokens.customColors
        defer { LiquidTokens.applyTheme(previousTheme, customColors: previousCustom) }

        let suite = "fhcpem.themestore.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let prefs = Preferences(defaults: defaults)
        let store = AppStore(preferences: prefs, autoStartRefresh: false)
        defer { store.shutdown() }

        #expect(store.themePreset == .chatGPTGlass)
        #expect(LiquidTokens.currentTheme == .chatGPTGlass)

        store.setThemePreset(.warmOat)
        #expect(store.themePreset == .warmOat)
        #expect(store.model.themePreset == .warmOat)
        #expect(prefs.themePreset == .warmOat)
        #expect(LiquidTokens.currentTheme == .warmOat)

        var custom = LiquidThemePalette.exportCustomColors(from: .mistBlue)
        custom.dark.signal = 0x22AAFF
        store.setCustomThemeColors(custom)
        #expect(store.themePreset == .custom)
        #expect(store.customThemeColors == custom)
        #expect(prefs.themePreset == .custom)
        #expect(prefs.customThemeColors == custom)
        #expect(LiquidTokens.currentTheme == .custom)
        #expect(LiquidTokens.customColors == custom)
    }

    @Test func desktopWindowPreservesDefaultSizeAfterMountingHostingController() {
        _ = NSApplication.shared
        let model = ShellModel(route: .connect)
        let controller = NSHostingController(rootView: DesktopShellView(model: model))
        controller.sizingOptions = []
        let defaultSize = NSSize(width: Theme.desktopDefaultWidth, height: Theme.desktopDefaultHeight)
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: defaultSize),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.setFrameOrigin(NSPoint(x: -4000, y: -4000))
        window.contentViewController = controller
        window.setContentSize(defaultSize)
        window.orderFrontRegardless()
        defer { window.close() }

        controller.view.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.08))

        #expect(abs(window.contentRect(forFrameRect: window.frame).width - Theme.desktopDefaultWidth) < 1)
        #expect(abs(window.contentRect(forFrameRect: window.frame).height - Theme.desktopDefaultHeight) < 1)
    }

    @Test func desktopShellMakeWindowPreservesMinSizeAndKeepsScrollViewsInBounds() {
        _ = NSApplication.shared
        let model = ShellModel(route: .main)
        model.desktopSection = .overview
        var snap = DeviceSnapshot()
        snap.model = "LG6851F"
        snap.firmware = "RP0112"
        snap.network = "5G"
        snap.wanConnected = true
        model.data = PageData(snapshot: snap, devices: [], stale: false, connected: true)
        let narrow = NSSize(width: Theme.desktopMinWidth, height: Theme.desktopMinHeight)
        let window = DesktopShellView(model: model).makeWindow(size: narrow)
        window.setFrameOrigin(NSPoint(x: -4000, y: -4000))
        window.orderFrontRegardless()
        defer { window.close() }

        let hosting = window.contentViewController!.view
        hosting.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.08))
        hosting.layoutSubtreeIfNeeded()

        #expect(window.minSize == narrow)
        #expect(window.contentMinSize == narrow)
        #expect(abs(window.frame.width - Theme.desktopMinWidth) < 1)
        #expect(abs(window.frame.height - Theme.desktopMinHeight) < 1)

        func allScrollViews(in view: NSView) -> [NSScrollView] {
            let own = (view as? NSScrollView).map { [$0] } ?? []
            return own + view.subviews.flatMap { allScrollViews(in: $0) }
        }
        let scrollers = allScrollViews(in: hosting)
        #expect(!scrollers.isEmpty)
        for scroller in scrollers {
            let frame = scroller.convert(scroller.bounds, to: hosting)
            #expect(hosting.bounds.insetBy(dx: -1, dy: -1).contains(frame))
        }
    }

    @Test func shellModelIsolatesPerThreadReplyDraftsAndClearsFailedSMSOnReset() {
        let model = ShellModel(route: .main)
        model.selectedThreadID = "10010"
        model.replyBody = "check balance"
        model.draftBody = "new compose draft"

        model.selectedThreadID = "10086"
        #expect(model.replyBody == "")
        model.replyBody = "check bill"

        model.selectedThreadID = "10010"
        #expect(model.replyBody == "check balance")
        #expect(model.draftBody == "new compose draft")

        model.failedSMS = ("10010", "check balance")
        model.resetSession()
        #expect(model.failedSMS == nil)
        #expect(model.replyBody == "")
        #expect(model.draftBody == "")
    }

    @Test func manualThemeHexParserAndBuiltInContrastChecks() {
        #expect(DesktopSettingsSheet.parseHex("#0072D0") == 0x0072D0)
        #expect(DesktopSettingsSheet.parseHex(" 18a4ff ") == 0x18A4FF)
        #expect(DesktopSettingsSheet.parseHex("#FFF") == nil)
        #expect(DesktopSettingsSheet.parseHex("#GGGGGG") == nil)

        for preset in AppThemePreset.builtInCases {
            let palette = LiquidThemePalette.palette(for: preset)
            #expect(palette.light.card == palette.light.cardProminent)
            #expect(palette.dark.card == palette.dark.cardProminent)
            #expect(palette.light.glassChrome == palette.light.canvas)
            #expect(palette.dark.glassChrome == palette.dark.canvas)
            #expect(DesktopSettingsSheet.contrastRatio(palette.light.ink, palette.light.card) >= 4.5)
            #expect(DesktopSettingsSheet.contrastRatio(palette.dark.ink, palette.dark.card) >= 4.5)
            #expect(DesktopSettingsSheet.contrastRatio(palette.light.inkSecondary, palette.light.card) >= 4.5)
            #expect(DesktopSettingsSheet.contrastRatio(palette.dark.inkSecondary, palette.dark.card) >= 4.5)
            #expect(DesktopSettingsSheet.contrastRatio(palette.light.ink, palette.light.canvas) >= 4.5)
            #expect(DesktopSettingsSheet.contrastRatio(palette.dark.ink, palette.dark.canvas) >= 4.5)
            #expect(DesktopSettingsSheet.contrastRatio(palette.light.signalForeground, palette.light.signal) >= 4.5)
            #expect(DesktopSettingsSheet.contrastRatio(palette.dark.signalForeground, palette.dark.signal) >= 4.5)
        }
        #expect(LiquidTokens.hex(from: LiquidTokens.trafficDownload) != LiquidTokens.hex(from: LiquidTokens.trafficUpload))
        #expect(CustomThemeModeColors.defaultLight.signal == LiquidThemePalette.chatGPTGlass.light.signal)
        #expect(DesktopSettingsSheet.contrastRatio(
            CustomThemeModeColors.defaultLight.signalForeground,
            CustomThemeModeColors.defaultLight.signal
        ) >= 4.5)
    }

    @Test func routerSectionTitleIsConciseInEnglish() {
        let previous = L10n.overrideLanguage
        defer { L10n.overrideLanguage = previous }
        L10n.overrideLanguage = .en
        #expect(DesktopSection.router.title == "Router")
    }

    @Test func recentlyConnectedDevicesSortsAscendingByOnlineSecondsWithUnknownLast() {
        let devices = [
            ConnectedDevice(id: "d1", name: "NAS", ip: "192.168.8.10", access: .wired, onlineSeconds: 86_400),
            ConnectedDevice(id: "d2", name: "Unknown B", ip: "192.168.8.15", access: .wifi24G, onlineSeconds: nil),
            ConnectedDevice(id: "d3", name: "iPad", ip: "192.168.8.12", access: .wifi5G, onlineSeconds: 180),
            ConnectedDevice(id: "d4", name: "Watch", ip: "192.168.8.13", access: .wifi24G, onlineSeconds: 0),
            ConnectedDevice(id: "d5", name: "Phone", ip: "192.168.8.11", access: .wifi5G, onlineSeconds: 180),
            ConnectedDevice(id: "d6", name: "MacBook", ip: "192.168.8.14", access: .wifi5G, onlineSeconds: 3_600),
            ConnectedDevice(id: "d7", name: "Unknown A", ip: "192.168.8.16", access: .wired, onlineSeconds: nil)
        ]

        let top5 = DesktopOverviewView.recentlyConnectedDevices(from: devices, limit: 5)
        #expect(top5.map(\.id) == ["d4", "d3", "d5", "d6", "d1"])

        let all = DesktopOverviewView.recentlyConnectedDevices(from: devices, limit: 10)
        #expect(all.map(\.id) == ["d4", "d3", "d5", "d6", "d1", "d7", "d2"])

        let subMinute = L10n.withLanguage(.zhHans) { DeviceRow.onlineText(15) }
        #expect(subMinute == "<1 分")
        let subMinuteEn = L10n.withLanguage(.en) { DeviceRow.onlineText(0) }
        #expect(subMinuteEn == "<1m")
        #expect(DeviceRow.onlineText(nil) == nil)
    }

    @Test func overviewOTPExtractorDetectsCodesWithoutFalsePositives() {
        #expect(OverviewOTPExtractor.extractCode(from: "【示例】您的登录验证码为 482910，5分钟内有效。") == "482910")
        #expect(OverviewOTPExtractor.extractCode(from: "Your verification code is 739104. Do not share.") == "739104")
        #expect(OverviewOTPExtractor.extractCode(from: "8521 is your one-time code for Demo App.") == "8521")
        #expect(OverviewOTPExtractor.extractCode(from: "2026/10/09 套餐剩余 42 GB，详情请致电 10010。") == nil)
        #expect(OverviewOTPExtractor.extractCode(from: "Your device firmware RP0112 update completed.") == nil)
        #expect(OverviewOTPExtractor.extractCode(from: "Your shipping order #482910 arrived.") == nil)
        #expect(OverviewOTPExtractor.extractCode(from: "Barcode 739104 scanned at warehouse.") == nil)
        #expect(OverviewOTPExtractor.extractCode(from: "Ping 8521 ms on backup link.") == nil)
    }

    @Test func deviceTableSortMaintainsStrictWeakOrderingAndPlacesNilOnlineLast() {
        let devices = [
            ConnectedDevice(id: "d1", name: "Beta", ip: "192.168.8.10", access: .wifi5G, onlineSeconds: nil),
            ConnectedDevice(id: "d2", name: "Alpha", ip: "192.168.8.10", access: .wifi5G, onlineSeconds: 300),
            ConnectedDevice(id: "d3", name: "Gamma", ip: "192.168.8.11", access: .wifi5G, onlineSeconds: 300),
            ConnectedDevice(id: "d4", name: "Delta", ip: "192.168.8.12", access: .wired, onlineSeconds: 900),
            ConnectedDevice(id: "d5", name: "Epsilon", ip: "192.168.8.13", access: .wifi24G, onlineSeconds: nil)
        ]

        let onlineDesc = DesktopDevicesView.sortDevices(devices, by: .online, ascending: false)
        #expect(onlineDesc.map(\.id) == ["d4", "d2", "d3", "d1", "d5"])

        let onlineAsc = DesktopDevicesView.sortDevices(devices, by: .online, ascending: true)
        #expect(onlineAsc.map(\.id) == ["d2", "d3", "d4", "d1", "d5"])

        let linkDesc = DesktopDevicesView.sortDevices(devices, by: .link, ascending: false)
        #expect(linkDesc.count == devices.count)
        let linkDescRepeat = DesktopDevicesView.sortDevices(linkDesc, by: .link, ascending: false)
        #expect(linkDescRepeat == linkDesc)

        let ipDesc = DesktopDevicesView.sortDevices(devices, by: .ip, ascending: false)
        #expect(ipDesc.count == devices.count)
        #expect(DesktopDevicesView.sortDevices(ipDesc, by: .ip, ascending: false) == ipDesc)
    }

    @Test func stackedBarWidthsNeverExceedTotalWidthWithSkewedCounts() {
        let totalWidth: CGFloat = 340
        let widths = DesktopOverviewView.stackedBarWidths(counts: [1, 1, 100], totalWidth: totalWidth, minSegmentWidth: 8)
        #expect(widths.count == 3)
        #expect(widths.allSatisfy { $0 >= 8 })
        #expect(abs(widths.reduce(0, +) - totalWidth) < 0.01)

        let narrow = DesktopOverviewView.stackedBarWidths(counts: [1, 1, 1], totalWidth: 18, minSegmentWidth: 8)
        #expect(abs(narrow.reduce(0, +) - 18) < 0.01)
    }

    @Test func shellModelActiveThreadFallsBackAndResetClearsStatusMessage() {
        let model = ShellModel(route: .main)
        model.statusMessage = "Rebooting…"
        model.threads = [
            SMSThread(phone: "10010", messages: [
                SMSMessage(id: "m1", sender: "10010", body: "Hello", date: "2026/12/13 10:00:00", isRead: false, isSent: false)
            ])
        ]
        model.selectedThreadID = "deleted-thread"
        #expect(model.activeThreadID == "10010")
        model.replyBody = "draft text"
        #expect(model.selectedThreadID == "10010")
        #expect(model.replyBody == "draft text")

        model.resetSession()
        #expect(model.statusMessage == nil)
        #expect(model.activeThreadID == nil)
    }

    @Test func connectPageCleanAddressPreservesHTTPSAndStripsPaths() {
        #expect(ConnectPage.cleanAddress("https://192.168.8.1/login.html") == "https://192.168.8.1")
        #expect(ConnectPage.cleanAddress("https://router.local:8443/index") == "https://router.local:8443")
        #expect(ConnectPage.cleanAddress("http://192.168.8.1/login.html") == "192.168.8.1")
        #expect(ConnectPage.cleanAddress("  192.168.8.1:8080/foo  ") == "192.168.8.1:8080")
    }

    @Test func settingsSheetKeepsIdenticalFixedDimensionsAcrossAllTabs() {
        _ = NSApplication.shared
        let model = ShellModel(route: .main)
        model.lanAddress = "192.168.8.1"
        for route in [DesktopSettingsSheet.Route.main, .theme, .manual] {
            let controller = NSHostingController(rootView: DesktopSettingsSheet(model: model, initialRoute: route))
            let size = controller.sizeThatFits(in: NSSize(width: 1000, height: 1000))
            #expect(abs(size.width - DesktopSettingsSheet.sheetWidth) < 1)
            #expect(abs(size.height - DesktopSettingsSheet.sheetHeight) < 1)
        }
    }

    @Test func allDesktopWorkspacesFitFlatWithoutOverflowAtDefaultSize() {
        _ = NSApplication.shared
        let defaultSize = NSSize(width: Theme.desktopDefaultWidth, height: Theme.desktopDefaultHeight)
        var snap = DeviceSnapshot()
        snap.model = "LG6851F"
        snap.firmware = "RP0112"
        snap.network = "5G"
        snap.activeTech = .nr
        snap.nrMode = "SA"
        snap.wanConnected = true
        snap.wanAddress = "198.51.100.21"
        snap.plmn = "46001"
        snap.uplink = .cellular
        snap.uplinkAvailable = true
        snap.temperature = "31.7"
        snap.uptime = "18460"
        snap.downloadBps = 102_400_000
        snap.uploadBps = 12_800_000
        snap.todayBytes = 9_420_000_000
        snap.monthBytes = 126_800_000_000
        snap.nr.rsrp = "-83"; snap.nr.rsrq = "-12"; snap.nr.sinr = "7"; snap.nr.rssi = "-68"
        snap.nr.band = "n78"; snap.nr.pci = "101"; snap.nr.arfcn = "634464"; snap.nr.tac = "42"

        let devices = [
            ConnectedDevice(id: "1", name: "MacBook Pro", ip: "192.168.8.101", access: .wired, mac: "02:00:00:00:00:10", onlineSeconds: 18420),
            ConnectedDevice(id: "2", name: "iPhone", ip: "192.168.8.102", access: .wifi5G, onlineSeconds: 9240),
            ConnectedDevice(id: "3", name: "Living Room TV", ip: "192.168.8.104", access: .wifi24G, onlineSeconds: 3600),
            ConnectedDevice(id: "4", name: "iPad Air", ip: "192.168.8.105", access: .wifi5G, onlineSeconds: 420),
            ConnectedDevice(id: "5", name: "HomePod", ip: "192.168.8.106", access: .wifi24G, onlineSeconds: 35)
        ]
        let threads = [
            SMSThread(phone: "10010", messages: [
                SMSMessage(id: "m1", sender: "10010", body: "【示例】您的登录验证码为 482910，5分钟内有效。", date: "2026-12-13 16:40:00", isRead: false, isSent: false)
            ]),
            SMSThread(phone: "10086", messages: [
                SMSMessage(id: "m2", sender: "10086", body: "本月套餐剩余流量 42.5 GB，可正常使用 5G 网络。", date: "2026-12-13 16:30:00", isRead: true, isSent: false)
            ]),
            SMSThread(phone: "95588", messages: [
                SMSMessage(id: "m3", sender: "95588", body: "账户动账提醒：尾号 1234 消费人民币 28.00 元。", date: "2026-12-13 15:40:00", isRead: true, isSent: false)
            ])
        ]
        let cells = [
            CellRecord(tech: .nr, band: "N78", pci: "101", channel: "634464", rsrp: "-83", sinr: "7", state: .serving),
            CellRecord(tech: .nr, band: "N78", pci: "102", channel: "634464", rsrp: "-89", sinr: "1", state: .neighbor)
        ]

        func allScrollViews(in view: NSView) -> [NSScrollView] {
            let own = (view as? NSScrollView).map { [$0] } ?? []
            return own + view.subviews.flatMap { allScrollViews(in: $0) }
        }

        for section in DesktopSection.allCases {
            let model = ShellModel(
                route: .main,
                data: PageData(snapshot: snap, devices: devices, stale: false, connected: true),
                devices: devices,
                cells: cells,
                lockMode: .automatic
            )
            model.threads = threads
            model.desktopSection = section
            model.lanAddress = "192.168.8.1"
            model.radioLocks = RadioLockState(cells: [LockedCell(index: 1, act: 2, arfcn: 634464, pci: 101)], lteBands: [1, 3], nrBands: [41, 78])
            var routerSettings = DeviceSettings()
            routerSettings.currentWANDevice = UplinkTarget.cellularDevice
            routerSettings.wifi = [
                WiFiNetwork(id: 1, ssid: "DEMO-2G", enabled: true, band: "2.4G", security: "WPA2-PSK"),
                WiFiNetwork(id: 5, ssid: "DEMO-5G", enabled: true, band: "5G", security: "WPA3-SAE")
            ]
            routerSettings.rebootEnabled = true
            routerSettings.rebootTime = "04:30"
            routerSettings.rebootWeekday = "Sunday"
            routerSettings.ledOn = true
            routerSettings.fanMode = "2"
            routerSettings.mloGroups = 0
            model.settings = routerSettings
            model.ddnsLoaded = true
            model.portMappingsLoaded = true
            for i in 0..<ShellModel.maxThroughputSamples {
                model.recordThroughput(downloadBps: Double(40 + i * 2) * 1_000_000, uploadBps: Double(8 + (i % 5)) * 1_000_000)
            }

            let window = DesktopShellView(model: model).makeWindow(size: defaultSize)
            window.setFrameOrigin(NSPoint(x: -4000, y: -4000))
            window.orderFrontRegardless()
            defer { window.close() }

            let hosting = window.contentViewController!.view
            hosting.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.08))
            hosting.layoutSubtreeIfNeeded()

            #expect(abs(window.frame.width - defaultSize.width) < 1)
            #expect(abs(window.frame.height - defaultSize.height) < 1)

            if let zoomButton = window.standardWindowButton(.zoomButton) {
                let zoomFrameInHosting = zoomButton.convert(zoomButton.bounds, to: hosting)
                #expect(zoomFrameInHosting.maxX <= 78)
            }

            for scroller in allScrollViews(in: hosting) {
                guard let document = scroller.documentView, scroller.contentSize.width > 0 else { continue }
                let frame = scroller.convert(scroller.bounds, to: hosting)
                #expect(hosting.bounds.insetBy(dx: -1, dy: -1).contains(frame))
                #expect(document.frame.width - scroller.contentSize.width <= 2)
                #expect(document.frame.height - scroller.contentSize.height <= 2)
            }
        }
    }
}
