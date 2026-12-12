import SwiftUI
import AppKit
import FHCPECore

// MARK: - SwiftUI Environment Key for Live Theme Reactivity

private struct FHCPEMThemeKey: EnvironmentKey {
    static let defaultValue: AppThemePreset = .chatGPTGlass
}

public extension EnvironmentValues {
    var fhcpemTheme: AppThemePreset {
        get { self[FHCPEMThemeKey.self] }
        set { self[FHCPEMThemeKey.self] = newValue }
    }
}

// MARK: - Calibrated Theme Palettes (iOS ChatGPT Liquid Glass + DESIGN.md Soft Pastel Utility + Manual Custom)

public struct LiquidThemePalette: Sendable {
    public struct Mode: Sendable {
        public let canvas: UInt32
        public let ambientPrimary: UInt32
        public let ambientPrimaryAlpha: CGFloat
        public let ambientSecondary: UInt32
        public let ambientSecondaryAlpha: CGFloat
        public let glassChrome: UInt32
        public let glassCapsule: UInt32
        public let card: UInt32
        public let cardProminent: UInt32
        public let cardHover: UInt32
        public let well: UInt32
        public let controlFill: UInt32
        public let controlHover: UInt32
        public let inputBackground: UInt32
        public let specularTop: UInt32
        public let specularTopAlpha: CGFloat
        public let specularBottom: UInt32
        public let specularBottomAlpha: CGFloat
        public let border: UInt32
        public let borderStrong: UInt32
        public let ink: UInt32
        public let inkSecondary: UInt32
        public let inkTertiary: UInt32
        public let signal: UInt32
        public let signalHover: UInt32
        public let signalInk: UInt32
        public let signalFill: UInt32
        public let signalFillAlpha: CGFloat
        public let signalBorder: UInt32
        public let signalForeground: UInt32
        public let wavelength: UInt32
        public let wavelengthHover: UInt32
        public let wavelengthInk: UInt32
        public let wavelengthFill: UInt32
        public let wavelengthFillAlpha: CGFloat
        public let wavelengthBorder: UInt32
        public let warning: UInt32
        public let danger: UInt32
    }

    public let light: Mode
    public let dark: Mode

    /// Preset 1: Sky Glass — inspired by latest iOS ChatGPT Liquid Glass
    /// Light: airy alabaster cloud + frosted specular glass capsules + vivid sky-azure primary pill (#0072D0).
    /// Dark: deep OLED obsidian (#060708) + tactile elevated charcoal bento tiles (#16181B) + luminous glass capsules + sky-azure (#14A3FF).
    public static let chatGPTGlass = LiquidThemePalette(
        light: Mode(
            canvas: 0xF5F6F8,
            ambientPrimary: 0xD6EEFF, ambientPrimaryAlpha: 0.34,
            ambientSecondary: 0xE2E7FB, ambientSecondaryAlpha: 0.22,
            glassChrome: 0xF8F9FB, glassCapsule: 0xFAFBFC,
            card: 0xECEEF2, cardProminent: 0xF8F9FB, cardHover: 0xE3E6EC,
            well: 0xE5E7EC, controlFill: 0xE8EAF0, controlHover: 0xDCDFE7,
            inputBackground: 0xFAFBFC,
            specularTop: 0xFCFDFF, specularTopAlpha: 0.96,
            specularBottom: 0x111317, specularBottomAlpha: 0.055,
            border: 0xD6DAE1, borderStrong: 0xB8BFC9,
            ink: 0x111317, inkSecondary: 0x5B616C, inkTertiary: 0x737985,
            signal: 0x0072D0, signalHover: 0x0060B3, signalInk: 0x0062B8,
            signalFill: 0xD2ECFF, signalFillAlpha: 0.65,
            signalBorder: 0x89C9F8, signalForeground: 0xF8FBFE,
            wavelength: 0x557CF2, wavelengthHover: 0x4369DE, wavelengthInk: 0x4569D6,
            wavelengthFill: 0xDEE6FE, wavelengthFillAlpha: 0.65, wavelengthBorder: 0xB1C2F7,
            warning: 0x9E6B24, danger: 0xB8464B
        ),
        dark: Mode(
            canvas: 0x060708,
            ambientPrimary: 0x0B385C, ambientPrimaryAlpha: 0.20,
            ambientSecondary: 0x1A254B, ambientSecondaryAlpha: 0.14,
            glassChrome: 0x111316, glassCapsule: 0x1B1D22,
            card: 0x16181B, cardProminent: 0x1C1E23, cardHover: 0x202228,
            well: 0x1E2026, controlFill: 0x21232A, controlHover: 0x2B2E36,
            inputBackground: 0x101215,
            specularTop: 0xE4EAF2, specularTopAlpha: 0.16,
            specularBottom: 0x000000, specularBottomAlpha: 0.44,
            border: 0x292C33, borderStrong: 0x404550,
            ink: 0xF2F3F5, inkSecondary: 0x9CA2AE, inkTertiary: 0x727884,
            signal: 0x14A3FF, signalHover: 0x33B0FF, signalInk: 0x3EB6FF,
            signalFill: 0x0E2B40, signalFillAlpha: 0.90,
            signalBorder: 0x225B85, signalForeground: 0x061018,
            wavelength: 0x6D93FF, wavelengthHover: 0x84A4FF, wavelengthInk: 0x82A2FF,
            wavelengthFill: 0x1B2542, wavelengthFillAlpha: 0.88, wavelengthBorder: 0x394D85,
            warning: 0xE0B46C, danger: 0xE07A7E
        )
    )

