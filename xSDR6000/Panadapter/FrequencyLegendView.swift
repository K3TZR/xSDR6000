//
//  FrequencyLegendView.swift
//  xSDR6000
//
//  Created by Douglas Adams on 9/30/17.
//  Copyright © 2017 Douglas Adams. All rights reserved.
//

import Cocoa
import SwiftUI
import SwiftyUserDefaults
import xLib6000

public final class FrequencyLegendView: NSView {
    
    typealias BandwidthParamTuple = (high: Int, low: Int, spacing: Int, format: String)
    
    // swiftlint:disable colon
    static let alpha : CGFloat = 0.3
    
    static let green    = NSColor(srgbRed: 0.0, green: 1.0, blue: 0.0, alpha: alpha)
    static let yellow   = NSColor(srgbRed: 1.0, green: 0.5, blue: 0.0, alpha: alpha)
    static let blue     = NSColor(srgbRed: 0.0, green: 0.0, blue: 1.0, alpha: alpha)
    static let red      = NSColor(srgbRed: 1.0, green: 0.0, blue: 0.0, alpha: alpha)
    static let gray     = NSColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: alpha)
    static let brown    = NSColor(srgbRed: 0.0, green: 1.0, blue: 1.0, alpha: alpha)
    static let purple   = NSColor(srgbRed: 1.0, green: 0.0, blue: 1.0, alpha: alpha)
    static let xxx      = NSColor(srgbRed: 0.5, green: 1.0, blue: 0.0, alpha: alpha)

    // ----------------------------------------------------------------------------
    // MARK: - Internal properties
    
    weak var radio                            = Api.sharedInstance.radio
    private weak var _panadapter              : Panadapter?
    private lazy var _segments                = Band.sharedInstance.segments
    
    private let kBandwidthParams: [BandwidthParamTuple] =                     // spacing & format vs Bandwidth
        [   //      Bandwidth               Legend
            //  high         low      spacing   format
            (15_000_000, 10_000_000, 1_000_000, "%0.0f"), // 15.00 -> 10.00 Mhz
            (10_000_000, 5_000_000, 400_000, "%0.1f"),    // 10.00 ->  5.00 Mhz
            ( 5_000_000, 2_000_000, 200_000, "%0.1f"),    //  5.00 ->  2.00 Mhz
            ( 2_000_000, 1_000_000, 100_000, "%0.1f"),    //  2.00 ->  1.00 Mhz
            ( 1_000_000, 500_000, 50_000, "%0.2f"),       //  1.00 ->  0.50 Mhz
            (   500_000, 400_000, 40_000, "%0.2f"),       //  0.50 ->  0.40 Mhz
            (   400_000, 200_000, 20_000, "%0.2f"),       //  0.40 ->  0.20 Mhz
            (   200_000, 100_000, 10_000, "%0.2f"),       //  0.20 ->  0.10 Mhz
            (   100_000, 40_000, 4_000, "%0.3f"),         //  0.10 ->  0.04 Mhz
            (    40_000, 20_000, 2_000, "%0.3f"),         //  0.04 ->  0.02 Mhz
            (    20_000, 10_000, 1_000, "%0.3f"),         //  0.02 ->  0.01 Mhz
            (    10_000, 5_000, 500, "%0.4f"),            //  0.01 ->  0.005 Mhz
            (    5_000, 0, 400, "%0.4f")                  //  0.005 -> 0 Mhz
        ]
    private let _segmentColors                = [green, yellow, blue, red, gray, brown, purple, xxx]
    
    private var hostingView: NSHostingView<FrequencyLegend>?
    private var refreshPending = false
    private(set) var zoomRange: ZoomRange?
    private var pendingZoom: ZoomRange?
    private var zoomTask: Task<Void, Never>?
    private var settleTask: Task<Void, Never>?
    var zoomDidChange: (() -> Void)?
    var selectTarget: ((CGFloat) -> PanafallViewController.Dragable)?

    func configure(panadapter: Panadapter?) {
        zoomTask?.cancel()
        settleTask?.cancel()
        zoomTask = nil
        pendingZoom = nil
        zoomRange = nil
        _panadapter = panadapter
        refreshLegend()
    }

    func applyDrag(_ drag: PanafallViewController.Dragable) {
        guard let pan = _panadapter else { return }
        FrequencyTuning(pan: pan, width: bounds.width).apply(drag)
        redraw()
    }

    // Keep a single range for all overlays while the radio echoes earlier commands.
    private func updateZoom(_ drag: PanafallViewController.Dragable) {
        guard let pan = _panadapter, bounds.width > 0 else { return }
        settleTask?.cancel()
        let range = ZoomRange(drag: drag, width: bounds.width, pan: pan)
        zoomRange = range
        pendingZoom = range
        redraw()
        zoomDidChange?()

        // Send the first position immediately, then only the newest position per interval.
        guard zoomTask == nil else { return }
        sendPendingZoom()
        zoomTask = Task { [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(for: .milliseconds(33)) } catch { return }
                guard let self else { return }
                guard self.pendingZoom != nil else {
                    self.zoomTask = nil
                    return
                }
                self.sendPendingZoom()
            }
        }
    }

    private func sendPendingZoom() {
        guard let pan = _panadapter, let pendingZoom else { return }
        self.pendingZoom = nil
        pendingZoom.send(to: pan)
    }

    private func finishZoom() {
        zoomTask?.cancel()
        zoomTask = nil
        sendPendingZoom()
        settleTask?.cancel()
        settleTask = Task { [weak self] in
            // Allow in-flight status messages to settle before following the radio again.
            do { try await Task.sleep(for: .milliseconds(150)) } catch { return }
            self?.zoomRange = nil
            self?.redraw()
            self?.zoomDidChange?()
        }
    }

    func redraw() {
        DispatchQueue.main.async { [weak self] in
            // Coalesce the center and bandwidth observations into one redraw.
            guard let self, !self.refreshPending else { return }
            self.refreshPending = true
            DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(8)) { [weak self] in
                self?.refreshPending = false
                self?.refreshLegend()
            }
        }
    }

    // Snapshot the radio data so Canvas never reads mutable radio objects during drawing.
    private func refreshLegend() {
        guard let pan = _panadapter, let radio else {
            hostingView?.removeFromSuperview()
            hostingView = nil
            return
        }

        let center = zoomRange?.center ?? pan.center
        let bandwidth = zoomRange?.bandwidth ?? pan.bandwidth
        let start = center - bandwidth / 2
        let end = center + bandwidth / 2
        let ticks = kBandwidthParams.first { $0.low <= bandwidth && bandwidth < $0.high } ?? kBandwidthParams[0]
        let slices = radio.slices.values.filter { $0.panadapterId == pan.id }.map {
            FrequencyLegend.SliceMark(frequency: $0.frequency, low: $0.filterLow, high: $0.filterHigh, active: $0.active)
        }
        let notches = radio.tnfs.values.filter { $0.frequency >= start && $0.frequency <= end }.map {
            FrequencyLegend.Notch(frequency: $0.frequency, width: $0.width, depth: Int($0.depth), permanent: $0.permanent)
        }
        var bands: [FrequencyLegend.BandMark] = []
        if Defaults.markersEnabled {
            for segment in _segments where segment.enabled && segment.useMarkers && segment.end >= start && segment.start < end {
                let color = _segmentColors[bands.count % _segmentColors.count]
                bands.append(.init(start: segment.start, end: segment.end, startIsEdge: segment.startIsEdge,
                                   endIsEdge: segment.endIsEdge, color: Color(nsColor: color)))
            }
        }

        let legend = FrequencyLegend(start: start, end: end, bandwidth: bandwidth, spacing: ticks.spacing, format: ticks.format,
                                     slices: slices, notches: notches, bands: bands,
                                     selectTarget: selectTarget,
                                     applyDrag: { [weak self] drag in
                                         if drag.type == .frequency {
                                             self?.updateZoom(drag)
                                         } else {
                                             self?.applyDrag(drag)
                                         }
                                     },
                                     finishZoom: { [weak self] in self?.finishZoom() },
                                     notchColor: Color(nsColor: (radio.tnfsEnabled ? Defaults.tnfActive : Defaults.tnfInactive).withAlphaComponent(1)))
        if let hostingView {
            hostingView.rootView = legend
        } else {
            let host = NSHostingView(rootView: legend)
            host.frame = bounds
            host.autoresizingMask = [.width, .height]
            addSubview(host)
            hostingView = host
        }
    }
}


