//
//  PanafallView.swift
//  xSDR6000
//
//  Created by Douglas Adams on 10/14/15.
//  Copyright © 2015 Douglas Adams. All rights reserved.
//

import MetalKit
import SwiftUI
import SwiftyUserDefaults
import xLib6000

struct PanafallView: View {
    static let minimumPaneHeight: CGFloat = 20
    private static let device = MTLCreateSystemDefaultDevice()
    let params: Params
    @State private var models: PanafallModels
    @State private var popovers = PanafallPopovers()

    init(params: Params, panadapter: PanadapterModel) {
        self.params = params
        _models = State(initialValue: PanafallModels(params: params, panadapter: panadapter))
    }

    var body: some View {
        if let device = Self.device {
            VSplitView {
                PanadapterView(model: models.panadapter, device: device)
                    .frame(minHeight: Self.minimumPaneHeight)
                    .background { SpectrumPaneBridge(models: models) }
                    .onGeometryChange(for: CGSize.self) { $0.size } action: { size in
                        guard size.width > 0, size.height > 0 else { return }
                        params.panadapter.xPixels = size.width
                        params.panadapter.yPixels = size.height
                    }

                WaterfallView(model: models.waterfall, panadapter: models.panadapter, device: device)
                    .frame(minHeight: Self.minimumPaneHeight)
            }
            .overlay { FlagOverlay(model: models.panadapter) }
            .overlay(alignment: .leading) {
                PanafallButtonView(params: params, popovers: popovers)
                    .frame(width: PanafallButtonView.width)
            }
            .onDisappear { popovers.close() }
        } else {
            Color.clear.onAppear {
                let alert = NSAlert()
                alert.alertStyle = .critical
                alert.messageText = "This Mac does not support Metal graphics."
                alert.informativeText = "Metal is required for the Panadapter & Waterfall displays."
                alert.runModal()
                NSApp.terminate(nil)
            }
        }
    }
}

@MainActor
private final class PanafallModels {
    let panadapter: PanadapterModel
    let waterfall: WaterfallModel

    init(params: Params, panadapter: PanadapterModel) {
        self.panadapter = panadapter
        waterfall = WaterfallModel(params: params)
    }

    func start() {
        panadapter.panadapter.fillLevel = Defaults.spectrumFillLevel
        panadapter.start()
        waterfall.start()
    }

    func stop() {
        waterfall.stop()
        panadapter.stop()
    }
}

// Keep observation active for the lifetime of the mounted pane, including resizes.
private struct SpectrumPaneBridge: NSViewRepresentable {
    let models: PanafallModels

    func makeCoordinator() -> PanafallModels { models }

    func makeNSView(context: Context) -> SpectrumPaneView {
        models.start()
        let view = SpectrumPaneView()
        view.dividerName = "Panadapter \(models.panadapter.panadapter.id.hex)"
        return view
    }

    func updateNSView(_ view: SpectrumPaneView, context: Context) {}

    static func dismantleNSView(_ view: SpectrumPaneView, coordinator: PanafallModels) {
        coordinator.stop()
    }
}

private final class SpectrumPaneView: NSView {
    var dividerName = ""

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard window != nil else { return }
        // Only configure the nearest split, never the outer stack of panafalls.
        var ancestor = superview
        while let view = ancestor {
            if let split = view as? NSSplitView {
                if !(split.nextResponder is PanafallsViewController) {
                    split.autosaveName = dividerName
                }
                break
            }
            ancestor = view.superview
        }
    }

    // Leave the frequency legend and draggable slice cursors untouched.
    override func resetCursorRects() {
        super.resetCursorRects()
        var strip = bounds.divided(atDistance: DbLegendView.stripWidth, from: .maxXEdge).slice
        strip.size.height = max(0, strip.height - FrequencyLegendView.stripHeight)
        if !isFlipped { strip.origin.y += FrequencyLegendView.stripHeight }
        addCursorRect(strip, cursor: .resizeUpDown)
    }
}
