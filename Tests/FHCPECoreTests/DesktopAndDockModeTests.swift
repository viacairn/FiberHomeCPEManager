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
}
