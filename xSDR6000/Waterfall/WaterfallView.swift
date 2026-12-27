import MetalKit
import SwiftUI

struct WaterfallView: View {
    let model: WaterfallModel
    let panadapter: PanadapterModel
    let device: MTLDevice

    var body: some View {
        ZStack {
            MetalWaterfallView(params: model.params, device: device, band: model.band,
                               gradient: model.gradient, background: model.background, enabled: model.enabled)
                .allowsHitTesting(false)

            SpectrumInteractions(model: panadapter, isWaterfall: true)
                .modifier(SpectrumDoubleClick(model: panadapter, isWaterfall: true))
        }
        .clipped()
    }
}
