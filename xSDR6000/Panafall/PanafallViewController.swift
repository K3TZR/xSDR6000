//
//  PanafallViewController.swift
//  xSDR6000
//
//  Created by Douglas Adams on 10/14/15.
//  Copyright © 2015 Douglas Adams. All rights reserved.
//

import SwiftUI
import xLib6000

final class PanafallViewController: NSSplitViewController {
    @IBOutlet private weak var _panadapterSplitViewItem: NSSplitViewItem!
    @IBOutlet private weak var _waterfallSplitViewItem: NSSplitViewItem!

    private var model: PanadapterModel? {
        (_panadapterSplitViewItem.viewController as? PanadapterViewController)?.model
    }

    private var autosaveName = ""

    func configure(params: Params) {
        autosaveName = "Panadapter \(params.panadapter.id.hex)"
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        splitView.delegate = self
        splitViewItems.forEach { $0.minimumThickness = 20 }
        splitView.autosaveName = autosaveName

        // Use the same SwiftUI gestures above the existing waterfall renderer.
        guard let model else { return }
        let waterfall = _waterfallSplitViewItem.viewController.view
        let interactions = SpectrumInteractions(model: model, isWaterfall: true)
            .modifier(SpectrumDoubleClick(model: model, isWaterfall: true))
        let host = NSHostingView(rootView: interactions)
        host.sizingOptions = []
        host.frame = waterfall.bounds
        host.autoresizingMask = [.width, .height]
        waterfall.addSubview(host)
    }

    override func splitView(_ splitView: NSSplitView, canCollapseSubview subview: NSView) -> Bool {
        false
    }

    // AppKit supplies the physical wheel direction and modifier flags for both panes.
    override func scrollWheel(with event: NSEvent) {
        guard let model, event.deltaY != 0 else { return }
        let up = (event.deltaY > 0) != event.isDirectionInvertedFromDevice
        FrequencyTuning(model: model, width: view.bounds.width).scroll(
            up: up, shift: event.modifierFlags.contains(.shift), option: event.modifierFlags.contains(.option)
        )
    }
}
