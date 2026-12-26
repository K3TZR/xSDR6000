import SwiftUI
import xLib6000

struct PCWPrefsView: View {
    let model: PCWPrefsModel

    var body: some View {
        VStack(spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                GroupBox("Microphone") {
                    VStack(alignment: .leading, spacing: 12) {
                        Toggle("Microphone Bias", isOn: model.micBiasEnabled.binding)
                        Toggle("+20 dB Microphone gain", isOn: model.micBoostEnabled.binding)
                        Toggle("Microphone Level during Receive", isOn: model.metInRxEnabled.binding)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
                }
                GroupBox("CW") {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Toggle("Iambic", isOn: model.cwIambicEnabled.binding)
                            Picker("Iambic mode", selection: model.cwIambicMode.binding) {
                                Text("A").tag(0)
                                Text("B").tag(1)
                            }
                            .labelsHidden()
                        }
                        Toggle("Swap Dot/Dash", isOn: model.cwSwapPaddles.binding)
                        Picker("CW Sideband", selection: model.cwlEnabled.binding) {
                            Text("Upper").tag(false)
                            Text("Lower").tag(true)
                        }
                        Toggle("CWX Sync", isOn: model.cwSyncCwxEnabled.binding)
                    }
                    .pickerStyle(.segmented)
                    .padding(8)
                }
            }
            GroupBox("Digital") {
                Form {
                    PreferenceField("RTTY Mark Default", model.rttyMark)
                        .frame(width: 100)
                }
                .padding(8)
            }
        }
    }
}

@MainActor
final class PCWPrefsModel {
    let micBiasEnabled: PreferenceValue<Bool>
    let micBoostEnabled: PreferenceValue<Bool>
    let metInRxEnabled: PreferenceValue<Bool>
    let cwIambicEnabled: PreferenceValue<Bool>
    let cwIambicMode: PreferenceValue<Int>
    let cwlEnabled: PreferenceValue<Bool>
    let cwSwapPaddles: PreferenceValue<Bool>
    let cwSyncCwxEnabled: PreferenceValue<Bool>
    let rttyMark: PreferenceValue<Int>

    init(_ radio: Radio) {
        micBiasEnabled = PreferenceValue(radio.transmit, \.micBiasEnabled)
        micBoostEnabled = PreferenceValue(radio.transmit, \.micBoostEnabled)
        metInRxEnabled = PreferenceValue(radio.transmit, \.metInRxEnabled)
        cwIambicEnabled = PreferenceValue(radio.transmit, \.cwIambicEnabled)
        cwIambicMode = PreferenceValue(radio.transmit, \.cwIambicMode)
        cwlEnabled = PreferenceValue(radio.transmit, \.cwlEnabled)
        cwSwapPaddles = PreferenceValue(radio.transmit, \.cwSwapPaddles)
        cwSyncCwxEnabled = PreferenceValue(radio.transmit, \.cwSyncCwxEnabled)
        rttyMark = PreferenceValue(radio, \.rttyMark)
    }
}
