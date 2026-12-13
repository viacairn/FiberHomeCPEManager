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

// MARK: - Subtle Live Pulse Beacon

/// Calibrated live connection indicator dot with gentle ambient ring pulse when active.
public struct LivePulseDot: View {
    public let color: Color
    public var size: CGFloat = 6
    public var active: Bool = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulsing = false

    public init(color: Color, size: CGFloat = 6, active: Bool = true) {
        self.color = color
        self.size = size
        self.active = active
    }

    public var body: some View {
        ZStack {
            if active && !reduceMotion {
                Circle()
                    .stroke(color.opacity(pulsing ? 0.0 : 0.45), lineWidth: 1.2)
                    .frame(width: size, height: size)
                    .scaleEffect(pulsing ? 2.15 : 1.0)
            }
            Circle()
                .fill(color)
                .frame(width: size, height: size)
        }
        .frame(width: size * 2.2, height: size * 2.2)
        .onAppear { startPulseIfNeeded() }
        .onChange(of: active) { _, _ in startPulseIfNeeded() }
        .accessibilityHidden(true)
    }

    private func startPulseIfNeeded() {
        guard active && !reduceMotion else {
            pulsing = false
            return
        }
        pulsing = false
        withAnimation(.easeOut(duration: 2.2).repeatForever(autoreverses: false)) {
            pulsing = true
        }
    }
}

// MARK: - Interactive Dual-Series Throughput Chart

/// High-clarity dual-series live traffic chart (Download + Upload) rendered on a single
/// Metal-backed Canvas with a fixed 90-second right-aligned timeline, calibrated Y-axis
/// gridlines, X-axis time ticks, and interactive pointer hover scrubbing.
public struct DualThroughputChart: View {
    public let samples: [ThroughputSample]
    public let downloadColor: Color
    public let uploadColor: Color
    public var height: CGFloat = 132
    public var flexibleHeight: Bool = false
    public var maxSamples: Int = 31
    public var windowSeconds: Int = 90
    @Binding public var hoveredIndex: Int?
    @Environment(\.fhcpemLanguage) private var language

    public init(
        samples: [ThroughputSample],
        downloadColor: Color = LiquidTokens.trafficDownload,
        uploadColor: Color = LiquidTokens.trafficUpload,
        height: CGFloat = 132,
        flexibleHeight: Bool = false,
        maxSamples: Int = 31,
        windowSeconds: Int = 90,
        hoveredIndex: Binding<Int?> = .constant(nil)
    ) {
        self.samples = samples
        self.downloadColor = downloadColor
        self.uploadColor = uploadColor
        self.height = height
        self.flexibleHeight = flexibleHeight
        self.maxSamples = max(2, maxSamples)
        self.windowSeconds = max(3, windowSeconds)
        self._hoveredIndex = hoveredIndex
    }

    private var visibleSamples: [ThroughputSample] {
        samples.count > maxSamples ? Array(samples.suffix(maxSamples)) : samples
    }

    private var peakBps: Double {
        let visible = visibleSamples
        let maxDL = visible.map(\.downloadBps).max() ?? 0
        let maxUL = visible.map(\.uploadBps).max() ?? 0
        let raw = max(maxDL, maxUL, 1_000_000) // floor at 1 Mbps for calm idle scale
        return niceCeiling(raw * 1.15)
    }

