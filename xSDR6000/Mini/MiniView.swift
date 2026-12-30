// Coordinates compact slice windows with slice removal and restoration of the main window.

import SwiftUI
import xLib6000

@MainActor @Observable
final class MiniModel: NSObject {
    let pan: Panadapter
    private(set) var flag: SliceFlagModel
    var slice: xLib6000.Slice { flag.receiver.slice }

    init(slice: xLib6000.Slice, pan: Panadapter, radio: Radio) {
        self.pan = pan
        flag = SliceFlagModel(slice: slice, radio: radio)
        super.init()
        NCtr.makeObserver(self, with: #selector(sliceChanged), of: .sliceHasBeenAdded)
        NCtr.makeObserver(self, with: #selector(sliceChanged), of: .sliceBecameActive)
    }

    @objc private nonisolated func sliceChanged(_ note: Notification) {
        guard let slice = note.object as? xLib6000.Slice else { return }
        let id = slice.id
        DispatchQueue.main.async { [weak self] in
            guard let self, let radio = Api.sharedInstance.radio,
                  let next = radio.slices[id], next !== self.slice,
                  radio.panadapters[next.panadapterId] === pan else { return }
            flag = SliceFlagModel(slice: next, radio: radio, state: flag.state)
        }
    }
}

struct MiniView: View {
    let model: MiniModel

    var body: some View {
        SliceFlag(flag: model.flag, canCollapse: false, isSplit: false)
            .id(ObjectIdentifier(model.slice))
            .frame(width: 276, height: model.flag.state.height, alignment: .leading)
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
