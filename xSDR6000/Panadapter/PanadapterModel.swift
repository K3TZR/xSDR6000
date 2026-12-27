import Foundation
import Observation
import SwiftyUserDefaults
import xLib6000

struct PanadapterRange: Equatable {
    var start: Int { center - bandwidth / 2 }
    var end: Int { center + bandwidth / 2 }

    init(pan: Panadapter) {
        center = pan.center
        bandwidth = pan.bandwidth
    }

    let center: Int
    let bandwidth: Int

    init(drag: SpectrumDrag, width: CGFloat, pan: Panadapter) {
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

// One display range per panadapter, shared by the legends, flags and hit testing.
@MainActor @Observable
final class PanadapterModel: NSObject {
    private enum Change: Sendable {
        case frequency, levels, appearance, spectrum
    }

    let panadapter: Panadapter
    let radio: Radio
    private(set) var range: PanadapterRange
    private(set) var minimumDbm: CGFloat
    private(set) var maximumDbm: CGFloat
    private(set) var flags: [SliceId: SliceFlagModel] = [:]
    private(set) var notches: [ObjectIdentifier: Tnf] = [:]
    // KVO changes inside slices and TNFs don't change their dictionary identities.
    private(set) var frequencyRevision = 0
    private(set) var appearanceRevision = 0
    private(set) var spectrumRevision = 0
    @ObservationIgnored private var pendingZoom: PanadapterRange?
    @ObservationIgnored private var zoomTask: Task<Void, Never>?
    @ObservationIgnored private var settleTask: Task<Void, Never>?
    @ObservationIgnored private var refreshPending = false
    @ObservationIgnored private var observing = false
    @ObservationIgnored private var zooming = false
    @ObservationIgnored private var observations: [NSKeyValueObservation] = []
    @ObservationIgnored private var objectObservations: [ObjectIdentifier: [NSKeyValueObservation]] = [:]
    @ObservationIgnored private var preferences: [DefaultsDisposable] = []
    @ObservationIgnored private var onRemoval: (() -> Void)?
    @ObservationIgnored private let log: LogFunction

    init(params: Params) {
        panadapter = params.panadapter
        radio = params.radio
        range = PanadapterRange(pan: params.panadapter)
        minimumDbm = params.panadapter.minDbm
        maximumDbm = params.panadapter.maxDbm
        log = params.log
        super.init()
    }

    func start(onRemoval: @escaping () -> Void) {
        guard !observing else { return }
        observing = true
        self.onRemoval = onRemoval
        NCtr.makeObserver(self, with: #selector(removed), of: .panadapterWillBeRemoved, object: panadapter)
        NCtr.makeObserver(self, with: #selector(added), of: .sliceHasBeenAdded)
        NCtr.makeObserver(self, with: #selector(removed), of: .sliceWillBeRemoved)
        NCtr.makeObserver(self, with: #selector(added), of: .tnfHasBeenAdded)
        NCtr.makeObserver(self, with: #selector(removed), of: .tnfWillBeRemoved)
        observations = [
            watch(panadapter, \.center, .frequency),
            watch(panadapter, \.bandwidth, .frequency),
            watch(panadapter, \.minDbm, .levels),
            watch(panadapter, \.maxDbm, .levels),
            watch(panadapter, \.fillLevel, .spectrum),
            watch(radio, \.tnfsEnabled, .frequency)
        ]
        preferences = [
            Defaults.observe(\.dbLegend, options: [.new]) { [weak self] _ in self?.enqueue(.appearance) },
            Defaults.observe(\.marker, options: [.new]) { [weak self] _ in self?.enqueue(.appearance) },
            Defaults.observe(\.dbLegendSpacing, options: [.new]) { [weak self] _ in self?.enqueue(.appearance) },
            Defaults.observe(\.frequencyLegend, options: [.new]) { [weak self] _ in self?.enqueue(.appearance) },
            Defaults.observe(\.sliceActive, options: [.new]) { [weak self] _ in self?.enqueue(.appearance) },
            Defaults.observe(\.markersEnabled, options: [.new]) { [weak self] _ in self?.enqueue(.appearance) },
            Defaults.observe(\.markerSegment, options: [.new]) { [weak self] _ in self?.enqueue(.appearance) },
            Defaults.observe(\.markerEdge, options: [.new]) { [weak self] _ in self?.enqueue(.appearance) },
            Defaults.observe(\.sliceFilter, options: [.new]) { [weak self] _ in self?.enqueue(.appearance) },
            Defaults.observe(\.sliceInactive, options: [.new]) { [weak self] _ in self?.enqueue(.appearance) },
            Defaults.observe(\.tnfActive, options: [.new]) { [weak self] _ in self?.enqueue(.appearance) },
            Defaults.observe(\.tnfInactive, options: [.new]) { [weak self] _ in self?.enqueue(.appearance) },
            Defaults.observe(\.gridLine, options: [.new]) { [weak self] _ in self?.enqueue(.appearance) },
            Defaults.observe(\.spectrum, options: [.new]) { [weak self] _ in self?.enqueue(.spectrum) },
            Defaults.observe(\.spectrumBackground, options: [.new]) { [weak self] _ in self?.enqueue(.spectrum) }
        ]
        for slice in radio.slices.values { add(slice, activate: false) }
        for notch in radio.tnfs.values { add(notch) }
        refresh(.frequency)
        refresh(.levels)
        refresh(.spectrum)
    }

    func stop() {
        observing = false
        zoomTask?.cancel()
        settleTask?.cancel()
        zoomTask = nil
        settleTask = nil
        pendingZoom = nil
        onRemoval = nil
        NCtr.default.removeObserver(self)
        observations.removeAll()
        objectObservations.removeAll()
        preferences.removeAll()
        flags.removeAll()
        notches.removeAll()
        zooming = false
    }

    // Keep a single range for all overlays while the radio echoes earlier commands.
    func updateZoom(_ drag: SpectrumDrag, width: CGFloat) {
        guard observing, width > 0 else { return }
        settleTask?.cancel()
        let range = PanadapterRange(drag: drag, width: width, pan: panadapter)
        displayZoom(range)
        pendingZoom = range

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
        guard let pendingZoom else { return }
        self.pendingZoom = nil
        pendingZoom.send(to: panadapter)
    }

    func finishZoom() {
        guard observing else { return }
        zoomTask?.cancel()
        zoomTask = nil
        sendPendingZoom()
        settleTask?.cancel()
        settleTask = Task { [weak self] in
            // Allow in-flight status messages to settle before following the radio again.
            do { try await Task.sleep(for: .milliseconds(150)) } catch { return }
            self?.displayZoom(nil)
        }
    }

    func invalidateFrequency() {
        guard !refreshPending else { return }
        refreshPending = true
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(8)) { [weak self] in
            guard let self else { return }
            self.refreshPending = false
            if self.observing { self.frequencyRevision &+= 1 }
        }
    }

    private func displayZoom(_ requested: PanadapterRange?) {
        zooming = requested != nil
        range = requested ?? PanadapterRange(pan: panadapter)
    }

    func adjustLevel(upper: Bool, delta: CGFloat) {
        if upper { panadapter.maxDbm += delta } else { panadapter.minDbm += delta }
    }

    private func watch<Object: NSObject, Value>(_ object: Object, _ key: KeyPath<Object, Value>,
                                                _ change: Change) -> NSKeyValueObservation {
        object.observe(key) { [weak self] _, _ in self?.enqueue(change) }
    }

    // xLib6000 can deliver changes on its radio queues.
    private nonisolated func enqueue(_ change: Change) {
        DispatchQueue.main.async { [weak self] in self?.refresh(change) }
    }

    private func refresh(_ change: Change) {
        guard observing else { return }
        switch change {
        case .frequency:
            if !zooming {
                let latest = PanadapterRange(pan: panadapter)
                if range != latest { range = latest }
            }
            invalidateFrequency()
        case .appearance:
            appearanceRevision &+= 1
        case .spectrum:
            spectrumRevision &+= 1
        case .levels:
            minimumDbm = panadapter.minDbm
            maximumDbm = panadapter.maxDbm
        }
    }

    @objc private nonisolated func added(_ note: Notification) {
        // Only identifiers cross queues. Ignore stale notifications after an ID is reused.
        if let slice = note.object as? xLib6000.Slice {
            let id = slice.id
            let identity = ObjectIdentifier(slice)
            DispatchQueue.main.async { [weak self] in
                guard let self, let slice = self.radio.slices[id], ObjectIdentifier(slice) == identity else { return }
                self.add(slice, activate: true)
            }
        } else if let notch = note.object as? Tnf {
            let id = notch.id
            let identity = ObjectIdentifier(notch)
            DispatchQueue.main.async { [weak self] in
                guard let self, let notch = self.radio.tnfs[id], ObjectIdentifier(notch) == identity else { return }
                self.add(notch)
            }
        }
    }

    private func add(_ slice: xLib6000.Slice, activate: Bool) {
        guard observing, slice.panadapterId == panadapter.id, flags[slice.id]?.receiver.slice !== slice else { return }
        if let previous = flags[slice.id]?.receiver.slice {
            objectObservations[ObjectIdentifier(previous)] = nil
        }
        flags[slice.id] = SliceFlagModel(slice: slice, radio: radio)
        objectObservations[ObjectIdentifier(slice)] = [
            watch(slice, \.frequency, .frequency),
            watch(slice, \.filterHigh, .frequency),
            watch(slice, \.filterLow, .frequency),
            watch(slice, \.active, .frequency)
        ]
        log("Slice added: id = \(slice.id), pan = \(panadapter.id.hex)", .info, #function, #file, #line)
        if activate { activateSlice(slice) }
        refresh(.frequency)
    }

    private func add(_ notch: Tnf) {
        let id = ObjectIdentifier(notch)
        guard observing, notches[id] == nil else { return }
        notches[id] = notch
        objectObservations[id] = [
            watch(notch, \.frequency, .frequency),
            watch(notch, \.depth, .frequency),
            watch(notch, \.width, .frequency),
            watch(notch, \.permanent, .frequency)
        ]
        refresh(.frequency)
    }

    @objc private nonisolated func removed(_ note: Notification) {
        guard let object = note.object as? NSObject else { return }
        let id = ObjectIdentifier(object)
        let sliceID = (object as? xLib6000.Slice)?.id
        DispatchQueue.main.async { [weak self] in
            guard let self, self.observing else { return }
            if id == ObjectIdentifier(self.panadapter) {
                self.log("Panadapter will be removed: id = \(self.panadapter.id.hex)", .info, #function, #file, #line)
                self.onRemoval?()
                self.stop()
                return
            }
            guard self.objectObservations.removeValue(forKey: id) != nil else { return }
            if let sliceID {
                self.flags[sliceID] = nil
            } else {
                self.notches[id] = nil
            }
            self.refresh(.frequency)
        }
    }

    func activateSlice(_ slice: xLib6000.Slice) {
        radio.slices.values.forEach { $0.active = false }
        slice.active = true
    }

    func hitTestSlice(at frequency: CGFloat) -> xLib6000.Slice? {
        flags.values.lazy.map(\.receiver.slice).first { slice in
            let width = slice.filterHigh - slice.filterLow
            let offset = Int(frequency) - slice.frequency
            switch slice.mode {
            case "USB", "DIGU": return offset >= 0 && offset <= width
            case "LSB", "DIGL": return offset <= 0 && offset >= -width
            default: return abs(offset) <= width / 2
            }
        }
    }

    func hitTestTnf(at frequency: CGFloat) -> Tnf? {
        let minimum = range.bandwidth / 100
        return notches.values.first { abs($0.frequency - Int(frequency)) <= max(minimum, $0.width / 2) }
    }
}
