// Configures filter latency separately for voice, CW, and digital modes.

import SwiftUI
import xLib6000

struct FiltersPrefsView: View {
    let model: FiltersPrefsModel

    var body: some View {
        GroupBox("Filter Options") {
            Grid(horizontalSpacing: 18, verticalSpacing: 16) {
                GridRow {
                    Color.clear.gridCellUnsizedAxes([.horizontal, .vertical])
                    HStack {
                        Text("Low Latency")
                        Spacer()
                        Text("High Latency")
                    }
                    .foregroundStyle(.secondary)
                }
                row("Voice", model.filterVoiceLevel, model.filterVoiceAutoEnabled)
                row("CW", model.filterCwLevel, model.filterCwAutoEnabled)
                row("Digital", model.filterDigitalLevel, model.filterDigitalAutoEnabled)
            }
            .padding()
        }
    }

    private func row(_ title: String, _ level: RadioValue<Int>, _ auto: RadioValue<Bool>) -> some View {
        GridRow {
            Text(title).gridColumnAlignment(.trailing)
            Slider(value: level.slider, in: 0...3, step: 1)
                .accessibilityLabel(title)
            Toggle("Auto", isOn: auto.binding)
                .accessibilityLabel("Automatic " + title)
        }
    }
}

@MainActor
final class FiltersPrefsModel {
    let filterVoiceLevel: RadioValue<Int>
    let filterCwLevel: RadioValue<Int>
    let filterDigitalLevel: RadioValue<Int>
    let filterVoiceAutoEnabled: RadioValue<Bool>
    let filterCwAutoEnabled: RadioValue<Bool>
    let filterDigitalAutoEnabled: RadioValue<Bool>

    init(_ radio: Radio) {
        filterVoiceLevel = RadioValue(radio, \.filterVoiceLevel)
        filterCwLevel = RadioValue(radio, \.filterCwLevel)
        filterDigitalLevel = RadioValue(radio, \.filterDigitalLevel)
        filterVoiceAutoEnabled = RadioValue(radio, \.filterVoiceAutoEnabled)
        filterCwAutoEnabled = RadioValue(radio, \.filterCwAutoEnabled)
        filterDigitalAutoEnabled = RadioValue(radio, \.filterDigitalAutoEnabled)
    }
}
