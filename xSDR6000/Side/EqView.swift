//
//  EqView.swift
//  xSDR6000
//
//  Created by Douglas Adams on 5/1/16.
//  Copyright © 2016 Douglas Adams. All rights reserved.
//

import SwiftUI
import xLib6000

struct EqView: View {
    let model: EqModel

    var body: some View {
        VStack(spacing: 0) {
            Divider()
            HStack(spacing: 0) {
                VStack {
                    Text("Hz")
                    Text("+10dB")
                    Spacer()
                    Toggle("ON", isOn: Binding(get: { model.enabled }, set: model.setEnabled))
                    Toggle("RX", isOn: Binding(get: { model.receive }, set: { _ in model.select(receive: true) }))
                    Toggle("TX", isOn: Binding(get: { !model.receive }, set: { _ in model.select(receive: false) }))
                    Spacer()
                    Text("-10dB")
                }
                .toggleStyle(.button)
                .frame(width: 52)

                ForEach(EqBand.all) { band in
                    VStack {
                        Text(band.id)
                        EqSlider(level: model.levels[band.id] ?? 0) {
                            model.setLevel($0, for: band)
                        }
                        .accessibilityLabel("\(band.id) Hz")
                        .frame(height: 140)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 164)
            .padding(.horizontal, 8)
            .frame(maxHeight: .infinity)
            Divider()
        }
        .font(.system(size: 12))
        .controlSize(.small)
        .disabled(!model.connected)
    }
}

private struct EqSlider: View {
    let level: Int
    let onChange: (Int) -> Void

    var body: some View {
        Slider(value: Binding(
            get: { Double(min(10, max(-10, level))) },
            set: { onChange(Int($0.rounded())) }
        ), in: -10...10, step: 2)
        .frame(width: 140)
        .rotationEffect(.degrees(-90))
        .frame(width: 24, height: 140)
        .accessibilityValue("\(level) dB")
    }
}
