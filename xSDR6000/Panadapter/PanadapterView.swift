// Layers the spectrum, scales, and receiver controls in a shared coordinate space.

import MetalKit
import SwiftUI

struct PanadapterView: View {
    let model: PanadapterModel
    let device: MTLDevice
    @AppStorage(AppPreferences.panadapterEnabled.key) private var enabled = AppPreferences.panadapterEnabled.defaultValue

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                MetalSpectrumView(model: model, device: device, size: geometry.size,
                                  spectrumRevision: model.spectrumRevision, enabled: enabled)
                    .padding(.bottom, FrequencyLegendView.stripHeight)
                    .allowsHitTesting(false)

                FrequencyLegendView(model: model)
                    .blendMode(.difference)

                SpectrumInteractions(model: model, isWaterfall: false)

                DbLegendView(model: model)
                    .padding(.bottom, FrequencyLegendView.stripHeight)
                    .blendMode(.difference)
            }
            .clipped()
            .modifier(SpectrumDoubleClick(model: model, isWaterfall: false))
        }
    }
}
