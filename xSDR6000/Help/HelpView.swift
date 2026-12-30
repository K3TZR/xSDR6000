//
//  HelpView.swift
//  xSDR6000
//
//  Created by Douglas Adams on 8/11/17.
//  Copyright © 2018 Douglas Adams & Mario Illgen. All rights reserved.
//

// Embeds the bundled PDF manual in a SwiftUI window using PDFKit.

import SwiftUI
import PDFKit

struct HelpView: View {
    @State private var document = Bundle.main.url(forResource: "xSDR6000", withExtension: "pdf")
        .flatMap { PDFDocument(url: $0) }

    var body: some View {
        Group {
            if let document {
                HelpPDFView(document: document)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ContentUnavailableView("Help unavailable", systemImage: "doc.text",
                                       description: Text("The xSDR6000 manual could not be opened."))
            }
        }
        .frame(minWidth: 360, minHeight: 260)
        .background(WindowAttachment { window in
            window.setFrameAutosaveName("xSDR6000HelpWindow")
        })
        .onAppear {
            AppLogger.sharedInstance.logMessage("Help Viewer opened", .debug, #function, #file, #line)
        }
        .onDisappear {
            AppLogger.sharedInstance.logMessage("Help Viewer closed", .debug, #function, #file, #line)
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
