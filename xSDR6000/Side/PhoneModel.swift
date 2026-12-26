//
//  PhoneModel.swift
//  xSDR6000
//
//  Created by Douglas Adams on 5/16/16.
//  Copyright © 2016 Douglas Adams. All rights reserved.
//

import SwiftUI
import xLib6000

@MainActor @Observable
final class PhoneModel {
    private typealias Values<T> = [ReferenceWritableKeyPath<Transmit, T>: T]

    private var transmit: Transmit?
    @ObservationIgnored private var observations = [NSKeyValueObservation]()
    private var levels = [ReferenceWritableKeyPath<Transmit, Int>: Int]()
    private var switches = [ReferenceWritableKeyPath<Transmit, Bool>: Bool]()
    var connected: Bool { transmit != nil }

    func connect(_ transmit: Transmit?) {
        observations.removeAll()
        self.transmit = transmit
        levels.removeAll()
        switches.removeAll()
        guard let transmit else { return }
        observe(transmit, [\.carrierLevel, \.voxLevel, \.voxDelay, \.companderLevel,
                           \.txFilterLow, \.txFilterHigh], storingIn: \.levels)
        observe(transmit, [\.voxEnabled, \.companderEnabled, \.micBiasEnabled,
                           \.metInRxEnabled, \.micBoostEnabled], storingIn: \.switches)
    }

    private func observe<Value>(_ source: Transmit,
                                _ keys: [ReferenceWritableKeyPath<Transmit, Value>],
                                storingIn values: ReferenceWritableKeyPath<PhoneModel, Values<Value>>) {
        for key in keys {
            observations.append(source.observe(key) { [weak self] _, _ in
                DispatchQueue.main.async {
                    guard let self, let current = self.transmit else { return }
                    self[keyPath: values][key] = current[keyPath: key]
                }
            })
            self[keyPath: values][key] = source[keyPath: key]
        }
    }

    func level(_ key: ReferenceWritableKeyPath<Transmit, Int>) -> Binding<Int> {
        Binding(get: { self.levels[key] ?? 0 }, set: { value in
            guard let transmit = self.transmit else { return }
            transmit[keyPath: key] = value
            // The radio library constrains each filter edge against the other.
            self.levels[key] = transmit[keyPath: key]
        })
    }

    func toggle(_ key: ReferenceWritableKeyPath<Transmit, Bool>) -> Binding<Bool> {
        Binding(get: { self.switches[key] ?? false }, set: { value in
            guard let transmit = self.transmit else { return }
            transmit[keyPath: key] = value
            self.switches[key] = transmit[keyPath: key]
        })
    }
}
