import SwiftUI
import xLib6000

@MainActor @Observable
final class MiniWindowModel: NSObject {
    private weak var mainWindow: NSWindow?
    private(set) var minis: [UUID: MiniModel] = [:]
    var isShowing: Bool { !minis.isEmpty }

    init(window: NSWindow) {
        mainWindow = window
        super.init()
        NCtr.makeObserver(self, with: #selector(restored), of: NSWindow.didDeminiaturizeNotification.rawValue, object: window)
        NCtr.makeObserver(self, with: #selector(removing), of: .sliceWillBeRemoved)
        NCtr.makeObserver(self, with: #selector(removing), of: .panadapterWillBeRemoved)
    }

    func setShowing(_ show: Bool, openWindow: OpenWindowAction) {
        guard show != isShowing else { return }
        guard show else {
            closeMiniWindows()
            return
        }
        let api = Api.sharedInstance
        guard let radio = api.radio else { return }
        for (id, pan) in radio.panadapters where api.connectionHandle == pan.clientHandle {
            guard let slice = radio.findFirstSlice(on: id) else { continue }
            let key = UUID()
            minis[key] = MiniModel(slice: slice, pan: pan, radio: radio)
            openWindow(id: "MiniWindow", value: key)
        }
        if isShowing { mainWindow?.miniaturize(self) }
    }

    @objc private func restored(_ note: Notification) {
        minis.removeAll()
    }

    func closeMiniWindows() {
        guard isShowing else { return }
        minis.removeAll()
        mainWindow?.deminiaturize(self)
    }

    @objc private nonisolated func removing(_ note: Notification) {
        guard let object = note.object as AnyObject? else { return }
        let id = ObjectIdentifier(object)
        Task { @MainActor [weak self] in
            guard let self, isShowing else { return }
            minis = minis.filter { _, mini in
                ObjectIdentifier(mini.slice) != id && ObjectIdentifier(mini.pan) != id
            }
            if !isShowing { mainWindow?.deminiaturize(self) }
        }
    }
}

struct MiniWindow: View {
    @Environment(\.dismissWindow) private var dismissWindow
    let key: UUID?
    let windows: MiniWindowModel?

    var body: some View {
        if let key, let windows, let mini = windows.minis[key] {
            let title = "xMini - \(mini.pan.band)"
            MiniView(model: mini)
                .navigationTitle(title)
                .background(WindowAttachment { window in
                    window.setFrameAutosaveName(title)
                })
                .onDisappear {
                    // A manual close exits xMini. Radio-driven removals already dropped the key.
                    if windows.minis[key] != nil { windows.closeMiniWindows() }
                }
        } else {
            Color.clear.task { dismissWindow() }
        }
    }
}
