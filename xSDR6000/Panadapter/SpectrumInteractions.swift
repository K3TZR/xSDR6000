// Converts pointer drags and scroll wheel movement into frequency adjustments.

import SwiftUI
import xLib6000

extension PanadapterRange {
    func frequency(at x: CGFloat, width: CGFloat) -> Int? {
        guard width > 0, x >= 0, x <= width, end > start else { return nil }
        return start + Int(x / width * CGFloat(end - start))
    }
}

// The bridge spans both panes below the flags and button panel.
struct SpectrumWheelBridge: NSViewRepresentable {
    let model: PanadapterModel

    func makeNSView(context: Context) -> WheelView {
        let view = WheelView()
        view.tuningModel = model
        return view
    }

    func updateNSView(_ view: WheelView, context: Context) {
        view.tuningModel = model
    }

    final class WheelView: NSView {
        weak var tuningModel: PanadapterModel?

        override func hitTest(_ point: NSPoint) -> NSView? {
            // Let clicks, drags, and cursor tracking reach the underlying split view.
            guard NSApp.currentEvent?.type == .scrollWheel else { return nil }
            return super.hitTest(point)
        }

        override func scrollWheel(with event: NSEvent) {
            let shift = event.modifierFlags.contains(.shift)
            // AppKit maps vertical mouse-wheel ticks to the horizontal axis with Shift.
            let delta = shift && event.deltaY == 0 ? event.deltaX : event.deltaY
            guard let tuningModel, delta != 0 else {
                super.scrollWheel(with: event)
                return
            }
            let increasing = (delta > 0) != event.isDirectionInvertedFromDevice
            FrequencyTuning(model: tuningModel, width: bounds.width).scroll(
                increasing: increasing, shift: shift, option: event.modifierFlags.contains(.option)
            )
        }
    }
}

struct SpectrumDrag {
    enum Target {
        case frequency, spectrum
        case slice(xLib6000.Slice)
        case tnf(Tnf)

        @MainActor var cursor: NSCursor {
            switch self {
            case .slice(let slice): slice.locked ? .crosshair : .closedHand
            case .tnf: .crosshair
            case .frequency, .spectrum: .resizeLeftRight
            }
        }
    }

    let target: Target
    let original: CGPoint
    let percent: CGFloat
    let frequency: CGFloat
    let initialBandwidth: Int
    var previous: CGPoint
    var current: CGPoint

    @MainActor
    init?(origin: CGPoint, width: CGFloat, model: PanadapterModel) {
        let range = model.range
        guard width > 0, range.end > range.start else { return nil }
        original = origin
        current = origin
        previous = origin
        percent = origin.x / width
        initialBandwidth = range.bandwidth
        frequency = CGFloat(range.start) + percent * CGFloat(initialBandwidth)
        if origin.y < FrequencyLegendView.stripHeight {
            target = .frequency
        } else if let slice = model.hitTestSlice(at: frequency) {
            target = .slice(slice)
        } else if let notch = model.hitTestTnf(at: frequency) {
            target = .tnf(notch)
        } else {
            target = .spectrum
        }
    }
}

@MainActor
struct FrequencyTuning {
    let model: PanadapterModel
    private var pan: Panadapter { model.panadapter }
    let width: CGFloat

    func apply(_ drag: SpectrumDrag) {
        let bandwidth = pan.bandwidth
        guard width > 0, bandwidth > 1, drag.current != drag.previous else { return }
        let start = pan.center - bandwidth / 2
        let end = pan.center + bandwidth / 2
        let hzPerPoint = CGFloat(end - start) / width
        let horizontalDelta = drag.current.x - drag.previous.x
        let verticalDelta = drag.current.y - drag.previous.y
        let filterDelta = Int(verticalDelta * CGFloat(bandwidth) * 0.001)

        switch drag.target {
        case .frequency:
            model.updateZoom(drag, width: width)
        case .spectrum:
            pan.center -= Int(horizontalDelta * hzPerPoint)
        case .tnf(let tnf):
            if abs(horizontalDelta) > abs(verticalDelta) {
                tnf.frequency = Int(drag.current.x * hzPerPoint) + start
            } else {
                tnf.width += filterDelta
            }
        case .slice(let slice):
            if abs(horizontalDelta) > abs(verticalDelta) {
                let increment = Int(horizontalDelta * hzPerPoint)
                tune(slice, by: increment)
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
        }
    }

    func doubleClick(at x: CGFloat) {
        guard let frequency = model.range.frequency(at: x, width: width) else { return }
        if let slice = model.hitTestSlice(at: CGFloat(frequency)) {
            model.activateSlice(slice)
        } else if let slice = model.radio.findActiveSlice(on: pan.id), slice.step > 0 {
            slice.frequency = Self.nearestStep(frequency, step: slice.step)
        }
        model.invalidateFrequency()
    }

    static func nearestStep(_ frequency: Int, step: Int) -> Int {
        guard step > 0 else { return frequency }
        return Int((Double(frequency) / Double(step)).rounded()) * step
    }

    func scroll(increasing: Bool, shift: Bool, option: Bool) {
        guard let slice = model.radio.findActiveSlice(on: pan.id) else { return }
        let step: Int
        switch (shift, option) {
        case (true, true): step = 1
        case (true, false): step = 100
        case (false, true): step = 10
        default: step = slice.step
        }
        guard step > 0 else { return }
        let remainder = slice.frequency % step
        let increment = increasing ? step - remainder : (remainder == 0 ? -step : -remainder)
        tune(slice, by: increment)
        model.invalidateFrequency()
    }

    private func tune(_ slice: xLib6000.Slice, by increment: Int) {
        guard increment != 0 else { return }
        slice.frequency += increment
        let center = (2 * slice.frequency + slice.filterHigh + slice.filterLow) / 2
        let margin = pan.bandwidth / 10
        let range = model.range
        let nearEdge = increment > 0 ? center > range.end - margin : center + increment < range.start + margin
        if nearEdge { pan.center += increment }
    }
}

// Attach above both legend layers so the dBm strip accepts double clicks too.
struct SpectrumDoubleClick: ViewModifier {
    let model: PanadapterModel
    let isWaterfall: Bool

