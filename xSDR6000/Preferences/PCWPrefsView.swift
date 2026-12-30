// Groups microphone hardware settings with CW keyer and sideband options.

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
    let micBiasEnabled: RadioValue<Bool>
    let micBoostEnabled: RadioValue<Bool>
    let metInRxEnabled: RadioValue<Bool>
    let cwIambicEnabled: RadioValue<Bool>
    let cwIambicMode: RadioValue<Int>
    let cwlEnabled: RadioValue<Bool>
    let cwSwapPaddles: RadioValue<Bool>
    let cwSyncCwxEnabled: RadioValue<Bool>
    let rttyMark: RadioValue<Int>

    init(_ radio: Radio) {
        micBiasEnabled = RadioValue(radio.transmit, \.micBiasEnabled)
        micBoostEnabled = RadioValue(radio.transmit, \.micBoostEnabled)
        metInRxEnabled = RadioValue(radio.transmit, \.metInRxEnabled)
        cwIambicEnabled = RadioValue(radio.transmit, \.cwIambicEnabled)
        cwIambicMode = RadioValue(radio.transmit, \.cwIambicMode)
        cwlEnabled = RadioValue(radio.transmit, \.cwlEnabled)
        cwSwapPaddles = RadioValue(radio.transmit, \.cwSwapPaddles)
        cwSyncCwxEnabled = RadioValue(radio.transmit, \.cwSyncCwxEnabled)
        rttyMark = RadioValue(radio, \.rttyMark)
    }
}
