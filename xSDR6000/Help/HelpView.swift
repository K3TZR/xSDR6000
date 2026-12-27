//
//  HelpView.swift
//  xSDR6000
//
//  Created by Douglas Adams on 8/11/17.
//  Copyright © 2018 Douglas Adams & Mario Illgen. All rights reserved.
//

import SwiftUI
import PDFKit

final class HelpWindowController: NSWindowController, NSWindowDelegate {
    private let frameName = "xSDR6000HelpWindow"
    var onClose: (() -> Void)?

    init() {
        let url = Bundle.main.url(forResource: "xSDR6000", withExtension: "pdf")
        let content = NSHostingController(rootView: HelpView(document: url.flatMap { PDFDocument(url: $0) }))
        content.sizingOptions = []
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 720, height: 700),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered, defer: false
        )
        super.init(window: window)
        window.title = "xSDR6000 Help"
        window.isReleasedWhenClosed = false
        window.isRestorable = false
        window.contentViewController = content
        window.contentMinSize = NSSize(width: 360, height: 260)
        window.delegate = self
        if !window.setFrameUsingName(frameName) { window.center() }
        Logger.sharedInstance.logMessage("Help Viewer opened", .debug, #function, #file, #line)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    func windowWillClose(_ notification: Notification) {
        window?.saveFrame(usingName: frameName)
        Logger.sharedInstance.logMessage("Help Viewer closed", .debug, #function, #file, #line)
        onClose?()
    }
}

// MARK: - Help view

struct HelpView: View {
    let document: PDFDocument?

    var body: some View {
        if let document {
            HelpPDFView(document: document)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ContentUnavailableView("Help unavailable", systemImage: "doc.text",
                                   description: Text("The xSDR6000 manual could not be opened."))
        }
    }
}

private struct HelpPDFView: NSViewRepresentable {
    let document: PDFDocument

    func makeNSView(context: Context) -> PDFView {
        let view = PDFView()
        view.displayMode = .singlePageContinuous
        view.autoScales = true
        return view
    }

    func updateNSView(_ view: PDFView, context: Context) {
        // Keep the current page and zoom during SwiftUI layout updates.
        if view.document !== document { view.document = document }
    }
}
