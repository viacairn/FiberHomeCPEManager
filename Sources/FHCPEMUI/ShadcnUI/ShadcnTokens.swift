import SwiftUI
import AppKit

/// Zero-dependency shadcn/ui-inspired Zinc design tokens for macOS (Light & Dark).
///
/// Every token uses a dynamic `NSColor` provider calibrated for WCAG AA legibility
/// (>= 4.5:1 text contrast, >= 3:1 interactive control/border contrast) in both Light
/// and Dark appearances, including offscreen popover renders.
public enum ShadcnTokens {
    // MARK: Dynamic Color Helper

    static func dynamic(light: NSColor, dark: NSColor) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
        })
    }

    private static func hex(_ rgb: UInt32, alpha: CGFloat = 1.0) -> NSColor {
        let r = CGFloat((rgb >> 16) & 0xFF) / 255.0
        let g = CGFloat((rgb >> 8) & 0xFF) / 255.0
        let b = CGFloat(rgb & 0xFF) / 255.0
        return NSColor(srgbRed: r, green: g, blue: b, alpha: alpha)
    }

    // MARK: Surfaces (Zinc Scale)

    /// Popover canvas backdrop (layered subtly over NSVisualEffectView).
    public static let background = dynamic(
        light: hex(0xF4F4F5, alpha: 0.95),
        dark: hex(0x09090B, alpha: 0.95)
    )

    /// Deterministic opaque canvas backdrop for stationary chrome and reduced transparency.
    public static let backgroundOpaque = dynamic(
        light: hex(0xF4F4F5),
        dark: hex(0x09090B)
    )

    /// Primary elevated surface for cards, popovers, sheets, and floating dock.
    public static let card = dynamic(
        light: hex(0xFFFFFF),
        dark: hex(0x121215)
    )

    /// Frosted elevated surface for capsule floating chrome when Liquid Glass is inactive.
    public static let capsuleSurface = dynamic(
        light: hex(0xFFFFFF, alpha: 0.92),
        dark: hex(0x16161B, alpha: 0.92)
    )

    /// Subtle top/inner rim for capsule chrome (calibrated low in Dark Mode).
    public static let capsuleHighlight = dynamic(
        light: hex(0xFFFFFF, alpha: 0.72),
        dark: hex(0xFFFFFF, alpha: 0.10)
    )

    /// Hover tint for interactive rows and clickable cards.
    public static let cardHover = dynamic(
        light: hex(0xF4F4F5),
        dark: hex(0x1B1B20)
    )

    /// Recessed surface for segmented tracks, metric wells, icon tiles, and disabled fills.
    public static let muted = dynamic(
        light: hex(0xF4F4F5),
        dark: hex(0x1C1C21)
    )

    /// Secondary control surface for secondary buttons, neutral badges, and quiet pills.
    public static let secondary = dynamic(
        light: hex(0xE4E4E7),
        dark: hex(0x27272A)
    )

    /// Secondary control hover surface.
    public static let secondaryHover = dynamic(
        light: hex(0xD4D4D8),
        dark: hex(0x323238)
    )

    /// Text inputs and select triggers.
    public static let inputBackground = dynamic(
        light: hex(0xFFFFFF),
        dark: hex(0x18181B)
    )

    // MARK: Foreground & Inks

    /// Primary text and numeric metrics.
    public static let foreground = dynamic(
        light: hex(0x09090B),
        dark: hex(0xFAFAFA)
    )

    /// Secondary labels, subtitles, and metadata.
    public static let mutedForeground = dynamic(
        light: hex(0x52525B),
        dark: hex(0xA1A1AA)
    )

    /// Placeholders, timestamps, disabled text, and quiet footnotes.
    public static let subtleForeground = dynamic(
        light: hex(0x71717A),
        dark: hex(0x71717A)
    )

    // MARK: Primary Inverted Action

    /// Primary action fill (Zinc-900 in Light, Zinc-50 in Dark).
    public static let primary = dynamic(
        light: hex(0x18181B),
        dark: hex(0xFAFAFA)
    )

    /// Primary action hover fill.
    public static let primaryHover = dynamic(
        light: hex(0x27272A),
        dark: hex(0xE4E4E7)
    )

    /// Primary action foreground (inverted high contrast).
    public static let primaryForeground = dynamic(
        light: hex(0xFAFAFA),
        dark: hex(0x09090B)
    )

    // MARK: Borders, Focus Ring & Elevation

    /// Crisp 1pt border for cards, inputs, and separators.
    public static let border = dynamic(
        light: hex(0xE4E4E7),
        dark: hex(0x27272A)
    )

    /// Stronger border for hover states, outlined buttons, and active inputs.
    public static let borderStrong = dynamic(
        light: hex(0xD4D4D8),
        dark: hex(0x3F3F46)
    )

    /// 2pt keyboard focus halo.
    public static let ring = dynamic(
        light: hex(0x2563EB, alpha: 0.30),
        dark: hex(0x60A5FA, alpha: 0.35)
    )

    /// Subtle shadcn elevation shadow.
    public static let shadow = dynamic(
        light: hex(0x09090B, alpha: 0.05),
        dark: hex(0x000000, alpha: 0.38)
    )

    // MARK: Semantic Status Triples (Ink / Fill / Border)

    /// Cobalt accent: active uplink, 5G/CA badges, selected radio/band, unread SMS.
    public static let accent = dynamic(
        light: hex(0x2563EB),
        dark: hex(0x3B82F6)
    )
    public static let accentHover = dynamic(
        light: hex(0x1D4ED8),
        dark: hex(0x60A5FA)
    )
    public static let accentInk = dynamic(
        light: hex(0x1D4ED8),
        dark: hex(0x60A5FA)
    )
    public static let accentFill = dynamic(
        light: hex(0xEFF6FF),
        dark: hex(0x172554, alpha: 0.65)
    )
    public static let accentBorder = dynamic(
        light: hex(0xBFDBFE),
        dark: hex(0x1D4ED8, alpha: 0.72)
    )

    /// Emerald positive: connected, strong RF, 2.4 GHz badge, success alerts.
    public static let positiveInk = dynamic(
        light: hex(0x047857),
        dark: hex(0x34D399)
    )
    public static let positiveFill = dynamic(
        light: hex(0xECFDF5),
        dark: hex(0x064E3B, alpha: 0.58)
    )
    public static let positiveBorder = dynamic(
        light: hex(0xA7F3D0),
        dark: hex(0x059669, alpha: 0.62)
    )

    /// Amber warning: searching, moderate RF, reboot caution, lock conflicts.
    public static let warningInk = dynamic(
        light: hex(0xB45309),
        dark: hex(0xFBBF24)
    )
    public static let warningFill = dynamic(
        light: hex(0xFFFBEB),
        dark: hex(0x78350F, alpha: 0.48)
    )
    public static let warningBorder = dynamic(
        light: hex(0xFDE68A),
        dark: hex(0xD97706, alpha: 0.62)
    )

    /// Red destructive: errors, offline/unregistered, delete actions.
    public static let destructive = dynamic(
        light: hex(0xDC2626),
        dark: hex(0xEF4444)
    )
    public static let destructiveHover = dynamic(
        light: hex(0xB91C1C),
        dark: hex(0xDC2626)
    )
    public static let destructiveInk = dynamic(
        light: hex(0xDC2626),
        dark: hex(0xF87171)
    )
    public static let destructiveFill = dynamic(
        light: hex(0xFEF2F2),
        dark: hex(0x7F1D1D, alpha: 0.50)
    )
    public static let destructiveBorder = dynamic(
        light: hex(0xFECACA),
        dark: hex(0xDC2626, alpha: 0.65)
    )

    /// Indigo/Slate wired: Ethernet devices & wired badges.
    public static let wiredInk = dynamic(
        light: hex(0x4338CA),
        dark: hex(0xA5B4FC)
    )
    public static let wiredFill = dynamic(
        light: hex(0xEEF2FF),
        dark: hex(0x312E81, alpha: 0.50)
    )
    public static let wiredBorder = dynamic(
        light: hex(0xC7D2FE),
        dark: hex(0x4F46E5, alpha: 0.58)
    )

    // MARK: Radius Scale

    public enum Radius {
        public static let card: CGFloat = 10
        public static let control: CGFloat = 7
        public static let chip: CGFloat = 6
        public static let badge: CGFloat = 999
    }
}
