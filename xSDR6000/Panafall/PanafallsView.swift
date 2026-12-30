// Arranges the active displays and manages the dividers between them.

import SwiftUI
import xLib6000

/// Stacks one resizable panafall for each complete stream pair on the current connection.
struct PanafallsView: View {
    @State private var model = PanafallsModel()

    var body: some View {
        let displays = model.displays
        VSplitView {
            ForEach(displays) { params in
                PanafallView(params: params)
                    .frame(minHeight: 2 * PanafallView.minimumPaneHeight + 1)
                    .background {
                        if params.id == displays.first?.id {
                            PanafallsDividerBridge(count: displays.count)
                        }
                    }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Manages divider positions for the outer stack of displays.
/// Its anchor sits behind the first display, outside that display’s own split view.
private struct PanafallsDividerBridge: NSViewRepresentable {
    let count: Int

    func makeNSView(context: Context) -> DividerView { DividerView() }

    func updateNSView(_ view: DividerView, context: Context) {
        view.count = count
    }

    final class DividerView: NSView {
        var count = 0 {
            didSet {
                if count != oldValue { scheduleLayout() }
            }
        }

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if window != nil { scheduleLayout() }
        }

        private func scheduleLayout() {
            // Wait for SwiftUI to install all split items before adjusting dividers.
            DispatchQueue.main.async { [weak self] in
                guard let self, window != nil else { return }
                var ancestor = superview
                while let view = ancestor {
                    if let split = view as? NSSplitView {
                        configure(split)
                        return
                    }
                    ancestor = view.superview
                }
            }
        }

        private weak var configuredSplit: NSSplitView?
        private var previousCount = 0

        // AppKit's single autosave entry changes as streams come and go. Remember
        // manual proportions separately for each stack size.
        private var heightsKey: String { "Panafalls.heights.\(count)" }

        @objc private func saveHeights(_ notification: Notification) {
            guard NSApp.currentEvent?.type == .leftMouseDragged,
                  let split = configuredSplit, split.arrangedSubviews.count == count else { return }
            UserDefaults.standard.set(split.arrangedSubviews.map { $0.frame.height }, forKey: heightsKey)
        }

        private func configure(_ split: NSSplitView) {
            guard split.arrangedSubviews.count == count else { return }
            if configuredSplit !== split {
                NotificationCenter.default.removeObserver(self, name: NSSplitView.didResizeSubviewsNotification, object: configuredSplit)
                configuredSplit = split
                split.autosaveName = "Panafalls"
                NotificationCenter.default.addObserver(self, selector: #selector(saveHeights),
                                                       name: NSSplitView.didResizeSubviewsNotification, object: split)
                previousCount = 0
            }
            defer { previousCount = count }
            guard count > previousCount, count > 1 else { return }
            split.layoutSubtreeIfNeeded()
            let divider = split.dividerThickness
            let available = split.bounds.height - CGFloat(count - 1) * divider
            guard available > 0 else { return }

            // Keep existing panes proportional and give each new one an average share.
            let saved = UserDefaults.standard.array(forKey: heightsKey) as? [CGFloat]
            let heights: [CGFloat]
            if let saved, saved.count == count, saved.allSatisfy({ $0 > 0 }) {
                heights = saved
            } else {
                heights = split.arrangedSubviews.prefix(previousCount).map { $0.frame.height }
            }
            let total = heights.reduce(0, +)
            let share = available / CGFloat(count)
            var position: CGFloat = 0
            for index in 0..<(count - 1) {
                if index < heights.count, total > 0 {
                    position += share * CGFloat(heights.count) * heights[index] / total
                } else {
                    position += share
                }
                split.setPosition(position.rounded(), ofDividerAt: index)
                position += divider
            }
        }
    }
}

/// Matches radio stream notifications to build the ordered list of visible displays.
/// Either stream can arrive first. A waterfall waits for its panadapter, while a
/// panadapter that arrives first is available through the radio’s stream dictionary.
@MainActor @Observable
final class PanafallsModel: NSObject {
    private(set) var displays: [Params] = []

    private let api = Api.sharedInstance
    private let log = AppLogger.sharedInstance.logMessage
    /// Waterfalls awaiting a panadapter, keyed by its stream ID and scoped to the owning radio.
    @ObservationIgnored private var pending: [PanadapterStreamId: (owner: ObjectIdentifier, waterfall: Waterfall)] = [:]

    override init() {
        super.init()
        NCtr.makeObserver(self, with: #selector(added), of: .panadapterHasBeenAdded)
        NCtr.makeObserver(self, with: #selector(added), of: .waterfallHasBeenAdded)
        NCtr.makeObserver(self, with: #selector(removed), of: .waterfallWillBeRemoved)
        NCtr.makeObserver(self, with: #selector(removed), of: .panadapterWillBeRemoved)
        NCtr.makeObserver(self, with: #selector(removed), of: .radioWillBeRemoved)
    }

    @objc private nonisolated func added(_ note: Notification) {
        if let pan = note.object as? Panadapter {
            let id = pan.id
            let identity = ObjectIdentifier(pan)
            DispatchQueue.main.async { [weak self] in
                guard let self, let radio = api.radio, let current = radio.panadapters[id],
                      ObjectIdentifier(current) == identity, accepts(current.clientHandle, on: radio) else { return }
                log("Panadapter added: id = \(id.hex)", .info, #function, #file, #line)
                if let entry = pending[id], entry.owner == ObjectIdentifier(radio) {
                    pair(entry.waterfall, on: radio)
                }
            }
        } else if let waterfall = note.object as? Waterfall {
            let id = waterfall.id
            let identity = ObjectIdentifier(waterfall)
            DispatchQueue.main.async { [weak self] in
                guard let self, let radio = api.radio, let current = radio.waterfalls[id],
                      ObjectIdentifier(current) == identity, accepts(current.clientHandle, on: radio) else { return }
                pair(current, on: radio)
            }
        }
    }

    /// Allows legacy streams and checks client ownership on radios using the newer API.
    private func accepts(_ handle: Handle, on radio: Radio) -> Bool {
        radio.version.isOldApi || (radio.version.isNewApi && handle == api.connectionHandle)
    }

    /// Adds a complete pair or replaces the existing pair in place to preserve display order.
    private func pair(_ waterfall: Waterfall, on radio: Radio) {
        let id = waterfall.panadapterId
        pending[id] = nil
        guard radio.waterfalls[waterfall.id] === waterfall else { return }
        guard let pan = radio.panadapters[id], accepts(pan.clientHandle, on: radio) else {
            pending[id] = (ObjectIdentifier(radio), waterfall)
            return
        }
        let params = Params(api: api, log: log, radio: radio, panadapter: pan, waterfall: waterfall)
        if let index = displays.firstIndex(where: { $0.panadapter.id == id }) {
            guard displays[index].id != params.id else { return }
            displays[index] = params
        } else {
            displays.append(params)
        }
        log("Waterfall added: id = \(waterfall.id.hex)", .info, #function, #file, #line)
    }

    /// Drops entries matching the removed object so late notifications cannot remove a replacement stream.
    @objc private nonisolated func removed(_ note: Notification) {
        guard let object = note.object as? NSObject else { return }
        let identity = ObjectIdentifier(object)
        let isRadio = object is Radio
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            pending = pending.filter { entry in
                isRadio ? entry.value.owner != identity : ObjectIdentifier(entry.value.waterfall) != identity
            }
            // Stream IDs can be reused after a reconnect.
            displays.removeAll {
                ObjectIdentifier($0.radio) == identity || ObjectIdentifier($0.panadapter) == identity ||
                    ObjectIdentifier($0.waterfall) == identity
            }
        }
    }
}
