import SwiftUI
import SwiftyUserDefaults
import xLib6000

struct DisplayView: View {
    @Environment(\.buttonActivity) private var activity
    let model: DisplayModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Panadapter").font(.headline)
            slider("Average", model.average.slider.tracking(activity))
            slider("FPS", model.fps.slider.tracking(activity), maximum: 30)
            slider("Fill", model.fillBinding.tracking(activity))
            Toggle("Weighted Average", isOn: model.weighted.binding.tracking(activity))
            Divider()
            Text("Waterfall").font(.headline)
            slider("Color Gain", model.colorGain.slider.tracking(activity))
            slider("Black Level", model.blackLevel.slider.tracking(activity), maximum: 50)
            slider("Line Duration", model.duration.slider.tracking(activity))
            Toggle("Auto Black", isOn: model.autoBlack.binding.tracking(activity))
            Picker("Gradient", selection: model.gradient.binding.tracking(activity)) {
                ForEach(WaterfallViewController.gradientNames.indices, id: \.self) { index in
                    Text(WaterfallViewController.gradientNames[index]).tag(index)
                }
            }
        }
        .frame(width: 288)
    }

    private func slider(_ title: String, _ value: Binding<Double>, maximum: Double = 100) -> some View {
        HStack {
            Text(title).frame(width: 90, alignment: .leading)
            Slider(value: value, in: 1...maximum, step: 1)
                .accessibilityLabel(title)
            Text(String(Int(value.wrappedValue)))
                .monospacedDigit()
                .frame(width: 30, alignment: .trailing)
        }
    }
}

@MainActor
final class DisplayModel {
    let average: RadioValue<Int>
    let fps: RadioValue<Int>
    let fill: RadioValue<Int>
    let weighted: RadioValue<Bool>
    let colorGain: RadioValue<Int>
    let blackLevel: RadioValue<Int>
    let duration: RadioValue<Int>
    let autoBlack: RadioValue<Bool>
    let gradient: RadioValue<Int>
    private var fillObservation: DefaultsDisposable?

    init(_ params: Params) {
        let pan = params.panadapter
        let waterfall = params.waterfall
        average = RadioValue(pan, \.average)
        fps = RadioValue(pan, \.fps)
        fill = RadioValue(pan, \.fillLevel)
        weighted = RadioValue(pan, \.weightedAverageEnabled)
        colorGain = RadioValue(waterfall, \.colorGain)
        blackLevel = RadioValue(waterfall, \.blackLevel)
        duration = RadioValue(waterfall, \.lineDuration)
        autoBlack = RadioValue(waterfall, \.autoBlackEnabled)
        gradient = RadioValue(waterfall, \.gradientIndex)
        fillObservation = Defaults.observe(\.spectrumFillLevel, options: [.new]) { [weak pan] change in
            guard let value = change.newValue else { return }
            DispatchQueue.main.async { pan?.fillLevel = value }
        }
    }

    var fillBinding: Binding<Double> {
        Binding(get: { Double(self.fill.value) }, set: { value in
            self.fill.slider.wrappedValue = value
            Defaults.spectrumFillLevel = Int(value.rounded())
        })
    }
}