    public var body: some View {
        let _ = language
        let visible = visibleSamples
        let ceiling = peakBps
        let midLabel = formatAxisRate(ceiling * 0.5)
        let topLabel = formatAxisRate(ceiling)
        let totalSlots = max(2, maxSamples)

        GeometryReader { geo in
            let axisWidth: CGFloat = 52
            let xAxisHeight: CGFloat = 15
            let rightPad: CGFloat = 5
            let plotWidth = max(10, geo.size.width - axisWidth)
            let topPad: CGFloat = 7
            let bottomPad: CGFloat = 4
            let plotHeight = max(10, geo.size.height - topPad - bottomPad - xAxisHeight)
            let usableW = max(1, plotWidth - rightPad)

            ZStack(alignment: .topTrailing) {
                Canvas { context, size in
                    let pW = max(10, size.width - axisWidth)
                    let pH = max(10, size.height - topPad - bottomPad - xAxisHeight)
                    let uW = max(1, pW - rightPad)

                    // Subtle vertical 30s time calibration guides (-60s, -30s)
                    for frac in [1.0 / 3.0, 2.0 / 3.0] {
                        let x = CGFloat(frac) * uW
                        var vLine = Path()
                        vLine.move(to: CGPoint(x: x, y: topPad))
                        vLine.addLine(to: CGPoint(x: x, y: topPad + pH))
                        context.stroke(
                            vLine,
                            with: .color(LiquidTokens.border.opacity(0.42)),
                            style: StrokeStyle(lineWidth: 0.65, dash: [2, 4])
                        )
                    }

                    // Horizontal calibration guides (100%, 50%, 0%)
                    for ratio in [0.0, 0.5, 1.0] {
                        let y = topPad + CGFloat(1.0 - ratio) * pH
                        var line = Path()
                        line.move(to: CGPoint(x: 0, y: y))
                        line.addLine(to: CGPoint(x: pW, y: y))
                        context.stroke(
                            line,
                            with: .color(LiquidTokens.border.opacity(ratio == 0 ? 0.9 : 0.65)),
                            style: StrokeStyle(lineWidth: 0.7, dash: ratio == 0 ? [] : [3, 4])
                        )
                    }

                    guard !visible.isEmpty else {
                        var idle = Path()
                        idle.move(to: CGPoint(x: 0, y: topPad + pH - 2))
                        idle.addLine(to: CGPoint(x: pW, y: topPad + pH - 2))
                        context.stroke(idle, with: .color(LiquidTokens.borderStrong),
                                       style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                        return
                    }

                    let stepX = uW / CGFloat(totalSlots - 1)
                    let startSlot = totalSlots - visible.count

                    let dlPts = visible.enumerated().map { idx, s in
                        CGPoint(
                            x: CGFloat(startSlot + idx) * stepX,
                            y: topPad + CGFloat(1 - min(1, max(0, s.downloadBps / ceiling))) * pH
                        )
                    }
                    let ulPts = visible.enumerated().map { idx, s in
                        CGPoint(
                            x: CGFloat(startSlot + idx) * stepX,
                            y: topPad + CGFloat(1 - min(1, max(0, s.uploadBps / ceiling))) * pH
                        )
                    }

                    if dlPts.count >= 2 {
                        // Download gradient area
                        let dlLine = smoothCurve(points: dlPts)
                        var dlArea = dlLine
                        dlArea.addLine(to: CGPoint(x: dlPts.last!.x, y: topPad + pH))
                        dlArea.addLine(to: CGPoint(x: dlPts.first!.x, y: topPad + pH))
                        dlArea.closeSubpath()
                        context.fill(
                            dlArea,
                            with: .linearGradient(
                                Gradient(colors: [downloadColor.opacity(0.24), downloadColor.opacity(0.01)]),
                                startPoint: CGPoint(x: 0, y: topPad),
                                endPoint: CGPoint(x: 0, y: topPad + pH)
                            )
                        )

                        // Upload subtle area + curve
                        let ulLine = smoothCurve(points: ulPts)
                        var ulArea = ulLine
                        ulArea.addLine(to: CGPoint(x: ulPts.last!.x, y: topPad + pH))
                        ulArea.addLine(to: CGPoint(x: ulPts.first!.x, y: topPad + pH))
                        ulArea.closeSubpath()
                        context.fill(
                            ulArea,
                            with: .linearGradient(
                                Gradient(colors: [uploadColor.opacity(0.12), uploadColor.opacity(0.0)]),
                                startPoint: CGPoint(x: 0, y: topPad),
                                endPoint: CGPoint(x: 0, y: topPad + pH)
                            )
                        )

                        context.stroke(ulLine, with: .color(uploadColor),
                                       style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
                        context.stroke(dlLine, with: .color(downloadColor),
                                       style: StrokeStyle(lineWidth: 2.0, lineCap: .round, lineJoin: .round))
                    }

                    // Hover crosshair or terminal live beacons
                    if let hi = hoveredIndex, hi >= 0, hi < dlPts.count {
                        let x = dlPts[hi].x
                        var guide = Path()
                        guide.move(to: CGPoint(x: x, y: topPad))
                        guide.addLine(to: CGPoint(x: x, y: topPad + pH))
                        context.stroke(guide, with: .color(LiquidTokens.borderStrong),
                                       style: StrokeStyle(lineWidth: 1, dash: [2, 3]))
                        drawBeacon(at: ulPts[hi], color: uploadColor, radius: 3.2, in: &context)
                        drawBeacon(at: dlPts[hi], color: downloadColor, radius: 4.0, in: &context)
                    } else if let lastDL = dlPts.last, let lastUL = ulPts.last {
                        drawBeacon(at: lastUL, color: uploadColor, radius: 2.8, in: &context)
                        drawBeacon(at: lastDL, color: downloadColor, radius: 3.4, in: &context)
                    }
                }
                .onContinuousHover { phase in
                    switch phase {
                    case .active(let location):
                        guard !visible.isEmpty, location.x >= 0, location.x <= plotWidth else {
                            if hoveredIndex != nil { hoveredIndex = nil }
                            return
                        }
                        let slot = Int(round((location.x / usableW) * CGFloat(totalSlots - 1)))
                        let startSlot = totalSlots - visible.count
                        let idx = slot - startSlot
                        if idx >= 0 && idx < visible.count {
                            if hoveredIndex != idx { hoveredIndex = idx }
                        } else if hoveredIndex != nil {
                            hoveredIndex = nil
                        }
                    case .ended:
                        if hoveredIndex != nil { hoveredIndex = nil }
                    }
                }

                // Calibrated right-aligned Y-axis labels
                VStack(alignment: .trailing, spacing: 0) {
                    Text(topLabel)
                    Spacer()
                    Text(midLabel)
                    Spacer()
                    Text("0")
                }
                .font(.system(size: 9, weight: .medium, design: .monospaced))
                .foregroundStyle(LiquidTokens.inkTertiary)
                .frame(width: axisWidth - 4, height: plotHeight + 8, alignment: .trailing)
                .padding(.top, max(0, topPad - 4))
                .allowsHitTesting(false)

                // Calibrated bottom X-axis 90s timeline ticks (-90s, -60s, -30s, Now) aligned to exact guide positions
                ZStack(alignment: .bottomLeading) {
                    Text("-\(windowSeconds)s")
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text("-\(windowSeconds * 2 / 3)s")
                        .position(x: usableW / 3, y: xAxisHeight * 0.65)
                    Text("-\(windowSeconds / 3)s")
                        .position(x: usableW * 2 / 3, y: xAxisHeight * 0.65)
                    Text(L10n.t("现在", "Now"))
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
                .font(.system(size: 8.5, weight: .medium, design: .monospaced))
                .foregroundStyle(LiquidTokens.inkTertiary)
                .frame(width: usableW, height: xAxisHeight)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                .allowsHitTesting(false)
            }
        }
        .frame(minHeight: height, maxHeight: flexibleHeight ? .infinity : height)
        .accessibilityHidden(true)
    }

    private func drawBeacon(at point: CGPoint, color: Color, radius: CGFloat, in context: inout GraphicsContext) {
        let haloR = radius * 2.1
        context.fill(
            Path(ellipseIn: CGRect(x: point.x - haloR, y: point.y - haloR, width: haloR * 2, height: haloR * 2)),
            with: .color(color.opacity(0.22))
        )
        context.fill(
            Path(ellipseIn: CGRect(x: point.x - radius, y: point.y - radius, width: radius * 2, height: radius * 2)),
            with: .color(color)
        )
    }

    private func smoothCurve(points: [CGPoint]) -> Path {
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

    private func niceCeiling(_ bps: Double) -> Double {
        let mbps = bps / 1_000_000
        let steps: [Double] = [1, 2, 5, 10, 20, 50, 100, 150, 200, 300, 500, 1000, 2000]
        if let hit = steps.first(where: { $0 >= mbps }) { return hit * 1_000_000 }
        return ceil(mbps / 500) * 500 * 1_000_000
    }

    private func formatAxisRate(_ bps: Double) -> String {
        let mbps = bps / 1_000_000
        if mbps >= 1000 { return String(format: "%.1fG", mbps / 1000) }
        if mbps >= 10 { return String(format: "%.0fM", mbps) }
        if mbps >= 1 { return String(format: "%.1fM", mbps) }
        return String(format: "%.0fK", bps / 1_000)
    }
}