    /// Preset 2: Misty Blue (DESIGN.md OKLCH H = 248° Misty Periwinkle Slate + H = 286° Soft Lavender Mist)
    public static let mistBlue = LiquidThemePalette(
        light: Mode(
            canvas: 0xF3F7FB,
            ambientPrimary: 0xDCEAF8, ambientPrimaryAlpha: 0.36,
            ambientSecondary: 0xE3E3FA, ambientSecondaryAlpha: 0.24,
            glassChrome: 0xEAF1F8, glassCapsule: 0xEDF3FA,
            card: 0xEAF1F8, cardProminent: 0xF4F8FC, cardHover: 0xE1EAF3,
            well: 0xE2EAF3, controlFill: 0xE3ECF5, controlHover: 0xD6E2EE,
            inputBackground: 0xF8FBFE,
            specularTop: 0xF8FBFE, specularTopAlpha: 0.92,
            specularBottom: 0x1C2229, specularBottomAlpha: 0.05,
            border: 0xD2DDE7, borderStrong: 0xB5C3D1,
            ink: 0x1C2229, inkSecondary: 0x5A636C, inkTertiary: 0x6A727A,
            signal: 0x386894, signalHover: 0x2D5D88, signalInk: 0x2D5D88,
            signalFill: 0xCCE4FC, signalFillAlpha: 0.62,
            signalBorder: 0x9BC3E8, signalForeground: 0xF8FBFE,
            wavelength: 0x6B679C, wavelengthHover: 0x5B578C, wavelengthInk: 0x5E5A8F,
            wavelengthFill: 0xDFDFFC, wavelengthFillAlpha: 0.62, wavelengthBorder: 0xBFC0E8,
            warning: 0x8B5C22, danger: 0x994D51
        ),
        dark: Mode(
            canvas: 0x0E1216,
            ambientPrimary: 0x283C52, ambientPrimaryAlpha: 0.16,
            ambientSecondary: 0x312F4A, ambientSecondaryAlpha: 0.12,
            glassChrome: 0x151B21, glassCapsule: 0x1A2128,
            card: 0x161B21, cardProminent: 0x1A2027, cardHover: 0x1E252D,
            well: 0x1F262D, controlFill: 0x212932, controlHover: 0x2A3440,
            inputBackground: 0x11161C,
            specularTop: 0xD5E2F0, specularTopAlpha: 0.12,
            specularBottom: 0x06090C, specularBottomAlpha: 0.36,
            border: 0x2D353E, borderStrong: 0x44505C,
            ink: 0xE5EAEF, inkSecondary: 0xA3ACB5, inkTertiary: 0x7E868D,
            signal: 0x81B0DD, signalHover: 0x8EBDEA, signalInk: 0x8EC0EB,
            signalFill: 0x1C2D3D, signalFillAlpha: 0.88,
            signalBorder: 0x3B5F80, signalForeground: 0x0C1218,
            wavelength: 0xABA9DF, wavelengthHover: 0xBAB8EA, wavelengthInk: 0xB3B1E4,
            wavelengthFill: 0x2C2B3F, wavelengthFillAlpha: 0.86, wavelengthBorder: 0x4E4C73,
            warning: 0xD6AC77, danger: 0xD6898B
        )
    )

