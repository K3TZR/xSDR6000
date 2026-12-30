// Tracks activity inside a popover so editing a control can restart its dismissal timer.

import SwiftUI

extension EnvironmentValues {
    @Entry var buttonActivity: ButtonActivity?
}

// Reset the deadline only for user edits. Incoming radio updates can be continuous.
@MainActor
final class ButtonActivity {
    private weak var popover: NSPopover?
    private var dismissal: Task<Void, Never>?

    init(_ popover: NSPopover) {
        self.popover = popover
    }

    func restart() {
        guard let popover, popover.isShown, !popover.isDetached else { return }
        cancel()
        dismissal = Task { [weak popover] in
            do {
                try await Task.sleep(for: .seconds(5))
            } catch {
                return
            }
            guard let popover, !popover.isDetached else { return }
            popover.performClose(nil)
        }
    }

    func cancel() {
        dismissal?.cancel()
        dismissal = nil
    }
}

extension Binding {
    @MainActor
    func tracking(_ activity: ButtonActivity?) -> Binding<Value> {
        Binding(get: { wrappedValue }, set: {
            activity?.restart()
            wrappedValue = $0
        })
    }
}

private struct PopoverBackground: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        (colorScheme == .dark ? Color.black : Color.white)
            .ignoresSafeArea()
    }
}

@MainActor
final class ButtonPopover: NSObject, NSPopoverDelegate {
    private let popover = NSPopover()
    private lazy var activity = ButtonActivity(popover)

    func show<Content: View>(from button: NSView, title: String, @ViewBuilder content: () -> Content) {
        if popover.isDetached {
            popover.contentViewController?.view.window?.makeKeyAndOrderFront(nil)
            return
        }
        guard !popover.isShown else { return }
        let root = content()
            .environment(\.buttonActivity, activity)
            .padding(14)
            .fixedSize()
            .background { PopoverBackground() }
        let controller = NSHostingController(rootView: root)
        controller.title = title
        popover.delegate = self
        popover.behavior = .transient
        popover.contentViewController = controller
        popover.contentSize = controller.view.fittingSize
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minX)
        activity.restart()
    }

    func close() {
        activity.cancel()
        popover.close()
    }

    func popoverShouldDetach(_ popover: NSPopover) -> Bool { true }

    func popoverDidDetach(_ popover: NSPopover) {
        activity.cancel()
    }

    func popoverDidClose(_ notification: Notification) {
        activity.cancel()
        popover.contentViewController = nil
    }
}
