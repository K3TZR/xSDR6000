//
//  CWView.swift
//  xSDR6000
//
//  Created by Douglas Adams on 5/15/16.
//  Copyright © 2016 Douglas Adams. All rights reserved.
//

// Groups keyer, break-in, and sidetone controls for operating in CW mode.

import SwiftUI
import xLib6000

struct CWView: View {
    let model: CWModel

    var body: some View {
        VStack(spacing: 9) {
            CWRow(title: "Delay", value: model.delayValue)
            CWRow(title: "Speed", value: model.speedValue)
            CWRow(title: "Sidetone", value: model.gainValue, enabled: model.sidetoneEnabled)
            HStack(spacing: 4) {
                Spacer()
                Text("L")
                CWSlider(title: "Sidetone pan", value: model.panValue)
                    .frame(width: 130)
                Text("R")
            }
            HStack(spacing: 8) {
                Toggle("Break In", isOn: model.breakInEnabled)
                Toggle("Iambic", isOn: model.iambicEnabled)
                Spacer(minLength: 0)
                Text("Pitch")
                TextField("Pitch", value: model.pitchValue, format: .number.grouping(.never))
                    .frame(width: 50)
                Stepper("Pitch", value: model.pitchValue, in: 0...2000, step: 10)
                    .labelsHidden()
            }
        }
        .padding(.horizontal, 16)
        .toggleStyle(.button)
        .controlSize(.small)
        .disabled(!model.connected)
    }
}

private struct CWRow: View {
    let title: LocalizedStringKey
    @Binding var value: Int
    var enabled: Binding<Bool>?

    var body: some View {
        HStack(spacing: 12) {
            if let enabled {
                Toggle(title, isOn: enabled).frame(width: 72)
            } else {
                Text(title).frame(width: 72, alignment: .leading)
            }
            TextField(title, value: $value, format: .number.grouping(.never))
                .frame(width: 44)
            CWSlider(title: title, value: $value)
        }
        .frame(height: 24)
    }
}

private struct CWSlider: View {
    let title: LocalizedStringKey
    @Binding var value: Int

    var body: some View {
        Slider(value: Binding(
            get: { Double(min(100, max(0, value))) },
            set: { value = Int($0.rounded()) }
        ), in: 0...100) {
            Text(title)
        }
        .labelsHidden()
        .accessibilityValue(Text(verbatim: String(value)))
    }
}

// MARK: - CW model

@MainActor @Observable
final class CWModel {
    private var transmit: Transmit?
    @ObservationIgnored private var observations = [NSKeyValueObservation]()
    var connected: Bool { transmit != nil }

    private var delay = 0
    private var speed = 0
    private var gain = 0
    private var pan = 50
    private var pitch = 0
    private var breakIn = false
    private var iambic = false
    private var sidetone = false

    func connect(_ transmit: Transmit?) {
        observations.removeAll()
        self.transmit = transmit
        guard let transmit else { return }
        observe(transmit, \.cwBreakInDelay, \.delay)
        observe(transmit, \.cwSpeed, \.speed)
        observe(transmit, \.txMonitorGainCw, \.gain)
        observe(transmit, \.txMonitorPanCw, \.pan)
        observe(transmit, \.cwPitch, \.pitch)
        observe(transmit, \.cwBreakInEnabled, \.breakIn)
        observe(transmit, \.cwIambicEnabled, \.iambic)
        observe(transmit, \.cwSidetoneEnabled, \.sidetone)
    }

    private func observe<Value>(_ source: Transmit, _ key: KeyPath<Transmit, Value>,
                                _ local: ReferenceWritableKeyPath<CWModel, Value>) {
        let refresh: @MainActor @Sendable () -> Void = { [weak self] in
            guard let self, let current = self.transmit else { return }
            self[keyPath: local] = current[keyPath: key]
        }
        observations.append(source.observe(key) { _, _ in
            DispatchQueue.main.async(execute: refresh)
        })
        self[keyPath: local] = source[keyPath: key]
    }

    // Only user edits write to the radio. KVO updates the local values directly.
    private func binding<Value>(_ local: ReferenceWritableKeyPath<CWModel, Value>,
                                _ key: ReferenceWritableKeyPath<Transmit, Value>) -> Binding<Value> {
        Binding(get: { self[keyPath: local] }, set: { value in
            guard let transmit = self.transmit else { return }
            transmit[keyPath: key] = value
            self[keyPath: local] = transmit[keyPath: key]
        })
    }

    var delayValue: Binding<Int> { binding(\.delay, \.cwBreakInDelay) }
    var speedValue: Binding<Int> { binding(\.speed, \.cwSpeed) }
    var gainValue: Binding<Int> { binding(\.gain, \.txMonitorGainCw) }
    var panValue: Binding<Int> { binding(\.pan, \.txMonitorPanCw) }
    var pitchValue: Binding<Int> { binding(\.pitch, \.cwPitch) }
    var breakInEnabled: Binding<Bool> { binding(\.breakIn, \.cwBreakInEnabled) }
    var iambicEnabled: Binding<Bool> { binding(\.iambic, \.cwIambicEnabled) }
    var sidetoneEnabled: Binding<Bool> { binding(\.sidetone, \.cwSidetoneEnabled) }
}