    /// Preset 3: Warm Oat (DESIGN.md OKLCH H = 66° Warm Oat Linen + H = 32° Soft Apricot Clay)
    public static let warmOat = LiquidThemePalette(
        light: Mode(
            canvas: 0xFBF6F1,
            ambientPrimary: 0xF5E5D5, ambientPrimaryAlpha: 0.34,
            ambientSecondary: 0xF8DDD4, ambientSecondaryAlpha: 0.22,
            glassChrome: 0xF6EDE5, glassCapsule: 0xF8F1EA,
            card: 0xF6EDE5, cardProminent: 0xFBF7F2, cardHover: 0xEFE4DA,
            well: 0xF0E5DB, controlFill: 0xEFE4DA, controlHover: 0xE5D7C9,
            inputBackground: 0xFDF9F6,
            specularTop: 0xFDF9F6, specularTopAlpha: 0.92,
            specularBottom: 0x261F18, specularBottomAlpha: 0.05,
            border: 0xE4D8CD, borderStrong: 0xCEBFB0,
            ink: 0x261F18, inkSecondary: 0x685F56, inkTertiary: 0x796F66,
            signal: 0x81582B, signalHover: 0x754C1F, signalInk: 0x754C1F,
            signalFill: 0xF6DCC3, signalFillAlpha: 0.62,
            signalBorder: 0xDEC0A1, signalForeground: 0xFDF9F6,
            wavelength: 0x96564A, wavelengthHover: 0x86493E, wavelengthInk: 0x8A4E42,
            wavelengthFill: 0xFCD8D0, wavelengthFillAlpha: 0.60, wavelengthBorder: 0xE2B8AE,
            warning: 0x8B5C22, danger: 0x994D51
        ),
        dark: Mode(
            canvas: 0x14100D,
            ambientPrimary: 0x43311F, ambientPrimaryAlpha: 0.16,
            ambientSecondary: 0x452A24, ambientSecondaryAlpha: 0.12,
            glassChrome: 0x1D1813, glassCapsule: 0x221C17,
            card: 0x1E1914, cardProminent: 0x231D18, cardHover: 0x28211B,
            well: 0x2A231C, controlFill: 0x2C251E, controlHover: 0x362E26,
            inputBackground: 0x18130F,
            specularTop: 0xEDE0D3, specularTopAlpha: 0.12,
            specularBottom: 0x0A0705, specularBottomAlpha: 0.38,
            border: 0x3A322A, borderStrong: 0x574B40,
            ink: 0xEEE8E3, inkSecondary: 0xB2A9A0, inkTertiary: 0x8A8178,
            signal: 0xD0A479, signalHover: 0xDDB185, signalInk: 0xD7AE85,
            signalFill: 0x382818, signalFillAlpha: 0.88,
            signalBorder: 0x664C32, signalForeground: 0x150F0A,
            wavelength: 0xD99B8E, wavelengthHover: 0xE5A99C, wavelengthInk: 0xDF9F92,
            wavelengthFill: 0x3D2621, wavelengthFillAlpha: 0.86, wavelengthBorder: 0x6A443C,
            warning: 0xD6AC77, danger: 0xD6898B
        )
    )

