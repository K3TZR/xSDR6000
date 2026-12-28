import SwiftUI

// Main.storyboard embeds this host as the radio split view's display item.
final class PanafallsHostingController: NSHostingController<PanafallsView> {
    required init?(coder: NSCoder) {
        super.init(coder: coder, rootView: PanafallsView())
        sizingOptions = []
    }
}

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

// The first pane's background is inside the stack but outside its spectrum split.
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
