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
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let points = normalizedPoints(width: w, height: h)

            ZStack {
                if showBaseline {
                    // Subtle mid & bottom calibration guides
                    Path { p in
                        p.move(to: CGPoint(x: 0, y: h * 0.5))
                        p.addLine(to: CGPoint(x: w, y: h * 0.5))
                        p.move(to: CGPoint(x: 0, y: h - 0.5))
                        p.addLine(to: CGPoint(x: w, y: h - 0.5))
                    }
                    .stroke(LiquidTokens.border, style: StrokeStyle(lineWidth: 0.6, dash: [3, 3]))
                }

                if points.count >= 2 {
                    areaPath(points: points, height: h)
                        .fill(
                            LinearGradient(
                                colors: [color.opacity(0.28), color.opacity(0.02)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )

                    linePath(points: points)
                        .stroke(
                            color,
                            style: StrokeStyle(lineWidth: 1.75, lineCap: .round, lineJoin: .round)
                        )

                    if let last = points.last {
                        Circle()
                            .fill(color.opacity(0.26))
                            .frame(width: 9, height: 9)
                            .position(last)
                        Circle()
                            .fill(color)
                            .frame(width: 4.5, height: 4.5)
                            .position(last)
                    }
                } else {
                    // Quiet idle baseline when no live history yet
                    Path { p in
                        p.move(to: CGPoint(x: 0, y: h - 3))
                        p.addLine(to: CGPoint(x: w, y: h - 3))
                    }
                    .stroke(LiquidTokens.borderStrong, style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                }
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
        let usableH = max(1, height - topPad - bottomPad)
        let stepX = width / CGFloat(max(1, usable.count - 1))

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
        GeometryReader { geo in
            let radius = height / 2
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(LiquidTokens.well)
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(tint)
                    .frame(width: max(fraction > 0 ? height : 0, geo.size.width * fraction))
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