    /// Preset 4: Quiet Quartz (DESIGN.md OKLCH H = 240° Ultra-Low-Chroma Architectural Stone)
    public static let quietQuartz = LiquidThemePalette(
        light: Mode(
            canvas: 0xF5F7F9,
            ambientPrimary: 0xE5E9EE, ambientPrimaryAlpha: 0.34,
            ambientSecondary: 0xE3E8EC, ambientSecondaryAlpha: 0.22,
            glassChrome: 0xECF0F2, glassCapsule: 0xF0F3F5,
            card: 0xECF0F2, cardProminent: 0xF6F8FA, cardHover: 0xE3E8EB,
            well: 0xE4E8EB, controlFill: 0xE5E9EC, controlHover: 0xD9DFE3,
            inputBackground: 0xF8FAFC,
            specularTop: 0xF8FAFC, specularTopAlpha: 0.92,
            specularBottom: 0x1D2022, specularBottomAlpha: 0.05,
            border: 0xD7DBDF, borderStrong: 0xBBC2C7,
            ink: 0x1D2022, inkSecondary: 0x5E6266, inkTertiary: 0x6F7478,
            signal: 0x444F57, signalHover: 0x39444C, signalInk: 0x39444C,
            signalFill: 0xD8E1E8, signalFillAlpha: 0.65,
            signalBorder: 0xB3C0C9, signalForeground: 0xF8FAFC,
            wavelength: 0x586D75, wavelengthHover: 0x4B5F66, wavelengthInk: 0x4F636B,
            wavelengthFill: 0xDAE4E7, wavelengthFillAlpha: 0.65, wavelengthBorder: 0xB6C6CC,
            warning: 0x8B5C22, danger: 0x994D51
        ),
        dark: Mode(
            canvas: 0x0F1112,
            ambientPrimary: 0x2B3034, ambientPrimaryAlpha: 0.16,
            ambientSecondary: 0x242D30, ambientSecondaryAlpha: 0.12,
            glassChrome: 0x16191B, glassCapsule: 0x1B1E20,
            card: 0x171A1C, cardProminent: 0x1C1F22, cardHover: 0x202427,
            well: 0x212527, controlFill: 0x23272A, controlHover: 0x2C3135,
            inputBackground: 0x121416,
            specularTop: 0xE0E5E9, specularTopAlpha: 0.12,
            specularBottom: 0x060708, specularBottomAlpha: 0.38,
            border: 0x2F3337, borderStrong: 0x484E52,
            ink: 0xE7EAEC, inkSecondary: 0xA5AAAE, inkTertiary: 0x7E8387,
            signal: 0xB6BFC6, signalHover: 0xC3CCD3, signalInk: 0xC4CDD4,
            signalFill: 0x242B30, signalFillAlpha: 0.88,
            signalBorder: 0x4A565F, signalForeground: 0x0F1112,
            wavelength: 0x94A5AC, wavelengthHover: 0xA3B4BB, wavelengthInk: 0x9EB0B7,
            wavelengthFill: 0x252E32, wavelengthFillAlpha: 0.86, wavelengthBorder: 0x48585F,
            warning: 0xD6AC77, danger: 0xD6898B
        )
    )

    /// Builds a complete Light + Dark palette from user-tuned `CustomThemeColors`.
    public static func custom(_ colors: CustomThemeColors) -> LiquidThemePalette {
        func buildMode(_ c: CustomThemeModeColors, isDark: Bool) -> Mode {
            Mode(
                canvas: c.canvas,
                ambientPrimary: c.signalFill, ambientPrimaryAlpha: isDark ? 0.22 : 0.34,
                ambientSecondary: c.wavelength, ambientSecondaryAlpha: isDark ? 0.10 : 0.12,
                glassChrome: c.glassChrome,
                glassCapsule: c.glassChrome,
                card: c.card,
                cardProminent: isDark ? c.card : c.glassChrome,
                cardHover: c.well,
                well: c.well,
                controlFill: c.well,
                controlHover: c.border,
                inputBackground: isDark ? c.canvas : c.glassChrome,
                specularTop: isDark ? 0xE6ECF5 : 0xFCFDFF, specularTopAlpha: isDark ? 0.14 : 0.92,
                specularBottom: isDark ? 0x000000 : c.ink, specularBottomAlpha: isDark ? 0.42 : 0.055,
                border: c.border,
                borderStrong: c.borderStrong,
                ink: c.ink,
                inkSecondary: c.inkSecondary,
                inkTertiary: c.inkSecondary,
                signal: c.signal,
                signalHover: c.signal,
                signalInk: c.signal,
                signalFill: c.signalFill, signalFillAlpha: isDark ? 0.86 : 0.65,
                signalBorder: c.signal,
                signalForeground: c.signalForeground,
                wavelength: c.wavelength,
                wavelengthHover: c.wavelength,
                wavelengthInk: c.wavelength,
                wavelengthFill: c.wavelength, wavelengthFillAlpha: isDark ? 0.22 : 0.15,
                wavelengthBorder: c.wavelength,
                warning: c.warning,
                danger: c.danger
            )
        }
        return LiquidThemePalette(
            light: buildMode(colors.light, isDark: false),
            dark: buildMode(colors.dark, isDark: true)
        )
    }

