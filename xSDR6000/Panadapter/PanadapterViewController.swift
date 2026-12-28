//
//  PanadapterViewController.swift
//  xSDR6000
//
//  Created by Douglas Adams on 10/13/15.
//  Copyright © 2015 Douglas Adams. All rights reserved.
//

import SwiftUI
import MetalKit
import SwiftyUserDefaults
import xLib6000

// --------------------------------------------------------------------------------
// MARK: - Panadapter View Controller class implementation
// --------------------------------------------------------------------------------

final class PanadapterViewController: NSViewController {
    
    let model: PanadapterModel
    private var flagOverlay: FlagOverlayHost?
    private var host: PanadapterHostingView?

    init(model: PanadapterModel) {
        self.model = model
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override func loadView() {
        view = NSView()
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        guard let device = MTLCreateSystemDefaultDevice() else {
            let alert = NSAlert()
            alert.alertStyle = .critical
            alert.messageText = "This Mac does not support Metal graphics."
            alert.informativeText = "Metal is required for the Panadapter & Waterfall displays."
            alert.runModal()
            NSApp.terminate(self)
            return
        }

        let content = PanadapterView(model: model, device: device)
        let host = PanadapterHostingView(rootView: content)
        host.sizingOptions = []
        host.frame = view.bounds
        host.autoresizingMask = [.width, .height]
        view.addSubview(host)
        self.host = host

        NCtr.makeObserver(self, with: #selector(frameDidChange(_:)), of: NSView.frameDidChangeNotification.rawValue, object: view)
        model.panadapter.fillLevel = Defaults.spectrumFillLevel
        model.start { [weak self] in self?.removePanadapter() }
    }

    override func viewDidAppear() {
        super.viewDidAppear()
        guard flagOverlay == nil, let parentView = parent?.view else { return }
        // The controls may extend past the spectrum into the waterfall.
        let overlay = FlagOverlayHost(rootView: FlagOverlay(model: model))
        overlay.sizingOptions = []
        overlay.frame = parentView.bounds
        overlay.autoresizingMask = [.width, .height]
        parentView.addSubview(overlay, positioned: .above, relativeTo: nil)
        flagOverlay = overlay
    }

    override func viewDidDisappear() {
        super.viewDidDisappear()
        flagOverlay?.removeFromSuperview()
        flagOverlay = nil
    }

    func removePanadapter() {
        NCtr.default.removeObserver(self)
        host?.removeFromSuperview()
        host = nil
        flagOverlay?.removeFromSuperview()
        flagOverlay = nil
    }

    @objc private func frameDidChange(_ note: Notification) {
        guard view.frame.width > 0, view.frame.height > 0 else { return }
        model.panadapter.xPixels = view.frame.width
        model.panadapter.yPixels = view.frame.height
    }
}