    func body(content: Content) -> some View {
        GeometryReader { geometry in
            content.simultaneousGesture(SpatialTapGesture(count: 2).onEnded { tap in
                let size = geometry.size
                guard isWaterfall || size.height - tap.location.y >= FrequencyLegendView.stripHeight else { return }
                FrequencyTuning(model: model, width: size.width).doubleClick(at: tap.location.x)
            })
        }
    }
}

struct SpectrumInteractions: View {
    let model: PanadapterModel
    let isWaterfall: Bool
    @GestureState private var dragging = false
    @State private var drag: SpectrumDrag?

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            SpectrumMenuSurface(model: model, width: size.width) { location in
                guard drag == nil else { return }
                updateCursor(at: location, size: size)
            }
                .gesture(dragGesture(size: size))
        }
        .onChange(of: dragging) { _, active in
            if !active { finishDrag() }
        }
        .onDisappear {
            finishDrag()
            clearHand()
        }
    }

    private func dragStart(at location: CGPoint, size: CGSize) -> SpectrumDrag? {
        // Both panes use positive vertical deltas for upward filter adjustments.
        let origin = CGPoint(x: location.x, y: size.height - location.y)
        if isWaterfall, origin.y >= FrequencyLegendView.stripHeight,
           origin.x >= size.width - DbLegendView.stripWidth { return nil }
        return SpectrumDrag(origin: origin, width: size.width, model: model)
    }

    private func updateCursor(at location: CGPoint?, size: CGSize) {
        if let location, CGRect(origin: .zero, size: size).contains(location),
           case .slice(let slice) = dragStart(at: location, size: size)?.target, !slice.locked {
            NSCursor.openHand.set()
        } else {
            clearHand()
        }
    }

    private func clearHand() {
        if NSCursor.current == .openHand { NSCursor.arrow.set() }
    }

    private func dragGesture(size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 3)
            .updating($dragging) { _, active, _ in active = true }
            .onChanged { updateDrag($0, size: size) }
            .onEnded {
                updateDrag($0, size: size)
                finishDrag()
                updateCursor(at: $0.location, size: size)
            }
    }

    private func updateDrag(_ value: DragGesture.Value, size: CGSize) {
        if drag == nil {
            guard let start = dragStart(at: value.startLocation, size: size) else { return }
            clearHand()
            start.target.cursor.push()
            drag = start
        }
        guard var current = drag else { return }
        current.previous = current.current
        current.current = CGPoint(x: value.location.x, y: size.height - value.location.y)
        guard current.current != current.previous else { return }
        drag = current
        FrequencyTuning(model: model, width: size.width).apply(current)
    }

    private func finishDrag() {
        guard let drag else { return }
        if case .frequency = drag.target { model.finishZoom() }
        NSCursor.pop()
        self.drag = nil
    }
}

// Keep pointer tracking local so mouse movement doesn't redraw the spectrum.
private struct SpectrumMenuSurface: View {
    let model: PanadapterModel
    let width: CGFloat
    let hover: (CGPoint?) -> Void
    @State private var pointerX: CGFloat?

    var body: some View {
        Color.clear
            .contentShape(Rectangle())
            .onContinuousHover { phase in
                switch phase {
                case .active(let location):
                    pointerX = location.x
                    hover(location)
                case .ended:
                    hover(nil)
                }
            }
            .contextMenu {
                if let pointerX, let frequency = model.range.frequency(at: pointerX, width: width) {
                    SpectrumMenu(model: model, frequency: frequency)
                }
            }
    }
}

private struct SpectrumMenu: View {
    let model: PanadapterModel
    let frequency: Int

    var body: some View {
        let tolerance = model.range.bandwidth / 100
        if let slice = model.radio.findSlice(on: model.panadapter.id, at: frequency, width: tolerance) {
            Button("Remove Slice") { slice.remove() }
        } else {
            Button("Create Slice") {
                model.radio.requestSlice(panadapter: model.panadapter, frequency: frequency)
            }
        }
        if let notch = model.radio.findTnf(at: frequency, minWidth: tolerance) {
            Divider()
            Text(verbatim: notch.frequency.hzToMhz + " MHz")
            Text("Width: \(notch.width) Hz")
            Button("Remove Tnf") { notch.remove() }
            Divider()
            Toggle("Permanent", isOn: Binding(get: { notch.permanent }, set: { notch.permanent = $0 }))
            Picker("Depth", selection: Binding(get: { notch.depth }, set: { notch.depth = $0 })) {
                Text("Normal").tag(Tnf.Depth.normal.rawValue)
                Text("Deep").tag(Tnf.Depth.deep.rawValue)
                Text("Very Deep").tag(Tnf.Depth.veryDeep.rawValue)
            }
            .pickerStyle(.inline)
        } else {
            Button("Create Tnf") { model.radio.requestTnf(at: frequency) }
        }
    }
}
