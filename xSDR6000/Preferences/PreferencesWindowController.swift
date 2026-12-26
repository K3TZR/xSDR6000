import SwiftUI

final class PreferencesWindowController: NSWindowController, NSWindowDelegate {
    private let frameName = "PreferencesWindow"
    var onClose: (() -> Void)?

    init() {
        let content = NSHostingController(rootView: PreferencesView(model: PreferencesModel()))
        content.sizingOptions = []
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 800, height: 460),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered, defer: false
        )
        super.init(window: window)
        window.title = "Settings"
        window.isReleasedWhenClosed = false
        window.isRestorable = false
        window.level = .floating
        window.contentViewController = content
        window.contentMinSize = NSSize(width: 780, height: 420)
        window.delegate = self
        if !window.setFrameUsingName(frameName) { window.center() }
        Logger.sharedInstance.logMessage("Preferences window opened", .debug, #function, #file, #line)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    func windowWillClose(_ notification: Notification) {
        window?.saveFrame(usingName: frameName)
        if NSColorPanel.shared.isVisible { NSColorPanel.shared.performClose(nil) }
        Logger.sharedInstance.logMessage("Preferences window closed", .debug, #function, #file, #line)
        onClose?()
    }
}
