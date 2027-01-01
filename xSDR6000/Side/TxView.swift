//
//  TxView.swift
//  xSDR6000
//
//  Created by Douglas Adams on 8/31/18.
//  Copyright © 2018 Douglas Adams. All rights reserved.
//

// Groups power and profile selection with transmit, tune, and antenna tuner controls.

import SwiftUI
import xLib6000

struct TxView: View {
    let model: TxModel

    var body: some View {
        VStack(spacing: 7) {
            TxPowerRow(title: "RF Power", value: model.rfPower, maximum: model.maximum) {
                model.setPower($0, for: \.rfPower)
            }
            .disabled(!model.canChangePower)
            TxPowerRow(title: "Tune Power", value: model.tunePower, maximum: model.maximum) {
                model.setPower($0, for: \.tunePower)
            }
            .disabled(!model.canChangePower)
            HStack {
                TxProfileRow(model: model, profile: model.profile)
                    .id(model.profile.map(ObjectIdentifier.init))
                    .disabled(model.profile == nil)
                Text(verbatim: model.status)
                    .lineLimit(1)
                    .frame(width: 112)
            }
            HStack {
                Toggle("TUNE", isOn: Binding(get: { model.tune }, set: model.setTune))
                    .disabled(model.radio?.transmit == nil)
                Spacer()
                Toggle("MOX", isOn: Binding(get: { model.mox }, set: model.setMox))
                Spacer()
                Toggle("ATU", isOn: Binding(get: { model.tuning }, set: model.setTuner))
                    .disabled(model.radio?.atu == nil)
                Spacer()
                Toggle("MEM", isOn: Binding(get: { model.memories }, set: model.setMemories))
                    .disabled(model.radio?.atu == nil)
            }
            .toggleStyle(.button)
        }
        .padding(.horizontal, 10)
        .controlSize(.small)
        .disabled(model.radio == nil)
        .contentShape(Rectangle())
        .contextMenu {
            Button("Clear Memories", role: .destructive) { model.radio?.atu?.clear() }
                .disabled(model.radio?.atu == nil)
        }
    }
}

private struct TxPowerRow: View {
    let title: LocalizedStringKey
    let value: Int
    let maximum: Int
    let setPower: (Int) -> Void

    var body: some View {
        HStack(spacing: 5) {
            Text(title).frame(width: 75, alignment: .leading)
            Text(value, format: .number).monospacedDigit().frame(width: 26)
            Slider(value: Binding(
                get: { Double(min(100, max(0, value))) },
                set: { setPower(Int($0.rounded())) }
            ), in: 0...100, enabledBounds: 0...Double(maximum)) {
                Text(title)
            }
            .labelsHidden()
            .accessibilityValue(Text(verbatim: String(value)))
        }
    }
}

private struct TxProfileRow: View {
    let model: TxModel
    let profile: Profile?
    @State private var name = ""
    @State private var saving = false
    @State private var deleting = false

    private var validName: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty &&
            name.rangeOfCharacter(from: .controlCharacters.union(CharacterSet(charactersIn: "\""))) == nil
    }

    var body: some View {
        HStack {
            ProfilePicker(title: "TX Profile", choices: model.names,
                          selection: Binding(get: { model.selection }, set: model.select))
            Menu("Save") {
                Button("Save TX Profile As…") {
                    name = String(model.selection.drop(while: { $0 == "*" }))
                    saving = true
                }
                Button("Delete TX Profile…", role: .destructive) {
                    name = model.selection
                    deleting = true
                }
                .disabled(model.selection.isEmpty || !model.names.contains(model.selection))
            }
        }
        .alert("Save TX Profile As", isPresented: $saving) {
            TextField("Profile name", text: $name)
            Button("Cancel", role: .cancel) {}
            Button("Save") {
                guard let profile, model.profile === profile, validName else { return }
                profile.saveProfile(name)
            }
            .disabled(!validName)
        }
        .alert("Delete TX profile “\(name)”?", isPresented: $deleting) {
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) {
                guard let profile, model.profile === profile, model.selection == name,
                      model.names.contains(name) else { return }
                profile.remove(name)
            }
        }
    }
}

// MARK: - Tx model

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
            if let transmitter = radio.transmit {
                observe(transmitter, \.tune)
                observe(transmitter, \.tunePower)
                observe(transmitter, \.rfPower)
                observe(transmitter, \.maxPowerLevel)
                observe(transmitter, \.txRfPowerChanges)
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
        let transmitter = radio?.transmit
        mox = radio?.mox ?? false
        tune = transmitter?.tune ?? false
        rfPower = transmitter?.rfPower ?? 0
        tunePower = transmitter?.tunePower ?? 0
        maximum = min(100, max(0, transmitter?.maxPowerLevel ?? 0))
        canChangePower = transmitter?.txRfPowerChanges == true && maximum > 0
        let atu = radio?.atu
        memories = atu?.memoriesEnabled ?? false
        let result = atu?.status ?? ""
        tuning = result == "Tuning" || result == "Success" || (result.isEmpty && atu?.enabled == true)
        status = result == "Success" && atu?.usingMemory == true ? "Success Mem" : result
    }

    func setPower(_ value: Int, for key: ReferenceWritableKeyPath<Transmit, Int>) {
        guard let transmitter = radio?.transmit, transmitter.txRfPowerChanges,
              (0...100).contains(value), value <= transmitter.maxPowerLevel else { return }
        transmitter[keyPath: key] = value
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
