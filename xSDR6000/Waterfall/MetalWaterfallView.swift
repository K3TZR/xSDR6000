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
    let secondsPerTick: Int

    // Keep the history buffers alive across SwiftUI layout and appearance changes.
    @MainActor
    final class Coordinator {
        let waterfall: Waterfall
        var setupTask: Task<Void, Never>?
        var pendingUpdate: MetalWaterfallView?
        var renderer: WaterfallRenderer?
        var secondsPerTick: Int?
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
                coordinator.waterfall.delegate = renderer
            } catch {
                if !Task.isCancelled { NSLog("Waterfall setup failed: %@", String(describing: error)) }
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
        if coordinator.band != band {
            coordinator.band = band
            renderer.resetHistory()
        }
        if coordinator.secondsPerTick != secondsPerTick {
            coordinator.secondsPerTick = secondsPerTick
            renderer.setTimeSpacing(secondsPerTick)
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
        coordinator.setupTask?.cancel()
        coordinator.pendingUpdate = nil
        view.delegate = nil
        if let renderer = coordinator.renderer, coordinator.waterfall.delegate as AnyObject? === renderer {
            coordinator.waterfall.delegate = nil
        }
        coordinator.renderer = nil
    }
}
