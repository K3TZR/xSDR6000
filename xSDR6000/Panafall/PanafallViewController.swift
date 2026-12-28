//
//  PanafallViewController.swift
//  xSDR6000
//
//  Created by Douglas Adams on 10/14/15.
//  Copyright © 2015 Douglas Adams. All rights reserved.
//

import SwiftUI
import xLib6000

struct PanafallView: View {
    let params: Params
    @State private var popovers = PanafallPopovers()

    var body: some View {
        PanafallSplitView(params: params)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay(alignment: .leading) {
                PanafallButtonView(params: params, popovers: popovers)
                    .frame(width: PanafallButtonView.width)
            }
            .onDisappear { popovers.close() }
    }
}

private struct PanafallSplitView: NSViewControllerRepresentable {
    let params: Params

    func makeNSViewController(context: Context) -> PanafallViewController {
        PanafallViewController(params: params)
    }

    // The outer split view replaces this host only when its stream pair changes.
    func updateNSViewController(_ controller: PanafallViewController, context: Context) {}

    static func dismantleNSViewController(_ controller: PanafallViewController, coordinator: ()) {
        controller.stop()
    }
}

final class PanafallViewController: NSSplitViewController {
    static let minimumPaneHeight: CGFloat = 20
    private let panadapter: PanadapterViewController
    private let waterfall = WaterfallViewController()

    init(params: Params) {
        let model = PanadapterModel(params: params)
        panadapter = PanadapterViewController(model: model)
        super.init(nibName: nil, bundle: nil)

        splitView.isVertical = false
        splitView.dividerStyle = .thin
        waterfall.configure(params: params, panadapter: model)
        for child in [panadapter, waterfall] as [NSViewController] {
            let item = NSSplitViewItem(viewController: child)
            item.minimumThickness = Self.minimumPaneHeight
            item.canCollapse = false
            addSplitViewItem(item)
        }
        splitView.autosaveName = "Panadapter \(params.panadapter.id.hex)"
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    func stop() {
        waterfall.stop()
        panadapter.model.stop()
        panadapter.removePanadapter()
    }

    override func splitView(_ splitView: NSSplitView, canCollapseSubview subview: NSView) -> Bool {
        false
    }

    // AppKit supplies the physical wheel direction and modifier flags for both panes.
    override func scrollWheel(with event: NSEvent) {
        guard event.deltaY != 0 else { return }
        let up = (event.deltaY > 0) != event.isDirectionInvertedFromDevice
        FrequencyTuning(model: panadapter.model, width: view.bounds.width).scroll(
            up: up, shift: event.modifierFlags.contains(.shift), option: event.modifierFlags.contains(.option)
        )
    }
}
