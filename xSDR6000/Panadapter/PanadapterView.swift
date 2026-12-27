import MetalKit
import SwiftUI

struct PanadapterView: View {
    let model: PanadapterModel
    let device: MTLDevice

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                MetalSpectrumView(model: model, device: device, size: geometry.size,
                                  spectrumRevision: model.spectrumRevision)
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

// Register only the dBm strip so the frequency drag cursor still works elsewhere.
final class PanadapterHostingView: NSHostingView<PanadapterView> {
    override func resetCursorRects() {
        super.resetCursorRects()
        var strip = bounds.divided(atDistance: DbLegendView.stripWidth, from: .maxXEdge).slice
        strip.size.height = max(0, strip.height - FrequencyLegendView.stripHeight)
        if !isFlipped { strip.origin.y += FrequencyLegendView.stripHeight }
        addCursorRect(strip, cursor: .resizeUpDown)
    }
}
