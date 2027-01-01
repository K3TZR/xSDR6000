// Coordinates waterfall rendering with changes to the radio display settings.

import AppKit
import MetalKit
import Observation
import SwiftUI
import xLib6000

struct WaterfallView: View {
    let model: WaterfallModel
    let panadapter: PanadapterModel
    let device: MTLDevice
    @AppStorage(AppPreferences.timeLegendSpacing.key) private var spacing = AppPreferences.timeLegendSpacing.defaultValue

    var body: some View {
        ZStack {
            MetalWaterfallView(params: model.params, device: device, band: model.band,
                               gradient: model.gradient, background: model.background, enabled: model.enabled,
                               secondsPerTick: max(1, Int(spacing) ?? 5))
                .allowsHitTesting(false)

            SpectrumInteractions(model: panadapter, isWaterfall: true)
                .modifier(SpectrumDoubleClick(model: panadapter, isWaterfall: true))
        }
        .overlay(alignment: .trailing) {
            if model.enabled {
                WaterfallTimeView(spacing: $spacing)
            }
        }
        .clipped()
    }
}

// Only display settings enter Observation. Waterfall frames go directly to Metal.
@MainActor @Observable
final class WaterfallModel: NSObject {
    private enum Change: Sendable {
        case band, gradient, background, enabled
    }

    let params: Params
    private(set) var band: String
    private(set) var gradient: WaterfallGradient
    private(set) var background: NSColor
    private(set) var enabled: Bool

    @ObservationIgnored private var observations: [NSKeyValueObservation] = []
    @ObservationIgnored private var preferences: [PreferenceObservation] = []

    init(params: Params) {
        self.params = params
        band = params.panadapter.band
        gradient = WaterfallGradient(index: params.waterfall.gradientIndex)
        background = UserDefaults.standard[AppPreferences.spectrumBackground]
        enabled = UserDefaults.standard[AppPreferences.waterfallEnabled]
        super.init()
    }

    func start() {
        guard observations.isEmpty else { return }
        observations = [
            params.panadapter.observe(\.band) { [weak self] _, _ in self?.enqueue(.band) },
            params.waterfall.observe(\.gradientIndex) { [weak self] _, _ in self?.enqueue(.gradient) }
        ]
        preferences = [
            PreferenceObservation([AppPreferences.spectrumBackground.key]) { [weak self] in self?.enqueue(.background) },
            PreferenceObservation([AppPreferences.waterfallEnabled.key]) { [weak self] in self?.enqueue(.enabled) }
        ]
        refresh(.band)
        refresh(.gradient)
        refresh(.background)
        refresh(.enabled)
    }

    func stop() {
        observations.removeAll()
        preferences.removeAll()
    }

    private nonisolated func enqueue(_ change: Change) {
        DispatchQueue.main.async { [weak self] in self?.refresh(change) }
    }

    private func refresh(_ change: Change) {
        guard !observations.isEmpty else { return }
        switch change {
        case .band:
            band = params.panadapter.band
        case .gradient:
            gradient = WaterfallGradient(index: params.waterfall.gradientIndex)
        case .background:
            background = UserDefaults.standard[AppPreferences.spectrumBackground]
        case .enabled:
            enabled = UserDefaults.standard[AppPreferences.waterfallEnabled]
        }
    }
}
