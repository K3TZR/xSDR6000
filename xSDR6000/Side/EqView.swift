//
//  EqView.swift
//  xSDR6000
//
//  Created by Douglas Adams on 5/1/16.
//  Copyright © 2016 Douglas Adams. All rights reserved.
//

// Applies the band sliders to the selected receive or transmit equalizer.

import SwiftUI
import xLib6000

struct EqView: View {
    let model: EqModel
    @AppStorage(AppPreferences.eqRxSelected.key) private var receive = AppPreferences.eqRxSelected.defaultValue

    var body: some View {
        VStack(spacing: 0) {
            Divider()
            HStack(spacing: 0) {
                VStack {
                    Text("Hz")
                    Text("+10dB")
                    Spacer()
                    Toggle("ON", isOn: Binding(get: { model.enabled }, set: model.setEnabled))
                    Toggle("RX", isOn: Binding(get: { receive }, set: { _ in receive = true }))
                    Toggle("TX", isOn: Binding(get: { !receive }, set: { _ in receive = false }))
                    Spacer()
                    Text("-10dB")
                }
                .toggleStyle(.button)
                .frame(width: 52)

                ForEach(EqBand.all) { band in
                    VStack {
                        Text(band.id)
                        EqSlider(level: model.levels[band.id] ?? 0) {
                            model.setLevel($0, for: band)
                        }
                        .accessibilityLabel("\(band.id) Hz")
                        .frame(height: 140)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 164)
            .padding(.horizontal, 8)
            .frame(maxHeight: .infinity)
            Divider()
        }
        .font(.system(size: 12))
        .controlSize(.small)
        .disabled(!model.connected)
        .onChange(of: receive, initial: true) { _, value in
            model.select(receive: value)
        }
    }
}

private struct EqSlider: View {
    let level: Int
    let onChange: (Int) -> Void

    var body: some View {
        Slider(value: Binding(
            get: { Double(min(10, max(-10, level))) },
            set: { onChange(Int($0.rounded())) }
        ), in: -10...10, step: 2)
        .frame(width: 140)
        .rotationEffect(.degrees(-90))
        .frame(width: 24, height: 140)
        .accessibilityValue("\(level) dB")
    }
}

// MARK: - Equalizer model

struct EqBand: Identifiable {
    let id: String
    let level: ReferenceWritableKeyPath<Equalizer, Int>

    static let all = [
        EqBand(id: "63", level: \.level63Hz),
        EqBand(id: "125", level: \.level125Hz),
        EqBand(id: "250", level: \.level250Hz),
        EqBand(id: "500", level: \.level500Hz),
        EqBand(id: "1k", level: \.level1000Hz),
        EqBand(id: "2k", level: \.level2000Hz),
        EqBand(id: "4k", level: \.level4000Hz),
        EqBand(id: "8k", level: \.level8000Hz)
    ]
}

@MainActor @Observable
final class EqModel {
    private var receiveEqualizer: Equalizer?
    private var transmitEqualizer: Equalizer?
    private var selected: Equalizer? { receive ? receiveEqualizer : transmitEqualizer }
    @ObservationIgnored private var observations = [NSKeyValueObservation]()

    private var receive = AppPreferences.eqRxSelected.defaultValue
    private(set) var enabled = false
    private(set) var levels = [String: Int]()
    var connected: Bool { receiveEqualizer != nil && transmitEqualizer != nil }

    func connect(_ radio: Radio?) {
        receiveEqualizer = radio?.equalizers[.rxsc]
        transmitEqualizer = radio?.equalizers[.txsc]
        observeSelection()
    }

    func select(receive: Bool) {
        guard self.receive != receive else { return }
        self.receive = receive
        observeSelection()
    }

    func setEnabled(_ value: Bool) {
        selected?.eqEnabled = value
        refresh()
    }

    func setLevel(_ value: Int, for band: EqBand) {
        selected?[keyPath: band.level] = value
        refresh()
    }

    private func observeSelection() {
        observations.removeAll()
        defer { refresh() }
        guard let selected else { return }
        observations = EqBand.all.map { band in
            selected.observe(band.level) { [weak self] _, _ in
                DispatchQueue.main.async { self?.refresh() }
            }
        }
        observations.append(selected.observe(\.eqEnabled) { [weak self] _, _ in
            DispatchQueue.main.async { self?.refresh() }
        })
    }

    // Always read the current selection, even for callbacks queued before a switch.
    private func refresh() {
        enabled = selected?.eqEnabled ?? false
        levels = Dictionary(uniqueKeysWithValues: EqBand.all.map {
            ($0.id, selected?[keyPath: $0.level] ?? 0)
        })
    }
}
