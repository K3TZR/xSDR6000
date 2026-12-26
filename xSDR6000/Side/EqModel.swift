//
//  EqModel.swift
//  xSDR6000
//
//  Created by Douglas Adams on 5/1/16.
//  Copyright © 2016 Douglas Adams. All rights reserved.
//

import SwiftUI
import xLib6000
import SwiftyUserDefaults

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
    private var rx: Equalizer?
    private var tx: Equalizer?
    private var selected: Equalizer? { receive ? rx : tx }
    @ObservationIgnored private var observations = [NSKeyValueObservation]()

    private(set) var receive = Defaults.eqRxSelected
    private(set) var enabled = false
    private(set) var levels = [String: Int]()
    var connected: Bool { rx != nil && tx != nil }

    func connect(_ radio: Radio?) {
        rx = radio?.equalizers[.rxsc]
        tx = radio?.equalizers[.txsc]
        observeSelection()
    }

    func select(receive: Bool) {
        guard self.receive != receive else { return }
        self.receive = receive
        Defaults.eqRxSelected = receive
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
