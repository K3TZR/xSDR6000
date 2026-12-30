//
//  PhoneView.swift
//  xSDR6000
//
//  Created by Douglas Adams on 5/16/16.
//  Copyright © 2016 Douglas Adams. All rights reserved.
//

// Adjusts voice transmission settings including VOX, downward expansion, and passband limits.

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

// MARK: - Phone model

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
            let refresh: @MainActor @Sendable () -> Void = { [weak self] in
                guard let self, let current = self.transmit else { return }
                self[keyPath: values][key] = current[keyPath: key]
            }
            observations.append(source.observe(key) { _, _ in
                DispatchQueue.main.async(execute: refresh)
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
