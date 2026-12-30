// Connects the SwiftUI spectrum layout to the Metal view and its renderer.

import MetalKit
import SwiftUI
import xLib6000

// The radio streams directly to the renderer for the lifetime of this Metal view.
struct MetalSpectrumView: NSViewRepresentable {
    let model: PanadapterModel
    let device: MTLDevice
    let size: CGSize
    let spectrumRevision: Int

    @MainActor
    final class Coordinator {
        let panadapter: Panadapter
        var renderer: PanadapterRenderer?
        var lastSize: CGSize?
        var lastRevision: Int?

        init(panadapter: Panadapter) {
            self.panadapter = panadapter
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(panadapter: model.panadapter)
    }

    func makeNSView(context: Context) -> MTKView {
        let view = MTKView(frame: .zero, device: device)
        view.isPaused = true
        view.enableSetNeedsDisplay = false
        view.compositingFilter = CIFilter(name: "CIDifferenceBlendMode")
        let renderer = PanadapterRenderer(view: view, clearColor: UserDefaults.standard[AppPreferences.spectrumBackground])
        renderer.setup(device: device)
        context.coordinator.renderer = renderer
        model.panadapter.delegate = renderer
        return view
    }

    func updateNSView(_ view: MTKView, context: Context) {
        let coordinator = context.coordinator
        guard let renderer = coordinator.renderer else { return }
        if coordinator.lastRevision != spectrumRevision {
            coordinator.lastRevision = spectrumRevision
            let spectrum = UserDefaults.standard[AppPreferences.spectrum]
            renderer.updateColor(spectrumColor: spectrum, fillLevel: model.panadapter.fillLevel, fillColor: spectrum)
            renderer.clearColor(UserDefaults.standard[AppPreferences.spectrumBackground])
        }
        guard size.width > 1, size.height > FrequencyLegendView.stripHeight else {
            view.isPaused = true
            return
        }
        if coordinator.lastSize != size {
            coordinator.lastSize = size
            // Radio bins and shader constants use the full container size in points.
            renderer.setConstants(size: size)
        }
        view.isPaused = !UserDefaults.standard[AppPreferences.panadapterEnabled]
    }

    static func dismantleNSView(_ view: MTKView, coordinator: Coordinator) {
        view.isPaused = true
        view.delegate = nil
        if let renderer = coordinator.renderer, coordinator.panadapter.delegate as AnyObject? === renderer {
            coordinator.panadapter.delegate = nil
        }
        coordinator.renderer = nil
    }
}
