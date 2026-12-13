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
    /// Unified crisp luminous cards across all modules (matching the Home carrier ribbon)
    /// over a soft alabaster canvas (Light) or deep obsidian backdrop (Dark).
    public static let chatGPTGlass = LiquidThemePalette(
        light: Mode(
            canvas: 0xEFF2F6,
            ambientPrimary: 0xD6EEFF, ambientPrimaryAlpha: 0.30,
            ambientSecondary: 0xE2E7FB, ambientSecondaryAlpha: 0.18,
            glassChrome: 0xEFF2F6, glassCapsule: 0xFAFBFD,
            card: 0xFAFBFD, cardProminent: 0xFAFBFD, cardHover: 0xF0F3F8,
            well: 0xE6EAF0, controlFill: 0xE5E9F0, controlHover: 0xDAE0EA,
            inputBackground: 0xEFF2F6,
            specularTop: 0xFFFFFF, specularTopAlpha: 0.96,
            specularBottom: 0x111419, specularBottomAlpha: 0.045,
            border: 0xDCE1E8, borderStrong: 0xBCC4D0,
            ink: 0x111419, inkSecondary: 0x525A66, inkTertiary: 0x6B7482,
            signal: 0x0072D0, signalHover: 0x0060B3, signalInk: 0x0062B8,
            signalFill: 0xD8EEFF, signalFillAlpha: 0.72,
            signalBorder: 0x89C9F8, signalForeground: 0xF8FBFE,
            wavelength: 0x557CF2, wavelengthHover: 0x4369DE, wavelengthInk: 0x4569D6,
            wavelengthFill: 0xE4EAFF, wavelengthFillAlpha: 0.72, wavelengthBorder: 0xB1C2F7,
            warning: 0x9E6B24, danger: 0xB8464B
        ),
        dark: Mode(
            canvas: 0x090B0E,
            ambientPrimary: 0x0B385C, ambientPrimaryAlpha: 0.18,
            ambientSecondary: 0x1A254B, ambientSecondaryAlpha: 0.12,
            glassChrome: 0x090B0E, glassCapsule: 0x1A1D22,
            card: 0x1A1D22, cardProminent: 0x1A1D22, cardHover: 0x22262D,
            well: 0x22262E, controlFill: 0x262B34, controlHover: 0x303641,
            inputBackground: 0x0E1115,
            specularTop: 0xE4EAF2, specularTopAlpha: 0.14,
            specularBottom: 0x000000, specularBottomAlpha: 0.44,
            border: 0x2C303A, borderStrong: 0x434956,
            ink: 0xF3F5F8, inkSecondary: 0xA2AAB6, inkTertiary: 0x7E8693,
            signal: 0x18A4FF, signalHover: 0x38B3FF, signalInk: 0x42B8FF,
            signalFill: 0x102E45, signalFillAlpha: 0.90,
            signalBorder: 0x24608C, signalForeground: 0x061018,
            wavelength: 0x6F93FF, wavelengthHover: 0x85A5FF, wavelengthInk: 0x84A4FF,
            wavelengthFill: 0x1D2847, wavelengthFillAlpha: 0.88, wavelengthBorder: 0x3B508A,
            warning: 0xE0B46C, danger: 0xE07A7E
        )
    )

    /// Preset 2: Misty Blue (Unified luminous slate-tinted cards)
    public static let mistBlue = LiquidThemePalette(
        light: Mode(
            canvas: 0xEAF0F6,
            ambientPrimary: 0xDCEAF8, ambientPrimaryAlpha: 0.30,
            ambientSecondary: 0xE3E3FA, ambientSecondaryAlpha: 0.18,
            glassChrome: 0xEAF0F6, glassCapsule: 0xF7FAFD,
            card: 0xF7FAFD, cardProminent: 0xF7FAFD, cardHover: 0xEDF3F9,
            well: 0xE2EAF3, controlFill: 0xE1EAF3, controlHover: 0xD5E1ED,
            inputBackground: 0xEAF0F6,
            specularTop: 0xFFFFFF, specularTopAlpha: 0.92,
            specularBottom: 0x182028, specularBottomAlpha: 0.045,
            border: 0xD3DFEB, borderStrong: 0xB4C4D4,
            ink: 0x182028, inkSecondary: 0x505B67, inkTertiary: 0x67727F,
            signal: 0x386894, signalHover: 0x2D5D88, signalInk: 0x2D5D88,
            signalFill: 0xD4E8FC, signalFillAlpha: 0.68,
            signalBorder: 0x9BC3E8, signalForeground: 0xF8FBFE,
            wavelength: 0x6B679C, wavelengthHover: 0x5B578C, wavelengthInk: 0x5E5A8F,
            wavelengthFill: 0xE4E4FD, wavelengthFillAlpha: 0.68, wavelengthBorder: 0xBFC0E8,
            warning: 0x8B5C22, danger: 0x994D51
        ),
        dark: Mode(
            canvas: 0x0C1015,
            ambientPrimary: 0x283C52, ambientPrimaryAlpha: 0.16,
            ambientSecondary: 0x312F4A, ambientSecondaryAlpha: 0.12,
            glassChrome: 0x0C1015, glassCapsule: 0x1A2129,
            card: 0x1A2129, cardProminent: 0x1A2129, cardHover: 0x212A34,
            well: 0x222B35, controlFill: 0x242E39, controlHover: 0x2E3A47,
            inputBackground: 0x10151C,
            specularTop: 0xD5E2F0, specularTopAlpha: 0.12,
            specularBottom: 0x06090C, specularBottomAlpha: 0.36,
            border: 0x2E3843, borderStrong: 0x455362,
            ink: 0xEAF0F6, inkSecondary: 0xA4B0BC, inkTertiary: 0x808D9A,
            signal: 0x81B0DD, signalHover: 0x8EBDEA, signalInk: 0x8EC0EB,
            signalFill: 0x1E3042, signalFillAlpha: 0.88,
            signalBorder: 0x3B5F80, signalForeground: 0x0C1218,
            wavelength: 0xABA9DF, wavelengthHover: 0xBAB8EA, wavelengthInk: 0xB3B1E4,
            wavelengthFill: 0x2C2B3F, wavelengthFillAlpha: 0.86, wavelengthBorder: 0x4E4C73,
            warning: 0xD6AC77, danger: 0xD6898B
        )
    )

    /// Preset 3: Warm Oat (Unified warm paper cards)
    public static let warmOat = LiquidThemePalette(
        light: Mode(
            canvas: 0xF3ECE4,
            ambientPrimary: 0xF5E5D5, ambientPrimaryAlpha: 0.28,
            ambientSecondary: 0xF8DDD4, ambientSecondaryAlpha: 0.18,
            glassChrome: 0xF3ECE4, glassCapsule: 0xFCF9F5,
            card: 0xFCF9F5, cardProminent: 0xFCF9F5, cardHover: 0xF3ECE3,
            well: 0xEBE1D6, controlFill: 0xEAE0D5, controlHover: 0xE0D3C5,
            inputBackground: 0xF3ECE4,
            specularTop: 0xFFFDFB, specularTopAlpha: 0.92,
            specularBottom: 0x241D16, specularBottomAlpha: 0.045,
            border: 0xE2D7CB, borderStrong: 0xCBBDAE,
            ink: 0x241D16, inkSecondary: 0x5E544B, inkTertiary: 0x74695F,
            signal: 0x81582B, signalHover: 0x754C1F, signalInk: 0x754C1F,
            signalFill: 0xF6DFC7, signalFillAlpha: 0.68,
            signalBorder: 0xDEC0A1, signalForeground: 0xFDF9F6,
            wavelength: 0x96564A, wavelengthHover: 0x86493E, wavelengthInk: 0x8A4E42,
            wavelengthFill: 0xFCDBD4, wavelengthFillAlpha: 0.66, wavelengthBorder: 0xE2B8AE,
            warning: 0x8B5C22, danger: 0x994D51
        ),
        dark: Mode(
            canvas: 0x120E0B,
            ambientPrimary: 0x43311F, ambientPrimaryAlpha: 0.16,
            ambientSecondary: 0x452A24, ambientSecondaryAlpha: 0.12,
            glassChrome: 0x120E0B, glassCapsule: 0x231D18,
            card: 0x231D18, cardProminent: 0x231D18, cardHover: 0x2B241E,
            well: 0x2D261F, controlFill: 0x302922, controlHover: 0x3B322A,
            inputBackground: 0x17120E,
            specularTop: 0xEDE0D3, specularTopAlpha: 0.12,
            specularBottom: 0x0A0705, specularBottomAlpha: 0.38,
            border: 0x3D342C, borderStrong: 0x5A4E42,
            ink: 0xF1EBE5, inkSecondary: 0xB5ABA2, inkTertiary: 0x8F857B,
            signal: 0xD0A479, signalHover: 0xDDB185, signalInk: 0xD7AE85,
            signalFill: 0x382818, signalFillAlpha: 0.88,
            signalBorder: 0x664C32, signalForeground: 0x150F0A,
            wavelength: 0xD99B8E, wavelengthHover: 0xE5A99C, wavelengthInk: 0xDF9F92,
            wavelengthFill: 0x3D2621, wavelengthFillAlpha: 0.86, wavelengthBorder: 0x6A443C,
            warning: 0xD6AC77, danger: 0xD6898B
        )
    )

    /// Preset 4: Quiet Quartz (Unified crisp architectural stone cards)
    public static let quietQuartz = LiquidThemePalette(
        light: Mode(
            canvas: 0xECEFF2,
            ambientPrimary: 0xE5E9EE, ambientPrimaryAlpha: 0.28,
            ambientSecondary: 0xE3E8EC, ambientSecondaryAlpha: 0.18,
            glassChrome: 0xECEFF2, glassCapsule: 0xF9FAFB,
            card: 0xF9FAFB, cardProminent: 0xF9FAFB, cardHover: 0xEFF2F5,
            well: 0xE4E8EC, controlFill: 0xE3E7EA, controlHover: 0xD7DDE1,
            inputBackground: 0xECEFF2,
            specularTop: 0xFFFFFF, specularTopAlpha: 0.92,
            specularBottom: 0x1B1F22, specularBottomAlpha: 0.045,
            border: 0xD8DDE2, borderStrong: 0xBCC3CA,
            ink: 0x1B1F22, inkSecondary: 0x565C61, inkTertiary: 0x6D747A,
            signal: 0x444F57, signalHover: 0x39444C, signalInk: 0x39444C,
            signalFill: 0xDCE4EA, signalFillAlpha: 0.70,
            signalBorder: 0xB3C0C9, signalForeground: 0xF8FAFC,
            wavelength: 0x586D75, wavelengthHover: 0x4B5F66, wavelengthInk: 0x4F636B,
            wavelengthFill: 0xDFE8EB, wavelengthFillAlpha: 0.70, wavelengthBorder: 0xB6C6CC,
            warning: 0x8B5C22, danger: 0x994D51
        ),
        dark: Mode(
            canvas: 0x0D0F11,
            ambientPrimary: 0x2B3034, ambientPrimaryAlpha: 0.16,
            ambientSecondary: 0x242D30, ambientSecondaryAlpha: 0.12,
            glassChrome: 0x0D0F11, glassCapsule: 0x1C1F22,
            card: 0x1C1F22, cardProminent: 0x1C1F22, cardHover: 0x23272B,
            well: 0x24282C, controlFill: 0x272C30, controlHover: 0x31373C,
            inputBackground: 0x111416,
            specularTop: 0xE0E5E9, specularTopAlpha: 0.12,
            specularBottom: 0x060708, specularBottomAlpha: 0.38,
            border: 0x303539, borderStrong: 0x4A5056,
            ink: 0xECEFF1, inkSecondary: 0xA6ACB1, inkTertiary: 0x82898F,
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
                ambientPrimary: c.signalFill, ambientPrimaryAlpha: isDark ? 0.20 : 0.30,
                ambientSecondary: c.wavelength, ambientSecondaryAlpha: isDark ? 0.10 : 0.12,
                glassChrome: c.glassChrome,
                glassCapsule: c.card,
                card: c.card,
                cardProminent: c.card,
                cardHover: c.well,
                well: c.well,
                controlFill: c.well,
                controlHover: c.border,
                inputBackground: isDark ? c.canvas : c.glassChrome,
                specularTop: isDark ? 0xE6ECF5 : 0xFFFFFF, specularTopAlpha: isDark ? 0.14 : 0.92,
                specularBottom: isDark ? 0x000000 : c.ink, specularBottomAlpha: isDark ? 0.42 : 0.045,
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
    fileprivate struct ResolvedColors {
        let canvas: Color
        let canvasOpaque: Color
        let ambientTeal: Color
        let ambientSapphire: Color
        let glassChrome: Color
        let glassCapsule: Color
        let card: Color
        let cardProminent: Color
        let cardHover: Color
        let well: Color
        let controlFill: Color
        let controlHover: Color
        let inputBackground: Color
        let specularTop: Color
        let specularBottom: Color
        let border: Color
        let borderStrong: Color
        let focusRing: Color
        let shadow: Color
        let floatingShadow: Color
        let ink: Color
        let inkSecondary: Color
        let inkTertiary: Color
        let signal: Color
        let signalHover: Color
        let signalInk: Color
        let signalFill: Color
        let signalBorder: Color
        let signalForeground: Color
        let wavelength: Color
        let wavelengthHover: Color
        let wavelengthInk: Color
        let wavelengthFill: Color
        let wavelengthBorder: Color
        let jadeInk: Color
        let jadeFill: Color
        let jadeBorder: Color
        let ochreInk: Color
        let ochreFill: Color
        let ochreBorder: Color
        let vermilion: Color
        let vermilionHover: Color
        let vermilionInk: Color
        let vermilionFill: Color
        let vermilionBorder: Color

        init(preset: AppThemePreset, custom: CustomThemeColors) {
            let pal = LiquidThemePalette.palette(for: preset, custom: custom)
            let l = pal.light
            let d = pal.dark
            func pair(_ lf: (UInt32, CGFloat), _ df: (UInt32, CGFloat)) -> Color {
                LiquidTokens.dynamic(light: LiquidTokens.hex(lf.0, alpha: lf.1),
                                     dark: LiquidTokens.hex(df.0, alpha: df.1))
            }
            func solid(_ lHex: UInt32, _ dHex: UInt32, alpha: CGFloat = 1.0) -> Color {
                pair((lHex, alpha), (dHex, alpha))
            }
            canvas = solid(l.canvas, d.canvas, alpha: 1.0)
            canvasOpaque = solid(l.canvas, d.canvas, alpha: 1.0)
            ambientTeal = pair((l.ambientPrimary, l.ambientPrimaryAlpha), (d.ambientPrimary, d.ambientPrimaryAlpha))
            ambientSapphire = pair((l.ambientSecondary, l.ambientSecondaryAlpha), (d.ambientSecondary, d.ambientSecondaryAlpha))
            glassChrome = solid(l.glassChrome, d.glassChrome, alpha: 1.0)
            glassCapsule = solid(l.glassCapsule, d.glassCapsule, alpha: 1.0)
            card = solid(l.card, d.card, alpha: 1.0)
            cardProminent = solid(l.cardProminent, d.cardProminent, alpha: 1.0)
            cardHover = solid(l.cardHover, d.cardHover, alpha: 0.96)
            well = solid(l.well, d.well, alpha: 0.76)
            controlFill = solid(l.controlFill, d.controlFill, alpha: 0.92)
            controlHover = solid(l.controlHover, d.controlHover, alpha: 0.96)
            inputBackground = solid(l.inputBackground, d.inputBackground, alpha: 0.96)
            specularTop = pair((l.specularTop, l.specularTopAlpha), (d.specularTop, d.specularTopAlpha))
            specularBottom = pair((l.specularBottom, l.specularBottomAlpha), (d.specularBottom, d.specularBottomAlpha))
            border = solid(l.border, d.border, alpha: 0.92)
            borderStrong = solid(l.borderStrong, d.borderStrong, alpha: 0.94)
            focusRing = solid(l.signal, d.signal, alpha: 0.28)
            shadow = pair((l.specularBottom, l.specularBottomAlpha), (d.specularBottom, d.specularBottomAlpha))
            floatingShadow = pair((l.specularBottom, 0.09), (d.specularBottom, 0.52))
            ink = solid(l.ink, d.ink)
            inkSecondary = solid(l.inkSecondary, d.inkSecondary)
            inkTertiary = solid(l.inkTertiary, d.inkTertiary)
            signal = solid(l.signal, d.signal)
            signalHover = solid(l.signalHover, d.signalHover)
            signalInk = solid(l.signalInk, d.signalInk)
            signalFill = pair((l.signalFill, l.signalFillAlpha), (d.signalFill, d.signalFillAlpha))
            signalBorder = solid(l.signalBorder, d.signalBorder, alpha: 0.80)
            signalForeground = solid(l.signalForeground, d.signalForeground)
            wavelength = solid(l.wavelength, d.wavelength)
            wavelengthHover = solid(l.wavelengthHover, d.wavelengthHover)
            wavelengthInk = solid(l.wavelengthInk, d.wavelengthInk)
            wavelengthFill = pair((l.wavelengthFill, l.wavelengthFillAlpha), (d.wavelengthFill, d.wavelengthFillAlpha))
            wavelengthBorder = solid(l.wavelengthBorder, d.wavelengthBorder, alpha: 0.78)
            jadeInk = solid(l.signalInk, d.signalInk)
            jadeFill = solid(l.signalFill, d.signalFill, alpha: 0.52)
            jadeBorder = solid(l.signalBorder, d.signalBorder, alpha: 0.72)
            ochreInk = solid(l.warning, d.warning)
            ochreFill = pair((l.warning, 0.14), (d.warning, 0.16))
            ochreBorder = pair((l.warning, 0.34), (d.warning, 0.34))
            vermilion = solid(l.danger, d.danger)
            vermilionHover = solid(l.danger, d.danger, alpha: 0.88)
            vermilionInk = solid(l.danger, d.danger)
            vermilionFill = pair((l.danger, 0.13), (d.danger, 0.18))
            vermilionBorder = pair((l.danger, 0.34), (d.danger, 0.36))
        }
    }

    @Observable fileprivate final class PaletteState {
        var preset: AppThemePreset
        var colors: CustomThemeColors
        var resolved: ResolvedColors

        init() {
            let prefs = Preferences()
            let initialPreset = prefs.themePreset
            let initialColors = prefs.customThemeColors
            self.preset = initialPreset
            self.colors = initialColors
            self.resolved = ResolvedColors(preset: initialPreset, custom: initialColors)
        }

        func update(preset newPreset: AppThemePreset, colors newColors: CustomThemeColors) -> Bool {
            guard preset != newPreset || colors != newColors else { return false }
            preset = newPreset
            colors = newColors
            resolved = ResolvedColors(preset: newPreset, custom: newColors)
            return true
        }
    }

    private nonisolated(unsafe) static let paletteState = PaletteState()
    private static let cachedStatusPositiveDot: Color = dynamic(light: hex(0x6BA887), dark: hex(0x7DBB9A))
    private static let cachedTrafficDownload: Color = dynamic(light: hex(0x0072D0), dark: hex(0x22A6FF))
    private static let cachedTrafficUpload: Color = dynamic(light: hex(0xDF6E21), dark: hex(0xF59E0B))

    /// Active theme preset (loaded from user defaults; mutated via `applyTheme(_:customColors:)`).
    public static var currentTheme: AppThemePreset {
        get { paletteState.preset }
        set { _ = paletteState.update(preset: newValue, colors: paletteState.colors) }
    }
    /// Active manual custom colors (loaded from user defaults).
    public static var customColors: CustomThemeColors {
        get { paletteState.colors }
        set { _ = paletteState.update(preset: paletteState.preset, colors: newValue) }
    }
    /// Monotonic revision bumped on every preset switch or manual color edit.
    public nonisolated(unsafe) static var themeRevision: Int = 0

    /// Applies a theme preset (and optional manual color table) immediately and notifies all views.
    @MainActor public static func applyTheme(_ preset: AppThemePreset, customColors: CustomThemeColors? = nil) {
        let nextColors = customColors ?? paletteState.colors
        guard paletteState.update(preset: preset, colors: nextColors) else { return }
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

    public struct PresetSwatchColors: Sendable {
        public let canvas: Color
        public let card: Color
        public let pastel: Color
        public let solid: Color
        public let analog: Color
        public let ink: Color
    }

    private static let cachedBuiltInSwatches: [AppThemePreset: PresetSwatchColors] = {
        var map: [AppThemePreset: PresetSwatchColors] = [:]
        for preset in AppThemePreset.builtInCases {
            let pal = LiquidThemePalette.palette(for: preset)
            map[preset] = PresetSwatchColors(
                canvas: dynamic(light: hex(pal.light.canvas), dark: hex(pal.dark.canvas)),
                card: dynamic(light: hex(pal.light.card), dark: hex(pal.dark.card)),
                pastel: dynamic(light: hex(pal.light.signalFill), dark: hex(pal.dark.signalFill)),
                solid: dynamic(light: hex(pal.light.signal), dark: hex(pal.dark.signal)),
                analog: dynamic(light: hex(pal.light.wavelength), dark: hex(pal.dark.wavelength)),
                ink: dynamic(light: hex(pal.light.ink), dark: hex(pal.dark.ink))
            )
        }
        return map
    }()

    /// Cached preview swatch colors for a given preset (zero per-frame allocations for built-in presets).
    public static func presetSwatches(for preset: AppThemePreset, custom: CustomThemeColors = LiquidTokens.customColors) -> PresetSwatchColors {
        if preset != .custom, let cached = cachedBuiltInSwatches[preset] {
            return cached
        }
        let pal = LiquidThemePalette.palette(for: preset, custom: custom)
        return PresetSwatchColors(
            canvas: dynamic(light: hex(pal.light.canvas), dark: hex(pal.dark.canvas)),
            card: dynamic(light: hex(pal.light.card), dark: hex(pal.dark.card)),
            pastel: dynamic(light: hex(pal.light.signalFill), dark: hex(pal.dark.signalFill)),
            solid: dynamic(light: hex(pal.light.signal), dark: hex(pal.dark.signal)),
            analog: dynamic(light: hex(pal.light.wavelength), dark: hex(pal.dark.wavelength)),
            ink: dynamic(light: hex(pal.light.ink), dark: hex(pal.dark.ink))
        )
    }

    /// Preview swatch colors for a given preset (regardless of which preset is currently active).
    public static func swatchColors(for preset: AppThemePreset, custom: CustomThemeColors = LiquidTokens.customColors) -> (canvas: Color, pastel: Color, solid: Color, analog: Color) {
        let s = presetSwatches(for: preset, custom: custom)
        return (canvas: s.canvas, pastel: s.pastel, solid: s.solid, analog: s.analog)
    }

    // MARK: 90% Tinted Neutrals — Atmospheric Canvas & Surfaces

    public static var canvas: Color { paletteState.resolved.canvas }
    public static var canvasOpaque: Color { paletteState.resolved.canvasOpaque }
    public static var ambientTeal: Color { paletteState.resolved.ambientTeal }
    public static var ambientSapphire: Color { paletteState.resolved.ambientSapphire }

    // MARK: Liquid Glass & Tinted Surfaces

    public static var glassChrome: Color { paletteState.resolved.glassChrome }
    public static var glassCapsule: Color { paletteState.resolved.glassCapsule }
    public static var card: Color { paletteState.resolved.card }
    public static var cardProminent: Color { paletteState.resolved.cardProminent }
    public static var cardHover: Color { paletteState.resolved.cardHover }
    public static var well: Color { paletteState.resolved.well }
    public static var controlFill: Color { paletteState.resolved.controlFill }
    public static var controlHover: Color { paletteState.resolved.controlHover }
    public static var inputBackground: Color { paletteState.resolved.inputBackground }

    // MARK: Specular Rims, Subtle Borders & Soft Elevation

    public static var specularTop: Color { paletteState.resolved.specularTop }
    public static var specularBottom: Color { paletteState.resolved.specularBottom }
    public static var border: Color { paletteState.resolved.border }
    public static var borderStrong: Color { paletteState.resolved.borderStrong }
    public static var focusRing: Color { paletteState.resolved.focusRing }
    public static var shadow: Color { paletteState.resolved.shadow }
    public static var floatingShadow: Color { paletteState.resolved.floatingShadow }

    // MARK: Typography Inks

    public static var ink: Color { paletteState.resolved.ink }
    public static var inkSecondary: Color { paletteState.resolved.inkSecondary }
    public static var inkTertiary: Color { paletteState.resolved.inkTertiary }

    // MARK: Primary Accent (Solid CTA & Pastel Selection)

    public static var signal: Color { paletteState.resolved.signal }
    public static var signalHover: Color { paletteState.resolved.signalHover }
    public static var signalInk: Color { paletteState.resolved.signalInk }
    public static var signalFill: Color { paletteState.resolved.signalFill }
    public static var signalBorder: Color { paletteState.resolved.signalBorder }
    public static var signalForeground: Color { paletteState.resolved.signalForeground }

    // MARK: Analogous Secondary Channel

    public static var wavelength: Color { paletteState.resolved.wavelength }
    public static var wavelengthHover: Color { paletteState.resolved.wavelengthHover }
    public static var wavelengthInk: Color { paletteState.resolved.wavelengthInk }
    public static var wavelengthFill: Color { paletteState.resolved.wavelengthFill }
    public static var wavelengthBorder: Color { paletteState.resolved.wavelengthBorder }

    // MARK: Positive / Healthy Status (Restrained — Zero Dark/Forest Green!)

    public static var jadeInk: Color { paletteState.resolved.jadeInk }
    public static var jadeFill: Color { paletteState.resolved.jadeFill }
    public static var jadeBorder: Color { paletteState.resolved.jadeBorder }

    /// Restrained airy pastel mint-sage reserved strictly for tiny 5–6pt live status dots.
    public static var statusPositiveDot: Color { cachedStatusPositiveDot }

    /// High-separation dual-series telemetry chart channels (Sky Blue ↓ vs Warm Amber ↑)
    /// so Download and Upload curves are immediately distinct in both Light and Dark modes.
    public static var trafficDownload: Color { cachedTrafficDownload }
    public static var trafficUpload: Color { cachedTrafficUpload }

    // MARK: Semantic Warning & Danger (Customizable in Manual Mode)

    public static var ochreInk: Color { paletteState.resolved.ochreInk }
    public static var ochreFill: Color { paletteState.resolved.ochreFill }
    public static var ochreBorder: Color { paletteState.resolved.ochreBorder }

    public static var vermilion: Color { paletteState.resolved.vermilion }
    public static var vermilionHover: Color { paletteState.resolved.vermilionHover }
    public static var vermilionInk: Color { paletteState.resolved.vermilionInk }
    public static var vermilionFill: Color { paletteState.resolved.vermilionFill }
    public static var vermilionBorder: Color { paletteState.resolved.vermilionBorder }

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
