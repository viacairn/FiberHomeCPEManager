import SwiftUI
import FHCPECore

// MARK: - Throughput History Sample

public struct ThroughputSample: Equatable, Sendable {
    public let downloadBps: Double
    public let uploadBps: Double

    public init(downloadBps: Double, uploadBps: Double) {
        self.downloadBps = max(0, downloadBps)
        self.uploadBps = max(0, uploadBps)
    }
}

// MARK: - Live Throughput Sparkline

/// Precision optical telemetry waveform chart rendering live bitrate samples
/// with smooth curve interpolation, translucent vertical gradient area fill,
/// and a luminous terminal beacon.
public struct ThroughputSparkline: View {
    public let values: [Double]
    public let color: Color
    public var height: CGFloat = 44
    public var showBaseline: Bool = true

    public init(values: [Double], color: Color, height: CGFloat = 44, showBaseline: Bool = true) {
        self.values = values
        self.color = color
        self.height = height
        self.showBaseline = showBaseline
    }

    public var body: some View {
        Canvas { context, size in
            let w = size.width
            let h = size.height
            let points = normalizedPoints(width: w, height: h)

            if showBaseline {
                var guides = Path()
                guides.move(to: CGPoint(x: 0, y: h * 0.5))
                guides.addLine(to: CGPoint(x: w, y: h * 0.5))
                guides.move(to: CGPoint(x: 0, y: h - 0.5))
                guides.addLine(to: CGPoint(x: w, y: h - 0.5))
                context.stroke(guides, with: .color(LiquidTokens.border),
                               style: StrokeStyle(lineWidth: 0.6, dash: [3, 3]))
            }

            if points.count >= 2 {
                let area = areaPath(points: points, height: h)
                context.fill(
                    area,
                    with: .linearGradient(
                        Gradient(colors: [color.opacity(0.28), color.opacity(0.02)]),
                        startPoint: CGPoint(x: 0, y: 0),
                        endPoint: CGPoint(x: 0, y: h)
                    )
                )

                context.stroke(
                    linePath(points: points),
                    with: .color(color),
                    style: StrokeStyle(lineWidth: 1.75, lineCap: .round, lineJoin: .round)
                )

                if let last = points.last {
                    let halo = CGRect(x: last.x - 4.5, y: last.y - 4.5, width: 9, height: 9)
                    context.fill(Path(ellipseIn: halo), with: .color(color.opacity(0.26)))
                    let dot = CGRect(x: last.x - 2.25, y: last.y - 2.25, width: 4.5, height: 4.5)
                    context.fill(Path(ellipseIn: dot), with: .color(color))
                }
            } else {
                var idle = Path()
                idle.move(to: CGPoint(x: 0, y: h - 3))
                idle.addLine(to: CGPoint(x: w, y: h - 3))
                context.stroke(idle, with: .color(LiquidTokens.borderStrong),
                               style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }

    private func normalizedPoints(width: CGFloat, height: CGFloat) -> [CGPoint] {
        guard width > 4, height > 4, !values.isEmpty else { return [] }
        let usable = values.count == 1 ? [values[0], values[0]] : values
        let peak = max(usable.max() ?? 1, 100_000) // floor at 100 Kbps so idle noise stays calm
        let topPad: CGFloat = 5
        let bottomPad: CGFloat = 4
        let rightPad: CGFloat = 5
        let usableH = max(1, height - topPad - bottomPad)
        let usableW = max(1, width - rightPad)
        let stepX = usableW / CGFloat(max(1, usable.count - 1))

        return usable.enumerated().map { idx, val in
            let ratio = CGFloat(min(1, max(0, val / (peak * 1.12))))
            let x = CGFloat(idx) * stepX
            let y = topPad + (1 - ratio) * usableH
            return CGPoint(x: x, y: y)
        }
    }

    private func linePath(points: [CGPoint]) -> Path {
        Path { p in
            guard let first = points.first else { return }
            p.move(to: first)
            for i in 1..<points.count {
                let prev = points[i - 1]
                let curr = points[i]
                let midX = (prev.x + curr.x) / 2
                p.addCurve(
                    to: curr,
                    control1: CGPoint(x: midX, y: prev.y),
                    control2: CGPoint(x: midX, y: curr.y)
                )
            }
        }
    }

    private func areaPath(points: [CGPoint], height: CGFloat) -> Path {
        var p = linePath(points: points)
        guard let first = points.first, let last = points.last else { return p }
        p.addLine(to: CGPoint(x: last.x, y: height))
        p.addLine(to: CGPoint(x: first.x, y: height))
        p.closeSubpath()
        return p
    }
}

// MARK: - Calibrated RF Gauge Meter

/// Continuous calibrated RF signal quality bar replacing coarse 5-block indicators.
/// Maps actual RF engineering ranges (e.g. RSRP -120…-60 dBm, SINR -5…30 dB) cleanly.
public struct RFGaugeMeter: View {
    public let fraction: Double
    public let tint: Color
    public var height: CGFloat = 5

    public init(fraction: Double, tint: Color, height: CGFloat = 5) {
        self.fraction = min(1, max(0, fraction))
        self.tint = tint
        self.height = height
    }

    public var body: some View {
        Canvas { context, size in
            let radius = min(height, size.height) / 2
            let fullRect = CGRect(origin: .zero, size: size)
            context.fill(Path(roundedRect: fullRect, cornerRadius: radius), with: .color(LiquidTokens.well))
            let fillWidth = max(fraction > 0 ? height : 0, size.width * fraction)
            if fillWidth > 0 {
                let fillRect = CGRect(x: 0, y: 0, width: min(size.width, fillWidth), height: size.height)
                context.fill(Path(roundedRect: fillRect, cornerRadius: radius), with: .color(tint))
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

public extension SignalQuality {
    static func rsrpFraction(_ value: Double?) -> Double {
        guard let value, value.isFinite else { return 0 }
        return min(1, max(0.06, (value - (-120)) / (-65 - (-120))))
    }

    static func rsrqFraction(_ value: Double?) -> Double {
        guard let value, value.isFinite else { return 0 }
        return min(1, max(0.06, (value - (-22)) / (-3 - (-22))))
    }

    static func sinrFraction(_ value: Double?) -> Double {
        guard let value, value.isFinite else { return 0 }
        return min(1, max(0.06, (value - (-5)) / (30 - (-5))))
    }

    static func rssiFraction(_ value: Double?) -> Double {
        guard let value, value.isFinite else { return 0 }
        return min(1, max(0.06, (value - (-110)) / (-50 - (-110))))
    }
}
