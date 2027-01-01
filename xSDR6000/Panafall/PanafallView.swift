//
//  PanafallView.swift
//  xSDR6000
//
//  Created by Douglas Adams on 10/14/15.
//  Copyright © 2015 Douglas Adams. All rights reserved.
//

// Keeps a panadapter and its waterfall aligned as the divider moves.

import MetalKit
import SwiftUI
import xLib6000

/// Displays a panadapter above its waterfall in a resizable split view.
/// Both panes share a Metal device and the panadapter’s tuning controls.
struct PanafallView: View {
    /// Minimum height in points for each half of the split.
    static let minimumPaneHeight: CGFloat = 20
    private static let device = MTLCreateSystemDefaultDevice()
    let params: Params
    @State private var models: PanafallModels
    @State private var popovers = PanafallPopovers()

    init(params: Params) {
        self.params = params
        _models = State(initialValue: PanafallModels(params: params))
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
            .overlay { SpectrumWheelBridge(model: models.panadapter) }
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

/// Keeps both models alive across SwiftUI updates and starts and stops them together.
@MainActor
private final class PanafallModels {
    let panadapter: PanadapterModel
    let waterfall: WaterfallModel

    init(params: Params) {
        panadapter = PanadapterModel(params: params)
        waterfall = WaterfallModel(params: params)
    }

    func start() {
        panadapter.panadapter.fillLevel = UserDefaults.standard[AppPreferences.spectrumFillLevel]
        panadapter.start()
        waterfall.start()
    }

    func stop() {
        waterfall.stop()
        panadapter.stop()
    }
}

/// Ties observation to the AppKit view’s lifetime so resizing leaves subscriptions active.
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

/// Configures the inner divider and cursor regions while passing clicks through to the spectrum.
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
                split.autosaveName = dividerName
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

/// Logs a message with its severity and the calling function, file, and line.
typealias LogFunction = (String, MessageLevel, StaticString, StaticString, Int) -> Void

/// Shares a radio, its paired panadapter and waterfall, and logging services across one display.
/// Frequency bounds are computed from the panadapter each time they are read.
public struct Params: Identifiable {
    /// Identifies the two stream objects for the lifetime of this display.
    public struct DisplayID: Hashable {
        fileprivate let panadapter: ObjectIdentifier
        fileprivate let waterfall: ObjectIdentifier
    }

    let api: Api
    let log: LogFunction
    let radio: Radio
    let panadapter: Panadapter
    let waterfall: Waterfall

    var center: Int { panadapter.center }
    var bandwidth: Int { panadapter.bandwidth }
    /// Lower edge of the displayed frequency range in hertz.
    var start: Int { center - bandwidth / 2 }
    /// Upper edge of the displayed frequency range in hertz.
    var end: Int { center + bandwidth / 2 }

    /// Uses object identity so SwiftUI creates fresh models when a connection reuses stream IDs.
    public var id: DisplayID {
        DisplayID(panadapter: ObjectIdentifier(panadapter), waterfall: ObjectIdentifier(waterfall))
    }
}
