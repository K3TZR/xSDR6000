import AppKit
import Observation
import SwiftyUserDefaults
import xLib6000

// Only display settings enter Observation. Waterfall frames go directly to Metal.
@MainActor @Observable
final class WaterfallModel: NSObject {
    private enum Change: Sendable {
        case band, gradient, background, enabled, removed
    }

    let params: Params
    private(set) var band: String
    private(set) var gradient: WaterfallGradient
    private(set) var background: NSColor
    private(set) var enabled: Bool

    @ObservationIgnored private var observations: [NSKeyValueObservation] = []
    @ObservationIgnored private var preferences: [DefaultsDisposable] = []
    @ObservationIgnored private var onRemoval: (() -> Void)?

    init(params: Params) {
        self.params = params
        band = params.panadapter.band
        gradient = WaterfallGradient(index: params.waterfall.gradientIndex)
        background = Defaults.spectrumBackground
        enabled = Defaults.waterfallEnabled
        super.init()
    }

    func start(onRemoval: @escaping () -> Void) {
        guard self.onRemoval == nil else { return }
        self.onRemoval = onRemoval
        NCtr.makeObserver(self, with: #selector(waterfallRemoved), of: .waterfallWillBeRemoved,
                          object: params.waterfall)
        observations = [
            params.panadapter.observe(\.band) { [weak self] _, _ in self?.enqueue(.band) },
            params.waterfall.observe(\.gradientIndex) { [weak self] _, _ in self?.enqueue(.gradient) }
        ]
        preferences = [
            Defaults.observe(\.spectrumBackground, options: [.new]) { [weak self] _ in self?.enqueue(.background) },
            Defaults.observe(\.waterfallEnabled, options: [.new]) { [weak self] _ in self?.enqueue(.enabled) }
        ]
        refresh(.band)
        refresh(.gradient)
        refresh(.background)
        refresh(.enabled)
    }

    func stop() {
        onRemoval = nil
        NCtr.default.removeObserver(self)
        observations.removeAll()
        preferences.removeAll()
    }

    @objc private nonisolated func waterfallRemoved(_ note: Notification) {
        enqueue(.removed)
    }

    private nonisolated func enqueue(_ change: Change) {
        DispatchQueue.main.async { [weak self] in self?.refresh(change) }
    }

    private func refresh(_ change: Change) {
        guard let onRemoval else { return }
        switch change {
        case .band:
            band = params.panadapter.band
        case .gradient:
            gradient = WaterfallGradient(index: params.waterfall.gradientIndex)
        case .background:
            background = Defaults.spectrumBackground
        case .enabled:
            enabled = Defaults.waterfallEnabled
        case .removed:
            params.log("Waterfall will be removed: id = \(params.waterfall.id.hex)", .info, #function, #file, #line)
            stop()
            onRemoval()
        }
    }
}
