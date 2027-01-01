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
    let enabled: Bool

    @MainActor
    final class Coordinator {
        let panadapter: Panadapter
        var setupTask: Task<Void, Never>?
        var pendingUpdate: MetalSpectrumView?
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
        let coordinator = context.coordinator
        coordinator.pendingUpdate = self
        coordinator.setupTask = Task { [weak coordinator, device] in
            do {
                try await renderer.setup(device: device)
                guard !Task.isCancelled, let coordinator, let latest = coordinator.pendingUpdate else { return }
                coordinator.pendingUpdate = nil
                coordinator.renderer = renderer
                view.delegate = renderer
                latest.apply(to: view, coordinator: coordinator)
                coordinator.panadapter.delegate = renderer
            } catch {
                if !Task.isCancelled { NSLog("Panadapter setup failed: %@", String(describing: error)) }
            }
        }
        return view
    }

    func updateNSView(_ view: MTKView, context: Context) {
        let coordinator = context.coordinator
        guard coordinator.renderer != nil else {
            coordinator.pendingUpdate = self
            return
        }
        apply(to: view, coordinator: coordinator)
    }

    private func apply(to view: MTKView, coordinator: Coordinator) {
        guard let renderer = coordinator.renderer else { return }
        let appearanceChanged = coordinator.lastRevision != spectrumRevision
        if appearanceChanged {
            coordinator.lastRevision = spectrumRevision
            let spectrum = UserDefaults.standard[AppPreferences.spectrum]
            renderer.updateColor(spectrumColor: spectrum, fillLevel: model.panadapter.fillLevel, fillColor: spectrum)
            renderer.clearColor(UserDefaults.standard[AppPreferences.spectrumBackground])
        }
        guard size.width > 1, size.height > FrequencyLegendView.stripHeight else {
            renderer.drawingEnabled = false
            return
        }
        let sizeChanged = coordinator.lastSize != size
        if sizeChanged {
            coordinator.lastSize = size
            // Radio bins and shader constants use the full container size in points.
            renderer.setConstants(size: size)
        }
        let wasEnabled = renderer.drawingEnabled
        renderer.drawingEnabled = enabled
        if enabled && (!wasEnabled || sizeChanged || appearanceChanged) {
            renderer.requestDraw()
        }
    }

    static func dismantleNSView(_ view: MTKView, coordinator: Coordinator) {
        coordinator.renderer?.drawingEnabled = false
        coordinator.setupTask?.cancel()
        coordinator.pendingUpdate = nil
        view.delegate = nil
        if let renderer = coordinator.renderer, coordinator.panadapter.delegate as AnyObject? === renderer {
            coordinator.panadapter.delegate = nil
        }
        coordinator.renderer = nil
    }
}
