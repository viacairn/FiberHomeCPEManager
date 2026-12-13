import AppKit
import SwiftUI
import Testing
import Foundation
@testable import FHCPECore
@testable import FHCPEMUI
@testable import FHCPEM

@MainActor @Suite(.serialized) struct DesktopAndDockModeTests {
    @Test func dockPreferenceDefaultsTrueAndPersistsDetach() throws {
        let suite = "fhcpem.dockpref.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let prefs = Preferences(defaults: defaults)
        #expect(prefs.showInDock == true)

        prefs.showInDock = false
        #expect(prefs.showInDock == false)
        #expect(Preferences(defaults: defaults).showInDock == false)

        prefs.showInDock = true
        #expect(Preferences(defaults: defaults).showInDock == true)
    }

    @Test func appStoreSyncsShowInDockWithPreferencesAndModel() throws {
        let suite = "fhcpem.dockstore.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let prefs = Preferences(defaults: defaults)
        let store = AppStore(preferences: prefs, widgetStore: nil, autoStartRefresh: false)
        defer { store.shutdown() }

        #expect(store.showInDock == true)
        #expect(store.model.showInDock == true)

        store.setShowInDock(false)
        #expect(store.showInDock == false)
        #expect(store.model.showInDock == false)
        #expect(prefs.showInDock == false)
    }

    @Test func throughputHistoryCapsAt36AndClearsOnSessionReset() {
        let model = ShellModel()
        for i in 1...45 {
            model.recordThroughput(downloadBps: Double(i * 1_000_000), uploadBps: Double(i * 250_000))
        }
        #expect(model.throughputHistory.count == 36)
        #expect(model.throughputHistory.first?.downloadBps == 10_000_000)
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
        let store = AppStore(preferences: prefs, widgetStore: nil, autoStartRefresh: false)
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

    @Test func overviewOTPExtractorDetectsCodesWithoutFalsePositives() {
        #expect(OverviewOTPExtractor.extractCode(from: "【示例】您的登录验证码为 482910，5分钟内有效。") == "482910")
        #expect(OverviewOTPExtractor.extractCode(from: "Your verification code is 739104. Do not share.") == "739104")
        #expect(OverviewOTPExtractor.extractCode(from: "8521 is your one-time code for Demo App.") == "8521")
        #expect(OverviewOTPExtractor.extractCode(from: "2026/10/09 套餐剩余 42 GB，详情请致电 10010。") == nil)
        #expect(OverviewOTPExtractor.extractCode(from: "Your device firmware RP0112 update completed.") == nil)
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
}