struct ZoomRange {
    let center: Int
    let bandwidth: Int

    init(drag: PanafallViewController.Dragable, width: CGFloat, pan: Panadapter) {
        let travel = (drag.current.x - drag.original.x) / width
        let requested = CGFloat(drag.initialBandwidth) * exp(-travel)
        let lower = max(1, pan.minBw)
        let upper = pan.maxBw >= lower ? pan.maxBw : Int(Int32.max)
        bandwidth = Int(min(CGFloat(upper), max(CGFloat(lower), requested)).rounded())
        center = Int((drag.frequency + (0.5 - drag.percent) * CGFloat(bandwidth)).rounded())
    }

    func send(to pan: Panadapter) {
        pan.center = center
        pan.bandwidth = bandwidth
    }
}

@MainActor
private struct FrequencyTuning {
    let pan: Panadapter
    let width: CGFloat

    func apply(_ drag: PanafallViewController.Dragable) {
        let bandwidth = pan.bandwidth
        guard width > 0, bandwidth > 1, drag.current != drag.previous else { return }
        let start = pan.center - bandwidth / 2
        let end = pan.center + bandwidth / 2
        let hzPerPoint = CGFloat(end - start) / width
        let dx = drag.current.x - drag.previous.x
        let dy = drag.current.y - drag.previous.y
        let filterDelta = Int(dy * CGFloat(bandwidth) * 0.001)

        switch drag.type {
        case .frequency:
            ZoomRange(drag: drag, width: width, pan: pan).send(to: pan)
        case .spectrum:
            pan.center -= Int(dx * hzPerPoint)
        case .tnf:
            guard let tnf = drag.object as? Tnf else { return }
            if abs(dx) > abs(dy) {
                tnf.frequency = Int(drag.current.x * hzPerPoint) + start
            } else {
                tnf.width += filterDelta
            }
        case .slice:
            guard let slice = drag.object as? xLib6000.Slice else { return }
            if abs(dx) > abs(dy) {
                let increment = Int(dx * hzPerPoint)
                slice.frequency += increment
                let center = (2 * slice.frequency + slice.filterHigh + slice.filterLow) / 2
                let margin = Int(PanafallViewController.kEdgeTolerance * CGFloat(bandwidth))
                let nearEdge = increment > 0 ? center > end - margin : center + increment < start + margin
                if nearEdge { pan.center += increment }
            } else {
                switch slice.mode {
                case "USB", "DIGU":
                    slice.filterHigh += filterDelta
                case "LSB", "DIGL":
                    slice.filterLow -= filterDelta
                default:
                    slice.filterHigh += filterDelta
                    slice.filterLow -= filterDelta
                }
            }
        case .none:
            break
        }
    }
}

