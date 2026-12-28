import SwiftUI
import Observation
import xLib6000

@MainActor @Observable
final class MiniWindowCoordinator: NSObject, NSWindowDelegate {
    private weak var mainWindow: NSWindow?
    private(set) var isShowing = false
    private var windows: [NSWindow] = []

    init(window: NSWindow?) {
        mainWindow = window
        super.init()
        NCtr.makeObserver(self, with: #selector(restored), of: NSWindow.didDeminiaturizeNotification.rawValue, object: window)
        NCtr.makeObserver(self, with: #selector(removing), of: .sliceWillBeRemoved)
        NCtr.makeObserver(self, with: #selector(removing), of: .panadapterWillBeRemoved)
    }

    func toggle() {
        guard windows.isEmpty else {
            closeMiniWindows()
            return
        }
        let api = Api.sharedInstance
        guard let radio = api.radio else { return }
        for (id, pan) in radio.panadapters where api.connectionHandle == pan.clientHandle {
            guard let slice = radio.findFirstSlice(on: id) else { continue }
            let model = MiniModel(slice: slice, pan: pan, radio: radio)
            let host = NSHostingController(rootView: MiniView(model: model))
            host.sizingOptions = [.minSize, .maxSize, .preferredContentSize]
            let window = NSWindow(contentViewController: host)
            window.styleMask = [.titled, .closable]
            window.level = .floating
            window.isReleasedWhenClosed = false
            window.delegate = self
            window.title = "xMini - \(pan.band)"
            window.setFrameAutosaveName(window.title)
            windows.append(window)
            window.makeKeyAndOrderFront(self)
        }
        isShowing = !windows.isEmpty
        if !windows.isEmpty { mainWindow?.miniaturize(self) }
    }

    @objc private func restored(_ note: Notification) {
        closeMiniWindows()
    }

    func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow else { return }
        windows.removeAll { $0 === window }
        closeMiniWindows()
    }

    func closeMiniWindows() {
        close { _ in true }
    }

    @objc private nonisolated func removing(_ note: Notification) {
        guard let object = note.object as AnyObject? else { return }
        let id = ObjectIdentifier(object)
        DispatchQueue.main.async { [weak self] in
            self?.close { mini in
                ObjectIdentifier(mini.slice) == id || ObjectIdentifier(mini.pan) == id
            }
        }
    }

    private func close(where matches: (MiniModel) -> Bool) {
        for window in windows {
            guard let host = window.contentViewController as? NSHostingController<MiniView>,
                  matches(host.rootView.model) else { continue }
            window.delegate = nil
            windows.removeAll { $0 === window }
            window.close()
        }
        if windows.isEmpty, isShowing {
            isShowing = false
            mainWindow?.deminiaturize(self)
        }
    }
}