    public static func palette(for preset: AppThemePreset, custom: CustomThemeColors = LiquidTokens.customColors) -> LiquidThemePalette {
        switch preset {
        case .chatGPTGlass: .chatGPTGlass
        case .mistBlue: .mistBlue
        case .warmOat: .warmOat
        case .quietQuartz: .quietQuartz
        case .custom: .custom(custom)
        }
    }

    /// Exports any preset into `CustomThemeColors` so Manual Mode can import from a built-in preset.
    public static func exportCustomColors(from preset: AppThemePreset) -> CustomThemeColors {
        let pal = palette(for: preset == .custom ? .chatGPTGlass : preset)
        func toCustom(_ m: Mode) -> CustomThemeModeColors {
            CustomThemeModeColors(
                canvas: m.canvas, card: m.card, glassChrome: m.glassChrome, well: m.well,
                border: m.border, borderStrong: m.borderStrong,
                ink: m.ink, inkSecondary: m.inkSecondary,
                signal: m.signal, signalForeground: m.signalForeground, signalFill: m.signalFill,
                wavelength: m.wavelength, warning: m.warning, danger: m.danger
            )
        }
        return CustomThemeColors(light: toCustom(pal.light), dark: toCustom(pal.dark))
    }
}

/// App-wide appearance preference (System, Light, or Dark) applied to `NSApp.appearance`.
public enum DesktopAppearance: String, CaseIterable, Identifiable, Sendable {
    case system, light, dark

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .system: L10n.t("跟随系统", "System")
        case .light: L10n.t("浅色", "Light")
        case .dark: L10n.t("深色", "Dark")
        }
    }

    @MainActor public static func applySaved() {
        let value = UserDefaults.standard.string(forKey: "desktopAppearance") ?? "system"
        (DesktopAppearance(rawValue: value) ?? .system).apply()
    }

    @MainActor public func apply() {
        switch self {
        case .system: NSApp.appearance = nil
        case .light: NSApp.appearance = NSAppearance(named: .aqua)
        case .dark: NSApp.appearance = NSAppearance(named: .darkAqua)
        }
    }
}

/// Live-switchable Liquid Glass & Soft Pastel design tokens supporting 4 presets + Manual Custom studio.
public enum LiquidTokens {
    @Observable fileprivate final class PaletteState {
        var preset: AppThemePreset = Preferences().themePreset
        var colors: CustomThemeColors = Preferences().customThemeColors
    }

    private nonisolated(unsafe) static let paletteState = PaletteState()

    /// Active theme preset (loaded from user defaults; mutated via `applyTheme(_:customColors:)`).
    public static var currentTheme: AppThemePreset {
        get { paletteState.preset }
        set { paletteState.preset = newValue }
    }
    /// Active manual custom colors (loaded from user defaults).
    public static var customColors: CustomThemeColors {
        get { paletteState.colors }
        set { paletteState.colors = newValue }
    }
    /// Monotonic revision bumped on every preset switch or manual color edit.
    public nonisolated(unsafe) static var themeRevision: Int = 0

    /// Applies a theme preset (and optional manual color table) immediately and notifies all views.
    @MainActor public static func applyTheme(_ preset: AppThemePreset, customColors: CustomThemeColors? = nil) {
        currentTheme = preset
        if let customColors {
            self.customColors = customColors
        }
        themeRevision &+= 1
        NotificationCenter.default.post(name: .appThemePresetDidChange, object: preset)
    }

    // MARK: Hex & SwiftUI Color Bridge (for Manual Color Studio ColorPickers)

    public static func color(fromHex rgb: UInt32, alpha: CGFloat = 1.0) -> Color {
        Color(nsColor: hex(rgb, alpha: alpha))
    }

