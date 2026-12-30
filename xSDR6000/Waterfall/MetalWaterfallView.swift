// Manages the Metal view and renderer as SwiftUI creates and removes the waterfall.

import MetalKit
import SwiftUI
import xLib6000

struct MetalWaterfallView: NSViewRepresentable {
    let params: Params
    let device: MTLDevice
    let band: String
    let gradient: WaterfallGradient
    let background: NSColor
    let enabled: Bool

    // Keep the history buffers alive across SwiftUI layout and appearance changes.
    @MainActor
    final class Coordinator {
        let waterfall: Waterfall
        var renderer: WaterfallRenderer?
        var band: String?
        var gradient: WaterfallGradient?
        var background: NSColor?

        init(waterfall: Waterfall) {
            self.waterfall = waterfall
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(waterfall: params.waterfall)
    }

    func makeNSView(context: Context) -> MTKView {
        let view = MTKView(frame: .zero, device: device)
        view.isPaused = true
        view.enableSetNeedsDisplay = false
        let renderer = WaterfallRenderer(view: view, params: params, clearColor: background)
        renderer.setup(device: device)
        renderer.setConstants()
        renderer.setGradient(gradient.bytes)

        let coordinator = context.coordinator
        coordinator.renderer = renderer
        coordinator.band = band
        coordinator.gradient = gradient
        coordinator.background = background
        view.delegate = renderer
        coordinator.waterfall.delegate = renderer
        return view
    }

    func updateNSView(_ view: MTKView, context: Context) {
        let coordinator = context.coordinator
        guard let renderer = coordinator.renderer else { return }
        if coordinator.band != band {
            coordinator.band = band
            renderer.setConstants()
        }
        if coordinator.gradient != gradient {
            coordinator.gradient = gradient
            renderer.setGradient(gradient.bytes)
        }
        if coordinator.background != background {
            coordinator.background = background
            renderer.clearColor(background)
        }
        view.isPaused = !enabled
    }

    static func dismantleNSView(_ view: MTKView, coordinator: Coordinator) {
        view.isPaused = true
        view.delegate = nil
        if let renderer = coordinator.renderer, coordinator.waterfall.delegate as AnyObject? === renderer {
            coordinator.waterfall.delegate = nil
        }
        coordinator.renderer = nil
    }
}
