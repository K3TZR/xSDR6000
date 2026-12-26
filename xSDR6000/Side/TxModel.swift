//
//  TxModel.swift
//  xSDR6000
//
//  Created by Douglas Adams on 8/31/18.
//  Copyright © 2018 Douglas Adams. All rights reserved.
//

import SwiftUI
import xLib6000

@MainActor @Observable
final class TxModel {
    private(set) var radio: Radio?
    private(set) var profile: Profile?
    private(set) var names = [String]()
    private(set) var selection = ""
    private(set) var tune = false
    private(set) var mox = false
    private(set) var tuning = false
    private(set) var memories = false
    private(set) var status = ""
    private(set) var rfPower = 0
    private(set) var tunePower = 0
    private(set) var maximum = 0
    private(set) var canChangePower = false
    @ObservationIgnored private var observations = [NSKeyValueObservation]()
    @ObservationIgnored private var profileObservations = [NSKeyValueObservation]()

    func connect(_ radio: Radio?) {
        observations.removeAll()
        self.radio = radio
        observeProfile(radio?.profiles[Profile.Group.tx.rawValue])
        if let radio {
            observe(radio, \.mox)
            if let tx = radio.transmit {
                observe(tx, \.tune)
                observe(tx, \.tunePower)
                observe(tx, \.rfPower)
                observe(tx, \.maxPowerLevel)
                observe(tx, \.txRfPowerChanges)
            }
            if let atu = radio.atu {
                observe(atu, \.status)
                observe(atu, \.enabled)
                observe(atu, \.memoriesEnabled)
                observe(atu, \.usingMemory)
            }
        }
        refresh()
    }

    private func observe<Source: NSObject, Value>(_ source: Source, _ key: KeyPath<Source, Value>) {
        observations.append(source.observe(key) { [weak self] _, _ in
            DispatchQueue.main.async { self?.refresh() }
        })
    }

    // KVO callbacks can arrive after a reconnect. Read only the current radio.
    private func refresh() {
        let tx = radio?.transmit
        mox = radio?.mox ?? false
        tune = tx?.tune ?? false
        rfPower = tx?.rfPower ?? 0
        tunePower = tx?.tunePower ?? 0
        maximum = min(100, max(0, tx?.maxPowerLevel ?? 0))
        canChangePower = tx?.txRfPowerChanges == true && maximum > 0
        let atu = radio?.atu
        memories = atu?.memoriesEnabled ?? false
        let result = atu?.status ?? ""
        tuning = result == "Tuning" || result == "Success" || (result.isEmpty && atu?.enabled == true)
        status = result == "Success" && atu?.usingMemory == true ? "Success Mem" : result
    }

    func setPower(_ value: Int, for key: ReferenceWritableKeyPath<Transmit, Int>) {
        guard let tx = radio?.transmit, tx.txRfPowerChanges,
              (0...100).contains(value), value <= tx.maxPowerLevel else { return }
        tx[keyPath: key] = value
        refresh()
    }

    func setTune(_ value: Bool) {
        radio?.transmit?.tune = value
        refresh()
    }

    func setMox(_ value: Bool) {
        radio?.mox = value
        refresh()
    }

    func setTuner(_ value: Bool) {
        guard let atu = radio?.atu else { return }
        if value {
            atu.start()
        } else {
            atu.bypass()
        }
        tuning = value
    }

    func setMemories(_ value: Bool) {
        radio?.atu?.memoriesEnabled = value
        refresh()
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
