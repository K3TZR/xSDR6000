// Groups signal processing controls that apply to an individual receiver slice.

import SwiftUI
import xLib6000

struct FlagDspView: View {
    let model: RxModel

    var body: some View {
        RxLevel("WNB", model.binding(\.wnbLevel, \.wnbLevel), model.binding(\.wnbEnabled, \.wnbEnabled))
        RxLevel("NB", model.binding(\.nbLevel, \.nbLevel), model.binding(\.nbEnabled, \.nbEnabled))
        RxLevel("NR", model.binding(\.nrLevel, \.nrLevel), model.binding(\.nrEnabled, \.nrEnabled))
        if model.mode == "CW" {
            RxLevel("APF", model.binding(\.apfLevel, \.apfLevel), model.binding(\.apfEnabled, \.apfEnabled))
        } else if ["USB", "LSB"].contains(model.mode) {
            RxLevel("ANF", model.binding(\.anfLevel, \.anfLevel), model.binding(\.anfEnabled, \.anfEnabled))
        }
    }
}
