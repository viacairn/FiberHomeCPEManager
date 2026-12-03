import AppKit
import SwiftUI
import FHCPECore

/// The entire menu-bar segment is drawn into one fixed-size template image.
///
/// All geometry comes from `MenuBarGeometry` so that this renderer and the tests can never
/// disagree about bar sizes or the segment width.
public enum MenuBarGlyph {
    public static let height = MenuBarGeometry.height

    public static var payloadWidth: CGFloat { MenuBarGeometry.payloadWidth }

    public static func width(for style: MenuBarStyle) -> CGFloat {
        MenuBarGeometry.width(for: style)
    }

    public typealias Level = MenuBarGeometry.SignalState

    public static func image(style: MenuBarStyle, level: Int?, text: String,
                             connected: Bool = true) -> NSImage {
        image(style: style, level: Level(level), text: text, connected: connected)
    }

    public static func image(style: MenuBarStyle, level: Level, text: String,
                             connected: Bool = true) -> NSImage {
        let width = width(for: style)
        let image = NSImage(size: NSSize(width: width, height: height), flipped: false) { _ in
            drawBars(level, connected: connected)
            drawText(text, width: width, connected: connected)
            if !connected { drawDisconnectedBadge() }
            return true
        }
        image.isTemplate = connected
        return image
    }

    /// Red "not connected" mark aligned cleanly within `MenuBarGeometry.barsWidth` so
    /// `.signalOnly` mode never clips the right edge.
    private static func drawDisconnectedBadge() {
        let diameter: CGFloat = 7
        let marker = NSRect(x: MenuBarGeometry.barsWidth - diameter,
                            y: 0.5,
                            width: diameter,
                            height: diameter)
        NSColor.systemRed.setFill()
        NSBezierPath(ovalIn: marker).fill()
        let cross = NSBezierPath()
        let inset: CGFloat = 2.1
        cross.lineWidth = 1.2
        cross.lineCapStyle = .round
        cross.move(to: NSPoint(x: marker.minX + inset, y: marker.minY + inset))
        cross.line(to: NSPoint(x: marker.maxX - inset, y: marker.maxY - inset))
        cross.move(to: NSPoint(x: marker.minX + inset, y: marker.maxY - inset))
        cross.line(to: NSPoint(x: marker.maxX - inset, y: marker.minY + inset))
        NSColor.white.setStroke()
        cross.stroke()
    }

    private static func ink(_ alpha: CGFloat, connected: Bool) -> NSColor {
        connected ? NSColor.black.withAlphaComponent(alpha)
                  : NSColor.labelColor.withAlphaComponent(alpha)
    }

    // MARK: - Bars

    private static func drawBars(_ level: Level, connected: Bool = true) {
        for index in 0..<MenuBarGeometry.barCount {
            let rect = NSRect(x: MenuBarGeometry.barOrigin(index),
                              y: MenuBarGeometry.barTop,
                              width: MenuBarGeometry.barWidth,
                              height: MenuBarGeometry.barHeight(index))
            let path = NSBezierPath(roundedRect: rect,
                                    xRadius: MenuBarGeometry.barWidth / 2,
                                    yRadius: MenuBarGeometry.barWidth / 2)
            switch level {
            case .unknown:
                ink(0.55, connected: connected).setStroke()
                path.lineWidth = 1
                path.stroke()
            case .none:
                ink(0.26, connected: connected).setFill()
                path.fill()
            case .bars(let filled):
                (index < filled ? ink(1, connected: connected) : ink(0.26, connected: connected)).setFill()
                path.fill()
            }
        }
    }

    // MARK: - Text

    private static func drawText(_ text: String, width: CGFloat, connected: Bool = true) {
        let cellX = MenuBarGeometry.barsWidth + MenuBarGeometry.gap
        let cellWidth = width - cellX
        guard !text.isEmpty, cellWidth > 0 else { return }
        let base = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .medium)
        var value = NSAttributedString(string: text, attributes: [
            .font: base, .foregroundColor: ink(1, connected: connected)
        ])
        var measured = value.size()
        if measured.width > cellWidth, measured.width > 0 {
            let ratio = cellWidth / measured.width
            let smaller = NSFont.monospacedDigitSystemFont(
                ofSize: 11 * max(ratio, 0.62), weight: .medium)
            value = NSAttributedString(string: text, attributes: [
                .font: smaller, .foregroundColor: ink(1, connected: connected)
            ])
            measured = value.size()
        }
        let x = cellX + max(0, cellWidth - measured.width)
        value.draw(at: NSPoint(x: x, y: (height - measured.height) / 2))
    }
}