private struct FrequencyLegend: View {
    struct SliceMark {
        let frequency, low, high: Int
        let active: Bool
    }

    struct Notch {
        let frequency, width, depth: Int
        let permanent: Bool
    }

    struct BandMark {
        let start, end: Int
        let startIsEdge, endIsEdge: Bool
        let color: Color
    }

    let start, end, bandwidth, spacing: Int
    let format: String
    let slices: [SliceMark]
    let notches: [Notch]
    let bands: [BandMark]
    let selectTarget: ((CGFloat) -> PanafallViewController.Dragable)?
    let applyDrag: (PanafallViewController.Dragable) -> Void
    let finishZoom: () -> Void
    @State private var drag: PanafallViewController.Dragable?
    @GestureState private var dragging = false
    let notchColor: Color
    private let labelColor = Color(nsColor: Defaults.frequencyLegend)
    private let gridColor = Color(nsColor: Defaults.gridLine)
    private let filterColor = Color(nsColor: Defaults.sliceFilter.withAlphaComponent(0.5))
    private let activeColor = Color(nsColor: Defaults.sliceActive)
    private let inactiveColor = Color(nsColor: Defaults.sliceInactive)
    private let edgeColor = Color(nsColor: Defaults.markerEdge)
    private let segmentColor = Color(nsColor: Defaults.markerSegment)

