//
//  CWModel.swift
//  xSDR6000
//
//  Created by Douglas Adams on 5/15/16.
//  Copyright © 2016 Douglas Adams. All rights reserved.
//

import SwiftUI
import xLib6000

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
        observations.append(source.observe(key) { [weak self] _, _ in
            DispatchQueue.main.async {
                guard let self, let current = self.transmit else { return }
                self[keyPath: local] = current[keyPath: key]
            }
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
