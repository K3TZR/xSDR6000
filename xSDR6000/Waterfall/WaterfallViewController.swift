//
//  WaterfallViewController.swift
//  xSDR6000
//
//  Created by Douglas Adams on 6/15/17.
//  Copyright © 2017 Douglas Adams. All rights reserved.
//

import MetalKit
import SwiftUI

final class WaterfallViewController: NSViewController {
    private var host: NSHostingView<WaterfallView>?

    override func loadView() {
        view = NSView()
    }

    func stop() {
        host?.rootView.model.stop()
        host?.removeFromSuperview()
        host = nil
    }

    func configure(params: Params, panadapter: PanadapterModel) {
        guard let device = MTLCreateSystemDefaultDevice() else { return }
        let model = WaterfallModel(params: params)
        model.start()

        let content = WaterfallView(model: model, panadapter: panadapter, device: device)
        let host = NSHostingView(rootView: content)
        host.sizingOptions = []
        host.frame = view.bounds
        host.autoresizingMask = [.width, .height]
        view.addSubview(host)
        self.host = host
    }
}