    var body: some View {
        Canvas { context, size in
            guard end > start, size.width > 0, size.height > 0 else { return }
            let scale = size.width / CGFloat(end - start)
            drawSlices(&context, height: size.height, scale: scale)
            drawNotches(&context, height: size.height, scale: scale)
            drawScale(&context, size: size, scale: scale)
            drawBands(&context, height: size.height, scale: scale)
        }
        .clipped()
        .overlay {
            GeometryReader { geometry in
                Color.clear
                    .contentShape(Rectangle())
                    .gesture(dragGesture(size: geometry.size))
            }
        }
        .onChange(of: dragging) { _, active in
            if !active { finishDrag() }
        }
        .onDisappear { finishDrag() }
    }

    private func dragGesture(size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 3)
            .updating($dragging) { _, active, _ in active = true }
            .onChanged { value in
                updateDrag(value, size: size)
            }
            .onEnded { value in
                updateDrag(value, size: size)
                finishDrag()
            }
    }

    private func updateDrag(_ value: DragGesture.Value, size: CGSize) {
        guard size.width > 0, end > start else { return }
        // The waterfall and tuning calculations use AppKit's bottom-left origin.
        let origin = CGPoint(x: value.startLocation.x, y: size.height - value.startLocation.y)
        if drag == nil {
            let percent = origin.x / size.width
            let frequency = CGFloat(start) + percent * CGFloat(bandwidth)
            var initial = PanafallViewController.Dragable()
            if origin.y < 20 {
                initial.type = .frequency
                initial.cursor = .resizeLeftRight
            } else if let target = selectTarget?(frequency) {
                initial = target
            } else {
                return
            }
            initial.original = origin
            initial.current = origin
            initial.percent = percent
            initial.frequency = frequency
            initial.initialBandwidth = bandwidth
            initial.cursor?.push()
            drag = initial
        }
        guard var current = drag else { return }
        current.previous = current.current
        current.current = CGPoint(x: value.location.x, y: size.height - value.location.y)
        guard current.current != current.previous else { return }
        drag = current
        applyDrag(current)
    }

    private func finishDrag() {
        if drag?.type == .frequency { finishZoom() }
        if drag?.cursor != nil { NSCursor.pop() }
        drag = nil
    }

    private func drawSlices(_ context: inout GraphicsContext, height: CGFloat, scale: CGFloat) {
        for slice in slices {
            let x = CGFloat(slice.frequency - start) * scale
            let rect = CGRect(x: x + CGFloat(slice.low) * scale, y: 0,
                              width: CGFloat(slice.high - slice.low) * scale, height: height)
            let filter = Path(rect)
            context.fill(filter, with: .color(filterColor))
            context.stroke(filter, with: .color(filterColor), lineWidth: 1)

            let color = slice.active ? activeColor : inactiveColor
            var line = Path()
            line.move(to: CGPoint(x: x, y: 0))
            line.addLine(to: CGPoint(x: x, y: height))
            if slice.active {
                line.move(to: CGPoint(x: x - 7.5, y: 0))
                line.addLine(to: CGPoint(x: x + 7.5, y: 0))
                line.addLine(to: CGPoint(x: x, y: 15))
                line.closeSubpath()
                context.fill(line, with: .color(color))
            }
            context.stroke(line, with: .color(color), lineWidth: 2)
        }
    }

    private func drawNotches(_ context: inout GraphicsContext, height: CGFloat, scale: CGFloat) {
        for notch in notches {
            let rect = CGRect(x: CGFloat(notch.frequency - notch.width / 2 - start) * scale, y: 0,
                              width: CGFloat(notch.width) * scale, height: height)
            context.fill(Path(rect), with: .color(notchColor))
            var path = Path(rect)
            let rows = notch.depth == 2 ? 10 : (notch.depth == 3 ? 30 : 0)
            for row in 0..<rows {
                let y = CGFloat(row) * height / CGFloat(rows)
                let next = CGFloat(row + 1) * height / CGFloat(rows)
                path.move(to: CGPoint(x: rect.minX, y: y))
                path.addLine(to: CGPoint(x: rect.maxX, y: next))
                path.move(to: CGPoint(x: rect.maxX, y: y))
                path.addLine(to: CGPoint(x: rect.minX, y: next))
            }
            let lineColor = rows > 0 ? Color.white.opacity(0.2) : notchColor
            context.stroke(path, with: .color(notch.permanent ? .yellow.opacity(0.5) : lineColor), lineWidth: 1)
        }
    }

    private func drawScale(_ context: inout GraphicsContext, size: CGSize, scale: CGFloat) {
        let top = size.height - 20
        context.fill(Path(CGRect(x: 0, y: top, width: size.width, height: 20)), with: .color(.black))
        var border = Path()
        border.move(to: CGPoint(x: 0, y: top))
        border.addLine(to: CGPoint(x: size.width, y: top))
        context.stroke(border, with: .color(labelColor), lineWidth: 0.5)

        var grid = Path()
        var previous: CGFloat = 0
        let first = (start / spacing + 1) * spacing
        for frequency in stride(from: first, through: end, by: spacing) {
            let x = CGFloat(frequency - start) * scale
            let label = String(format: format, Double(frequency) / 1_000_000)
            let text = context.resolve(Text(verbatim: label).font(.custom("Monaco", fixedSize: 12)).foregroundColor(labelColor))
            let width = text.measure(in: CGSize(width: CGFloat.infinity, height: 20)).width
            if x + width < size.width && x - previous > 1.2 * width {
                context.draw(text, at: CGPoint(x: x, y: size.height - 1), anchor: .bottom)
                previous = x
            }

            for position in [x, x + CGFloat(spacing) * scale / 2] where position < size.width {
                grid.move(to: CGPoint(x: position, y: 0))
                grid.addLine(to: CGPoint(x: position, y: top))
            }
        }
        context.stroke(grid, with: .color(gridColor), lineWidth: 0.4)
    }

    private func drawBands(_ context: inout GraphicsContext, height: CGFloat, scale: CGFloat) {
        guard !bands.isEmpty else { return }
        // AppKit measured the marker height from the bottom of the spectrum.
        let y = height * 0.4
        var edges = Path()
        var markers = Path()
        var previousEnd = 0
        for band in bands {
            if band.startIsEdge || band.endIsEdge {
                if band.startIsEdge { addMarker(band.start, to: &edges, edge: true) }
                if band.endIsEdge { addMarker(band.end, to: &edges, edge: true) }
            } else {
                if band.start != previousEnd { addMarker(band.start, to: &markers, edge: false) }
                addMarker(band.end, to: &markers, edge: false)
                previousEnd = band.end
            }
        }
        context.stroke(edges, with: .color(edgeColor), lineWidth: 1)
        context.stroke(markers, with: .color(segmentColor), lineWidth: 1)

        for band in bands {
            let left = max(start, band.start)
            let right = min(end, band.end)
            let rect = CGRect(x: CGFloat(left - start) * scale, y: height - 31,
                              width: CGFloat(right - left) * scale, height: 10)
            context.fill(Path(rect), with: .color(band.color))
        }

        func addMarker(_ frequency: Int, to path: inout Path, edge: Bool) {
            let x = CGFloat(frequency - start) * scale
            path.move(to: CGPoint(x: x, y: height))
            path.addLine(to: CGPoint(x: x, y: edge ? y : y + 4))
            if edge {
                path.move(to: CGPoint(x: x - 6, y: y - 6))
                path.addLine(to: CGPoint(x: x + 6, y: y + 6))
                path.move(to: CGPoint(x: x + 6, y: y - 6))
                path.addLine(to: CGPoint(x: x - 6, y: y + 6))
            } else {
                path.addEllipse(in: CGRect(x: x - 6, y: y - 6, width: 12, height: 12))
            }
        }
    }
}
