//
//  PanafallsViewController.swift
//  xSDR6000
//
//  Created by Douglas Adams on 4/30/16.
//  Copyright © 2016 Douglas Adams. All rights reserved.
//

import SwiftUI

final class PanafallsViewController: NSSplitViewController {
    private let model = PanafallsModel()
    private typealias Panel = NSHostingController<PanafallView>

    override func viewDidLoad() {
        super.viewDidLoad()
        updateDisplays()
    }

    private func updateDisplays() {
        let displays = withObservationTracking {
            model.displays
        } onChange: { [weak self] in
            DispatchQueue.main.async { self?.updateDisplays() }
        }

        // Leave unchanged split items in place to preserve their sizes and Metal history.
        for item in splitViewItems {
            guard let panel = item.viewController as? Panel,
                  !displays.contains(where: panel.rootView.params.matches) else { continue }
            removeSplitViewItem(item)
        }
        for (index, params) in displays.enumerated() {
            if index < splitViewItems.count,
               let panel = splitViewItems[index].viewController as? Panel,
               panel.rootView.params.matches(params) { continue }
            let panel = Panel(rootView: PanafallView(params: params))
            panel.sizingOptions = []
            // AppKit scales all initial heights proportionally. Start at the existing
            // average so adding a display preserves the other panes' relative sizes.
            let height = splitView.bounds.height / CGFloat(max(1, splitViewItems.count))
            panel.view.setFrameSize(NSSize(width: splitView.bounds.width, height: height))
            let item = NSSplitViewItem(viewController: panel)
            item.minimumThickness = 2 * PanafallViewController.minimumPaneHeight + splitView.dividerThickness
            item.canCollapse = false
            insertSplitViewItem(item, at: index)
        }
    }
}
