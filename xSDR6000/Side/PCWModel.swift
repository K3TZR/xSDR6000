//
//  PCWModel.swift
//  xSDR6000
//
//  Created by Douglas Adams on 5/15/16.
//  Copyright © 2016 Douglas Adams. All rights reserved.
//

import SwiftUI
import xLib6000

// Only edits from SwiftUI write to Transmit. KVO refreshes the displayed value.
@MainActor @Observable
final class PCWSetting<Value> {
    private let key: ReferenceWritableKeyPath<Transmit, Value>
    private let initial: Value
    private var value: Value
    private weak var source: Transmit?
    @ObservationIgnored private var observation: NSKeyValueObservation?

    init(_ key: ReferenceWritableKeyPath<Transmit, Value>, initial: Value) {
        self.key = key
        self.initial = initial
        value = initial
    }

    func connect(_ transmit: Transmit?) {
        source = transmit
        observation = transmit?.observe(key) { [weak self] _, _ in
            DispatchQueue.main.async { self?.refresh() }
        }
        refresh()
    }

    private func refresh() {
        value = source?[keyPath: key] ?? initial
    }

    var binding: Binding<Value> {
        Binding(get: { self.value }, set: { value in
            self.source?[keyPath: self.key] = value
            self.refresh()
        })
    }
}

@MainActor @Observable
final class PCWModel {
    private(set) var radio: Radio?
    private(set) var profile: Profile?
    private(set) var inputs = [String]()
    private(set) var names = [String]()
    private(set) var selection = ""
    @ObservationIgnored private var inputObservation: NSKeyValueObservation?
    @ObservationIgnored private var profileObservations = [NSKeyValueObservation]()

    let input = PCWSetting(\.micSelection, initial: "")
    let mic = PCWSetting(\.micLevel, initial: 0)
    let acc = PCWSetting(\.micAccEnabled, initial: false)
    let processor = PCWSetting(\.speechProcessorEnabled, initial: false)
    let intensity = PCWSetting(\.speechProcessorLevel, initial: 0)
    let dax = PCWSetting(\.daxEnabled, initial: false)
    let monitor = PCWSetting(\.txMonitorEnabled, initial: false)
    let gain = PCWSetting(\.txMonitorGainSb, initial: 0)

    func connect(_ radio: Radio?) {
        self.radio = radio
        let transmit = radio?.transmit
        input.connect(transmit)
        mic.connect(transmit)
        acc.connect(transmit)
        processor.connect(transmit)
        intensity.connect(transmit)
        dax.connect(transmit)
        monitor.connect(transmit)
        gain.connect(transmit)
        inputObservation = radio?.observe(\.micList) { [weak self] _, _ in
            DispatchQueue.main.async { self?.refreshInputs() }
        }
        refreshInputs()
        observeProfile(radio?.profiles[Profile.Group.mic.rawValue])
    }

    private func refreshInputs() {
        inputs = radio?.micList ?? []
    }

    func observeProfile(_ profile: Profile?) {
        profileObservations.removeAll()
        self.profile = profile
        if let profile {
            profileObservations = [
                profile.observe(\.list) { [weak self] _, _ in
                    DispatchQueue.main.async { self?.refreshProfile() }
                },
                profile.observe(\.selection) { [weak self] _, _ in
                    DispatchQueue.main.async { self?.refreshProfile() }
                }
            ]
        }
        refreshProfile()
    }

    private func refreshProfile() {
        names = profile?.list ?? []
        selection = profile?.selection ?? ""
    }

    func select(_ name: String) {
        guard names.contains(name), name != selection else { return }
        profile?.selection = name
        refreshProfile()
    }
}
