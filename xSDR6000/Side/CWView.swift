//
//  CWView.swift
//  xSDR6000
//
//  Created by Douglas Adams on 5/15/16.
//  Copyright © 2016 Douglas Adams. All rights reserved.
//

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
