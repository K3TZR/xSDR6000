//
//  PCWView.swift
//  xSDR6000
//
//  Created by Douglas Adams on 5/15/16.
//  Copyright © 2016 Douglas Adams. All rights reserved.
//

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
