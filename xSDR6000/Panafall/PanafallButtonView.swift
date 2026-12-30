//
//  PanafallButtonView.swift
//  xSDR6000
//
//  Created by Douglas Adams on 6/10/16.
//  Copyright © 2016 Douglas Adams. All rights reserved.
//

// Coordinates zoom actions and popovers for a single spectrum and waterfall pair.

import SwiftUI
import xLib6000

/// Owns the settings popovers for one display so they can all close when it disappears.
@MainActor
final class PanafallPopovers {
    let band = ButtonPopover()
    let antenna = ButtonPopover()
    let display = ButtonPopover()
    let dax = ButtonPopover()

    func close() {
        band.close()
        antenna.close()
        display.close()
        dax.close()
    }
}

/// Reveals controls when the pointer enters the leading edge of a panafall.
/// The controls scroll vertically when the pane is too short to show them all.
struct PanafallButtonView: View {
    static let width: CGFloat = 75
    let params: Params
    let popovers: PanafallPopovers
    @State private var hovering = false

    var body: some View {
        ViewThatFits(in: .vertical) {
            controls
            ScrollView { controls }
                .scrollIndicators(.hidden)
        }
        .opacity(hovering ? 1 : 0)
        .allowsHitTesting(hovering)
        .accessibilityHidden(!hovering)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
    }

    private var controls: some View {
        VStack(spacing: 10) {
            PanafallActions(params: params, popovers: popovers)
            Spacer(minLength: 0)
            ZoomButtons(panadapter: params.panadapter)
        }
        .padding(.top, 10)
        .padding(.bottom, 20)
    }
}

/// Groups display removal, receiver and notch creation, and settings panels.
private struct PanafallActions: View {
    let params: Params
    let popovers: PanafallPopovers

    var body: some View {
        VStack(spacing: 4) {
            Button {
                popovers.close()
                params.panadapter.remove()
            } label: {
                Image(systemName: "xmark").frame(width: 16, height: 16)
            }
            .buttonBorderShape(.circle)
            .accessibilityLabel("Close panadapter")

            Button("+RX") { params.radio.requestSlice(panadapter: params.panadapter) }
            Button("+Tnf") {
                let slice = params.radio.findActiveSlice(on: params.panadapter.id)
                let frequency = slice.map { $0.frequency + ($0.filterHigh - $0.filterLow) / 2 }
                params.radio.requestTnf(at: frequency ?? params.center)
            }
            PanelButton("Band", popover: popovers.band, title: "Band") {
                BandButtonView(model: BandButtonModel(params.panadapter))
            }
            PanelButton("Ant", popover: popovers.antenna, title: "Antenna") {
                AntennaView(model: AntennaModel(params))
            }
            PanelButton("Disp", popover: popovers.display, title: "Display") {
                DisplayView(model: DisplayModel(params))
            }
            PanelButton("Dax", popover: popovers.dax, title: "DAX IQ") {
                DaxIqView(model: DaxIqModel(params.panadapter))
            }
        }
        .font(.body.bold())
        .buttonStyle(.bordered)
    }
}

private struct ZoomButtons: View {
    let panadapter: Panadapter

    var body: some View {
        Grid(horizontalSpacing: 10, verticalSpacing: 6) {
            GridRow {
                Button("S") { panadapter.segmentZoomEnabled.toggle() }
                    .accessibilityLabel("Segment zoom")
                Button("B") { panadapter.bandZoomEnabled.toggle() }
                    .accessibilityLabel("Band zoom")
            }
            GridRow {
                Button("+") { panadapter.bandwidth = max(panadapter.minBw, panadapter.bandwidth / 2) }
                    .accessibilityLabel("Zoom in")
                Button("-") { panadapter.bandwidth = min(panadapter.maxBw, panadapter.bandwidth * 2) }
                    .accessibilityLabel("Zoom out")
            }
        }
        .font(.system(size: 18, weight: .black))
        .buttonStyle(.bordered)
        .controlSize(.small)
    }
}

/// Presents a settings panel relative to the AppKit view behind its button.
private struct PanelButton<Content: View>: View {
    let label: LocalizedStringKey
    let popover: ButtonPopover
    let title: String
    let content: () -> Content
    @State private var anchor = PopoverAnchor()

    init(_ label: LocalizedStringKey, popover: ButtonPopover, title: String,
         @ViewBuilder content: @escaping () -> Content) {
        self.label = label
        self.popover = popover
        self.title = title
        self.content = content
    }

    var body: some View {
        Button(label) {
            if let view = anchor.view {
                popover.show(from: view, title: title, content: content)
            }
        }
        .background { AnchorView(anchor: anchor).allowsHitTesting(false) }
    }
}

// Keep the positioning view in the hierarchy while the pointer moves into the popover.
@MainActor
private final class PopoverAnchor {
    weak var view: NSView?
}

private struct AnchorView: NSViewRepresentable {
    let anchor: PopoverAnchor

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        anchor.view = view
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {}
}
