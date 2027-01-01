// Routes sidebar selections to the corresponding settings and manages shared radio state.

import SwiftUI
import xLib6000

private enum PreferencesSection: String, CaseIterable, Identifiable {
    case radio, network, gps
    case transmit = "tx"
    case phoneCW = "phone/cw"
    case receive = "rx"
    case filters, xvtr, colors, info

    var id: String { rawValue }

    var title: String {
        switch self {
        case .radio: "Radio"
        case .network: "Network"
        case .gps: "GPS"
        case .transmit: "TX"
        case .phoneCW: "Phone/CW"
        case .receive: "RX"
        case .filters: "Filters"
        case .xvtr: "XVTR"
        case .colors: "Colors"
        case .info: "Info"
        }
    }

    var symbol: String {
        switch self {
        case .radio: "radio"
        case .network: "network"
        case .gps: "location"
        case .transmit: "antenna.radiowaves.left.and.right"
        case .phoneCW: "mic"
        case .receive: "headphones"
        case .filters: "slider.horizontal.3"
        case .xvtr: "arrow.left.arrow.right"
        case .colors: "paintpalette"
        case .info: "info.circle"
        }
    }
}

struct PreferencesView: View {
    @State private var model = PreferencesModel()
    @AppStorage(AppPreferences.preferencesTabId.key) private var selection: PreferencesSection = .radio

    var body: some View {
        NavigationSplitView {
            List(PreferencesSection.allCases, selection: $selection) { section in
                Label(section.title, systemImage: section.symbol)
                    .tag(section)
            }
            .listStyle(.sidebar)
            .navigationSplitViewColumnWidth(165)
        } detail: {
            detail
                .padding(16)
                .frame(minWidth: 600, maxWidth: .infinity, minHeight: 400, maxHeight: .infinity)
        }
        .frame(minWidth: 780, minHeight: 420)
        .onAppear {
            AppLogger.sharedInstance.logMessage("Preferences window opened", .debug, #function, #file, #line)
        }
        .onDisappear {
            if NSColorPanel.shared.isVisible { NSColorPanel.shared.performClose(nil) }
            AppLogger.sharedInstance.logMessage("Preferences window closed", .debug, #function, #file, #line)
        }
        .onChange(of: selection) { _, _ in
            if NSColorPanel.shared.isVisible { NSColorPanel.shared.performClose(nil) }
        }
    }

    @ViewBuilder
    private var detail: some View {
        switch selection {
        case .gps: GpsPrefsView()
        case .xvtr: XvtrPrefsView()
        case .colors: ColorsPrefsView()
        case .info: InfoPrefsView(radioVersion: model.connection?.radio.version.longString ?? "")
        default:
            if let connection = model.connection {
                radioPane(connection).id(ObjectIdentifier(connection))
            } else {
                ContentUnavailableView("No radio connected", systemImage: "antenna.radiowaves.left.and.right.slash")
            }
        }
    }

    @ViewBuilder
    private func radioPane(_ connection: RadioPreferences) -> some View {
        switch selection {
        case .radio: RadioPrefsView(model: connection.general)
        case .network: NetworkPrefsView(model: connection.network)
        case .transmit: TXPrefsView(model: connection.transmit)
        case .phoneCW: PCWPrefsView(model: connection.phoneCW)
        case .receive: RxPrefsView(model: connection.receive)
        case .filters: FiltersPrefsView(model: connection.filters)
        default: EmptyView()
        }
    }
}

// Keep drafts and observers for visited panes only, scoped to one radio.
@MainActor
final class RadioPreferences {
    let radio: Radio
    lazy var general = RadioPrefsModel(radio)
    lazy var network = NetworkPrefsModel(radio)
    lazy var transmit = TXPrefsModel(radio)
    lazy var phoneCW = PCWPrefsModel(radio)
    lazy var receive = RxPrefsModel(radio)
    lazy var filters = FiltersPrefsModel(radio)

    init(_ radio: Radio) {
        self.radio = radio
    }
}

@MainActor @Observable
final class PreferencesModel: NSObject {
    private(set) var connection: RadioPreferences?

    override init() {
        super.init()
        NCtr.makeObserver(self, with: #selector(added), of: .radioHasBeenAdded)
        NCtr.makeObserver(self, with: #selector(removed), of: .radioWillBeRemoved)
        connection = Api.sharedInstance.radio.map(RadioPreferences.init)
    }

    @objc private func added(_ note: Notification) {
        guard let radio = note.object as? Radio else { return }
        DispatchQueue.main.async { [weak self] in
            guard Api.sharedInstance.radio === radio, self?.connection?.radio !== radio else { return }
            self?.connection = RadioPreferences(radio)
        }
    }

    @objc private func removed(_ note: Notification) {
        guard let radio = note.object as? Radio else { return }
        DispatchQueue.main.async { [weak self] in
            if self?.connection?.radio === radio { self?.connection = nil }
        }
    }
}
