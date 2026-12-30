// Adjusts audio output and muting for the slice represented by this flag.

import SwiftUI
import xLib6000

struct FlagAudioView: View {
    let model: RxModel

    var body: some View {
        HStack {
            Toggle("Mute", isOn: model.binding(\.audioMute, \.audioMute))
            ProfilePicker(title: "AGC", choices: xLib6000.Slice.AgcMode.allCases.map(\.rawValue),
                          selection: model.binding(\.agcMode, \.agcMode))
        }
        RxLevel("Gain", model.binding(\.audioGain, \.audioGain))
        RxLevel("Pan", model.binding(\.audioPan, \.audioPan))
        if model.agcMode.lowercased() == "off" {
            RxLevel("AGC off", model.binding(\.agcOffLevel, \.agcOffLevel))
        } else {
            RxLevel("AGC-T", model.binding(\.agcThreshold, \.agcThreshold))
        }
    }
}
