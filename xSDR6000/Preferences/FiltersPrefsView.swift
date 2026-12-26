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

    private func row(_ title: String, _ level: PreferenceValue<Int>, _ auto: PreferenceValue<Bool>) -> some View {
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
    let filterVoiceLevel: PreferenceValue<Int>
    let filterCwLevel: PreferenceValue<Int>
    let filterDigitalLevel: PreferenceValue<Int>
    let filterVoiceAutoEnabled: PreferenceValue<Bool>
    let filterCwAutoEnabled: PreferenceValue<Bool>
    let filterDigitalAutoEnabled: PreferenceValue<Bool>

    init(_ radio: Radio) {
        filterVoiceLevel = PreferenceValue(radio, \.filterVoiceLevel)
        filterCwLevel = PreferenceValue(radio, \.filterCwLevel)
        filterDigitalLevel = PreferenceValue(radio, \.filterDigitalLevel)
        filterVoiceAutoEnabled = PreferenceValue(radio, \.filterVoiceAutoEnabled)
        filterCwAutoEnabled = PreferenceValue(radio, \.filterCwAutoEnabled)
        filterDigitalAutoEnabled = PreferenceValue(radio, \.filterDigitalAutoEnabled)
    }
}
