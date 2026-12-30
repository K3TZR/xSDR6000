// Combines receiver frequency calibration with tuning and slice display preferences.

import SwiftUI
import xLib6000

struct RxPrefsView: View {
    let model: RxPrefsModel

    var body: some View {
        VStack(spacing: 14) {
            GroupBox("Frequency Offset") {
                HStack(spacing: 18) {
                    Form {
                        PreferenceField("Cal Frequency (Hz)", model.calFreq)
                        PreferenceField("Offset (ppb)", model.freqErrorPpb)
                    }
                    Button("Calibrate") { model.radio.startCalibration = true }
                }
                .padding(10)
            }
            GroupBox("Miscellaneous") {
                VStack(alignment: .leading, spacing: 8) {
                    Group {
                        Toggle("Snap to tune step", isOn: .constant(model.snapTuneEnabled.value))
                        Toggle("Single click to tune", isOn: .constant(false))
                        Toggle("Start Slices minimized", isOn: .constant(false))
                    }
                    .disabled(true)
                    Toggle("Mute local audio when remote", isOn: model.muteLocalAudio.binding)
                    Toggle("Binaural audio", isOn: model.binauralRxEnabled.binding)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(10)
            }
        }
    }
}

@MainActor
final class RxPrefsModel {
    let radio: Radio
    let calFreq: RadioValue<Int>
    let freqErrorPpb: RadioValue<Int>
    let snapTuneEnabled: RadioValue<Bool>
    let muteLocalAudio: RadioValue<Bool>
    let binauralRxEnabled: RadioValue<Bool>

    init(_ radio: Radio) {
        self.radio = radio
        calFreq = RadioValue(radio, \.calFreq)
        freqErrorPpb = RadioValue(radio, \.freqErrorPpb)
        snapTuneEnabled = RadioValue(radio, \.snapTuneEnabled)
        muteLocalAudio = RadioValue(radio, \.muteLocalAudio)
        binauralRxEnabled = RadioValue(radio, \.binauralRxEnabled)
    }
}
