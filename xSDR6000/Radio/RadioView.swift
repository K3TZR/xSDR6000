// Arranges the main radio display and sidebar and tracks the hosting AppKit window.

import SwiftUI

@MainActor @Observable
final class RadioLayout {
    private(set) var side: SideModel?

    func setSideVisible(_ visible: Bool) {
        guard visible != (side != nil) else { return }
        side = visible ? SideModel() : nil
        AppLogger.sharedInstance.logMessage(visible ? "Side view opened" : "Side view closed",
                                         .debug, #function, #file, #line)
    }
}

struct RadioView: View {
    let model: RadioWindowModel

    var body: some View {
        HStack(spacing: 0) {
            // Keep the display stack mounted when the fixed-width sidebar changes.
            PanafallsView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            if let side = model.layout.side {
                Divider()
                SideView(model: side)
            }
        }
        .navigationTitle(model.session?.windowTitle ?? "")
        .background(WindowAttachment(quitOnClose: true, attach: model.attach))
        .modifier(RadioSheets(presentation: model.session?.presentation))
        .toolbar(id: "RadioToolbar") {
            RadioToolbar(model: model.toolbar)
        }
    }
}

// Access the underlying window without replacing SwiftUI's delegate.
struct WindowAttachment: NSViewRepresentable {
    var quitOnClose = false
    let attach: (NSWindow) -> Void

    func makeNSView(context: Context) -> Attachment {
        let view = Attachment()
        view.attach = attach
        view.quitOnClose = quitOnClose
        return view
    }

    func updateNSView(_ view: Attachment, context: Context) {}

    final class Attachment: NSView {
        var attach: ((NSWindow) -> Void)?
        var quitOnClose = false

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            NotificationCenter.default.removeObserver(self, name: NSWindow.willCloseNotification, object: nil)
            guard let window else { return }
            if quitOnClose {
                NotificationCenter.default.addObserver(self, selector: #selector(closing),
                                                       name: NSWindow.willCloseNotification, object: window)
            }
            DispatchQueue.main.async { [weak self] in
                guard let self, let window = self.window else { return }
                attach?(window)
            }
        }

        @objc private func closing(_ notification: Notification) {
            DispatchQueue.main.async { NSApp.terminate(nil) }
        }
    }
}
