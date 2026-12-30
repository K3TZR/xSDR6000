// Groups receive antenna selection, loop routing, and RF gain for a panadapter.

import SwiftUI
import xLib6000

struct AntennaView: View {
    @Environment(\.buttonActivity) private var activity
    let model: AntennaModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker("RX Antenna", selection: model.antenna.binding.tracking(activity)) {
                if !model.choices.value.contains(model.antenna.value) {
                    Text(model.antenna.value).tag(model.antenna.value)
                }
                ForEach(model.choices.value, id: \.self) { name in
                    Text(name).tag(name)
                }
            }
            Toggle("Loop A", isOn: model.loop.binding.tracking(activity))
            LabeledContent("RF Gain") {
                Text("\(model.gain.value) dB").monospacedDigit()
            }
            Slider(value: model.gain.slider.tracking(activity), in: model.range, step: model.step)
                .accessibilityLabel("RF Gain")
        }
        .frame(width: 220)
    }
}

@MainActor
final class AntennaModel {
    let choices: RadioValue<[String]>
    let antenna: RadioValue<String>
    let loop: RadioValue<Bool>
    let gain: RadioValue<Int>
    let range: ClosedRange<Double>
    let step: Double

    init(_ params: Params) {
        let panadapter = params.panadapter
        choices = RadioValue(panadapter, observing: \.antList)
        antenna = RadioValue(panadapter, \.rxAnt)
        loop = RadioValue(panadapter, \.loopAEnabled)
        gain = RadioValue(panadapter, \.rfGain)
        switch params.radio.radioType {
        case .flex6300, .none: (range, step) = (0...20, 10)
        case .flex6400, .flex6400m, .flex6600, .flex6600m: (range, step) = (-8...32, 8)
        case .flex6500: (range, step) = (-10...20, 10)
        case .flex6700: (range, step) = (-10...40, 10)
        }
    }
}
