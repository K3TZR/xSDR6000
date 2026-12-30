//
//  PCWView.swift
//  xSDR6000
//
//  Created by Douglas Adams on 5/15/16.
//  Copyright © 2016 Douglas Adams. All rights reserved.
//

// Combines microphone profile selection with input and speech processor controls.

import SwiftUI
import xLib6000

struct PCWView: View {
    let model: PCWModel

    var body: some View {
        VStack(spacing: 6) {
            MicProfileRow(model: model, profile: model.profile)
                .id(model.profile.map(ObjectIdentifier.init))
                .disabled(model.profile == nil)
            VStack(spacing: 6) {
                HStack {
                    ProfilePicker(title: "Microphone", choices: model.inputs, selection: model.input.binding)
                        .frame(width: 64)
                    PCWSlider(title: "Microphone level", value: model.mic.binding)
                    Toggle("+ACC", isOn: model.acc.binding).frame(width: 60)
                }
                HStack {
                    Toggle("PROC", isOn: model.processor.binding).frame(width: 64)
                    VStack(spacing: 1) {
                        HStack {
                            Text("NOR")
                            Spacer()
                            Text("DX")
                            Spacer()
                            Text("DX+")
                        }
                        .font(.caption)
                        PCWSlider(title: "Speech processor", value: model.intensity.binding, maximum: 2)
                    }
                    Toggle("DAX", isOn: model.dax.binding).frame(width: 60)
                }
                HStack {
                    Toggle("MON", isOn: model.monitor.binding).frame(width: 64)
                    PCWSlider(title: "Monitor gain", value: model.gain.binding)
                }
            }
            .disabled(model.radio?.transmit == nil)
        }
        .padding(.horizontal, 8)
        .toggleStyle(.button)
        .controlSize(.small)
    }
}

private struct PCWSlider: View {
    let title: LocalizedStringKey
    @Binding var value: Int
    var maximum = 100

    var body: some View {
        let position = Binding<Double>(
            get: { Double(min(maximum, max(0, value))) },
            set: { value = Int($0.rounded()) }
        )
        if maximum == 2 {
            Slider(value: position, in: 0...2, step: 1) { Text(title) }
                .labelsHidden()
        } else {
            Slider(value: position, in: 0...100) { Text(title) }
                .labelsHidden()
                .accessibilityValue(Text(verbatim: String(value)))
        }
    }
}

private struct MicProfileRow: View {
    let model: PCWModel
    let profile: Profile?
    @State private var saving = false
    @State private var deleting = false
    @State private var name = ""

    private var validName: Bool {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: " _-"))
        return !name.trimmingCharacters(in: .whitespaces).isEmpty &&
            name.rangeOfCharacter(from: allowed.inverted) == nil
    }

    var body: some View {
        HStack {
            ProfilePicker(title: "Mic Profile", choices: model.names,
                      selection: Binding(get: { model.selection }, set: model.select))
            if profile == nil || model.selection.hasPrefix("*") {
                Button("Save") {
                    name = "NewProfile"
                    saving = true
                }
            } else {
                Button("Del") {
                    name = model.selection
                    deleting = true
                }
                .disabled(!model.names.contains(model.selection) || model.selection.isEmpty)
            }
        }
        .alert("Save Mic Profile As", isPresented: $saving) {
            TextField("Profile name", text: $name)
            Button("Cancel", role: .cancel) {}
            Button("Save") {
                guard let profile, model.profile === profile, validName else { return }
                profile.saveProfile(name)
            }
            .disabled(!validName)
        } message: {
            Text("Use letters, numbers, spaces, underscores or hyphens.")
        }
        .alert("Delete mic profile “\(name)”?", isPresented: $deleting) {
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) {
                guard let profile, model.profile === profile, model.selection == name,
                      model.names.contains(name) else { return }
                profile.remove(name)
            }
        }
    }
}

// MARK: - PCW model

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
