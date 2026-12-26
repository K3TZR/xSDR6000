//
//  PhoneView.swift
//  xSDR6000
//
//  Created by Douglas Adams on 5/16/16.
//  Copyright © 2016 Douglas Adams. All rights reserved.
//

import SwiftUI
import xLib6000

struct PhoneView: View {
    let model: PhoneModel

    var body: some View {
        VStack(spacing: 0) {
            Divider()
            Grid(horizontalSpacing: 14, verticalSpacing: 9) {
                GridRow {
                    Text("AM Carrier")
                    PhoneSlider(title: "AM Carrier", value: model.level(\.carrierLevel))
                }
                GridRow {
                    Toggle("VOX", isOn: model.toggle(\.voxEnabled))
                    PhoneSlider(title: "VOX level", value: model.level(\.voxLevel))
                }
                GridRow {
                    Text("Delay")
                    PhoneSlider(title: "VOX delay", value: model.level(\.voxDelay))
                }
                GridRow {
                    Toggle("DEXP", isOn: model.toggle(\.companderEnabled))
                    PhoneSlider(title: "DEXP level", value: model.level(\.companderLevel))
                }
                GridRow {
                    VStack(spacing: 7) {
                        Text("TX Filter")
                        HStack(spacing: 3) {
                            Toggle("B", isOn: model.toggle(\.micBiasEnabled))
                                .help("Mic Bias").accessibilityLabel("Mic Bias")
                            Toggle("M", isOn: model.toggle(\.metInRxEnabled))
                                .help("Meter in RX").accessibilityLabel("Meter in RX")
                            Toggle("+", isOn: model.toggle(\.micBoostEnabled))
                                .help("Mic +20 dB").accessibilityLabel("Mic boost, 20 dB")
                        }
                        .controlSize(.mini)
                    }
                    HStack(spacing: 12) {
                        PhoneFilter(title: "Low Cut", value: model.level(\.txFilterLow))
                        PhoneFilter(title: "High Cut", value: model.level(\.txFilterHigh))
                    }
                }
            }
            .toggleStyle(.button)
            .controlSize(.small)
            .padding(.horizontal, 12)
            .frame(maxHeight: .infinity)
            .disabled(!model.connected)
            Divider()
        }
    }
}

private struct PhoneFilter: View {
    let title: LocalizedStringKey
    @Binding var value: Int

    var body: some View {
        VStack(spacing: 4) {
            HStack(spacing: 5) {
                TextField(title, value: $value, format: .number.grouping(.never))
                    .frame(width: 60)
                Stepper(title, value: $value, in: 0...10000, step: 50)
                    .labelsHidden()
            }
            Text(title)
        }
    }
}

private struct PhoneSlider: View {
    let title: LocalizedStringKey
    @Binding var value: Int

    var body: some View {
        let position = Binding<Double>(
            get: { Double(min(100, max(0, value))) },
            set: { value = Int($0.rounded()) }
        )
        Slider(value: position, in: 0...100) {
            Text(title)
        } ticks: {
            SliderTickContentForEach(Array(stride(from: 0.0, through: 100.0, by: 10.0)), id: \.self) { tick in
                SliderTick(tick)
            }
        }
        .labelsHidden()
        .accessibilityValue(Text(verbatim: String(value)))
        .frame(width: 180)
    }
}