    public static func hex(from color: Color) -> UInt32 {
        let ns = NSColor(color).usingColorSpace(.sRGB) ?? NSColor(color)
        let r = UInt32(max(0, min(255, Int(round(ns.redComponent * 255)))))
        let g = UInt32(max(0, min(255, Int(round(ns.greenComponent * 255)))))
        let b = UInt32(max(0, min(255, Int(round(ns.blueComponent * 255)))))
        return (r << 16) | (g << 8) | b
    }

    public static func hexString(_ rgb: UInt32) -> String {
        String(format: "#%06X", rgb & 0xFFFFFF)
    }

    private static func hex(_ rgb: UInt32, alpha: CGFloat = 1.0) -> NSColor {
        let r = CGFloat((rgb >> 16) & 0xFF) / 255.0
        let g = CGFloat((rgb >> 8) & 0xFF) / 255.0
        let b = CGFloat(rgb & 0xFF) / 255.0
        return NSColor(srgbRed: r, green: g, blue: b, alpha: alpha)
    }

    private static func dynamic(light: NSColor, dark: NSColor) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
        })
    }

    private static func themed(_ resolve: @escaping @Sendable (LiquidThemePalette.Mode) -> (UInt32, CGFloat)) -> Color {
        let pal = LiquidThemePalette.palette(for: currentTheme, custom: customColors)
        let l = resolve(pal.light)
        let d = resolve(pal.dark)
        return dynamic(light: hex(l.0, alpha: l.1), dark: hex(d.0, alpha: d.1))
    }

    /// Preview swatch colors for a given preset (regardless of which preset is currently active).
    public static func swatchColors(for preset: AppThemePreset, custom: CustomThemeColors = LiquidTokens.customColors) -> (canvas: Color, pastel: Color, solid: Color, analog: Color) {
        let pal = LiquidThemePalette.palette(for: preset, custom: custom)
        return (
            canvas: dynamic(light: hex(pal.light.canvas), dark: hex(pal.dark.canvas)),
            pastel: dynamic(light: hex(pal.light.signalFill), dark: hex(pal.dark.signalFill)),
            solid: dynamic(light: hex(pal.light.signal), dark: hex(pal.dark.signal)),
            analog: dynamic(light: hex(pal.light.wavelength), dark: hex(pal.dark.wavelength))
        )
    }

    // MARK: 90% Tinted Neutrals — Atmospheric Canvas & Surfaces

    public static var canvas: Color { themed { ($0.canvas, 0.96) } }
    public static var canvasOpaque: Color { themed { ($0.canvas, 1.0) } }
    public static var ambientTeal: Color { themed { ($0.ambientPrimary, $0.ambientPrimaryAlpha) } }
    public static var ambientSapphire: Color { themed { ($0.ambientSecondary, $0.ambientSecondaryAlpha) } }

    // MARK: Liquid Glass & Tinted Surfaces

    public static var glassChrome: Color { themed { ($0.glassChrome, 0.90) } }
    public static var glassCapsule: Color { themed { ($0.glassCapsule, 0.90) } }
    public static var card: Color { themed { ($0.card, 0.94) } }
    public static var cardProminent: Color { themed { ($0.cardProminent, 0.98) } }
    public static var cardHover: Color { themed { ($0.cardHover, 0.96) } }
    public static var well: Color { themed { ($0.well, 0.76) } }
    public static var controlFill: Color { themed { ($0.controlFill, 0.92) } }
    public static var controlHover: Color { themed { ($0.controlHover, 0.96) } }
    public static var inputBackground: Color { themed { ($0.inputBackground, 0.96) } }

    // MARK: Specular Rims, Subtle Borders & Soft Elevation

    public static var specularTop: Color { themed { ($0.specularTop, $0.specularTopAlpha) } }
    public static var specularBottom: Color { themed { ($0.specularBottom, $0.specularBottomAlpha) } }
    public static var border: Color { themed { ($0.border, 0.92) } }
    public static var borderStrong: Color { themed { ($0.borderStrong, 0.94) } }
    public static var focusRing: Color { themed { ($0.signal, 0.28) } }
    public static var shadow: Color { themed { ($0.specularBottom, $0.specularBottomAlpha) } }
    public static var floatingShadow: Color {
        let pal = LiquidThemePalette.palette(for: currentTheme, custom: customColors)
        return dynamic(light: hex(pal.light.specularBottom, alpha: 0.09), dark: hex(pal.dark.specularBottom, alpha: 0.52))
    }

    // MARK: Typography Inks

    public static var ink: Color { themed { ($0.ink, 1.0) } }
    public static var inkSecondary: Color { themed { ($0.inkSecondary, 1.0) } }
    public static var inkTertiary: Color { themed { ($0.inkTertiary, 1.0) } }

    // MARK: Primary Accent (Solid CTA & Pastel Selection)

    public static var signal: Color { themed { ($0.signal, 1.0) } }
    public static var signalHover: Color { themed { ($0.signalHover, 1.0) } }
    public static var signalInk: Color { themed { ($0.signalInk, 1.0) } }
    public static var signalFill: Color { themed { ($0.signalFill, $0.signalFillAlpha) } }
    public static var signalBorder: Color { themed { ($0.signalBorder, 0.80) } }
    public static var signalForeground: Color { themed { ($0.signalForeground, 1.0) } }

    // MARK: Analogous Secondary Channel

    public static var wavelength: Color { themed { ($0.wavelength, 1.0) } }
    public static var wavelengthHover: Color { themed { ($0.wavelengthHover, 1.0) } }
    public static var wavelengthInk: Color { themed { ($0.wavelengthInk, 1.0) } }
    public static var wavelengthFill: Color { themed { ($0.wavelengthFill, $0.wavelengthFillAlpha) } }
    public static var wavelengthBorder: Color { themed { ($0.wavelengthBorder, 0.78) } }

    // MARK: Positive / Healthy Status (Restrained — Zero Dark/Forest Green!)

    public static var jadeInk: Color { themed { ($0.signalInk, 1.0) } }
    public static var jadeFill: Color { themed { ($0.signalFill, 0.52) } }
    public static var jadeBorder: Color { themed { ($0.signalBorder, 0.72) } }

    /// Restrained airy pastel mint-sage reserved strictly for tiny 5–6pt live status dots.
    public static var statusPositiveDot: Color {
        dynamic(light: hex(0x6BA887), dark: hex(0x7DBB9A))
    }

    // MARK: Semantic Warning & Danger (Customizable in Manual Mode)

    public static var ochreInk: Color { themed { ($0.warning, 1.0) } }
    public static var ochreFill: Color {
        let pal = LiquidThemePalette.palette(for: currentTheme, custom: customColors)
        return dynamic(light: hex(pal.light.warning, alpha: 0.14), dark: hex(pal.dark.warning, alpha: 0.16))
    }
    public static var ochreBorder: Color {
        let pal = LiquidThemePalette.palette(for: currentTheme, custom: customColors)
        return dynamic(light: hex(pal.light.warning, alpha: 0.34), dark: hex(pal.dark.warning, alpha: 0.34))
    }

    public static var vermilion: Color { themed { ($0.danger, 1.0) } }
    public static var vermilionHover: Color { themed { ($0.danger, 0.88) } }
    public static var vermilionInk: Color { themed { ($0.danger, 1.0) } }
    public static var vermilionFill: Color {
        let pal = LiquidThemePalette.palette(for: currentTheme, custom: customColors)
        return dynamic(light: hex(pal.light.danger, alpha: 0.13), dark: hex(pal.dark.danger, alpha: 0.18))
    }
    public static var vermilionBorder: Color {
        let pal = LiquidThemePalette.palette(for: currentTheme, custom: customColors)
        return dynamic(light: hex(pal.light.danger, alpha: 0.34), dark: hex(pal.dark.danger, alpha: 0.36))
    }

    // MARK: Concentric Corner Radius Scale

    public enum Radius {
        public static let window: CGFloat = 18
        public static let sidebar: CGFloat = 14
        public static let card: CGFloat = 12
        public static let insetCard: CGFloat = 8
        public static let control: CGFloat = 8
        public static let chip: CGFloat = 6
        public static let capsule: CGFloat = 999
    }
}
