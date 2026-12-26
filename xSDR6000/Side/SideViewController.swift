import SwiftUI

// The split view owns one hosting controller for the entire sidebar.
final class SideViewController: NSHostingController<SideView> {
    init() {
        super.init(rootView: SideView(model: SideModel()))
        sizingOptions = []
        view.widthAnchor.constraint(equalToConstant: 311).isActive = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }
}
