//
//  RadioPickerView.swift
//  CommonCode
//
//  Created by Mario Illgen on 08.02.18.
//  Copyright © 2018 Mario Illgen. All rights reserved.
//

import SwiftUI
import SwiftyUserDefaults
import xLib6000

// MARK: - RadioPicker delegate protocol

@MainActor
protocol RadioPickerDelegate: AnyObject {

    var smartLinkEnabled: Bool {get}
    var smartLinkIsLoggedIn: Bool {get}
    var smartLinkUser: String? {get}
    var smartLinkCall: String? {get}
    var smartLinkImage: NSImage? {get}

    /// Open the selected Radio
    /// - Parameters:
    ///   - packet:           a DiscoveryPacket
    ///
    func openSelectedRadio(_ packet: DiscoveryPacket)

    /// Close the selected Radio
    /// - Parameters:
    ///   - packet:           a DiscoveryPacket
    ///
    func closeSelectedRadio(_ packet: DiscoveryPacket)

    /// Test the Wan connection
    ///
    /// - Parameter packet:   a Discovery packet
    ///
    func testWanConnection(_ packet: DiscoveryPacket)

    /// Login to SmartLink
    ///
    func smartLinkLogin()

    /// Logout of SmartLink
    ///
    func smartLinkLogout()
}

// MARK: - Radio picker

struct RadioPickerView: View {
    @Bindable var model: RadioPickerModel
    let close: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            HStack(spacing: 12) {
                if let image = model.image {
                    Image(nsImage: image).resizable().scaledToFill()
                        .frame(width: 40, height: 40).clipShape(Circle())
                } else {
                    Image(systemName: "person.crop.circle")
                        .font(.largeTitle).foregroundStyle(.secondary)
                }
                VStack(alignment: .leading) {
                    Text(model.user ?? "SmartLink").font(.headline)
                    Text(model.accountStatus).foregroundStyle(.secondary)
                }
                Spacer()
                Button(model.loggedIn ? "Log Out" : "Log In") { model.toggleLogin() }
                    .disabled(!model.enabled)
            }

            Text("Select a Radio")
                .font(.title)
                .padding(.vertical, -8)
          
            Table(model.rows, selection: $model.selection) {
                TableColumn("Type") { row in
                    HStack(spacing: 4) {
                        if row.id == model.defaultID {
                            Image(systemName: "star.fill").accessibilityLabel("Default radio")
                        }
                        Text(row.packet.isWan ? "SMARTLINK" : "LOCAL")
                    }
                    .foregroundStyle(row.id == model.defaultID ? Color.red : Color.primary)
                }.width(115)
                TableColumn("Name") { row in Text(row.packet.nickname) }
                TableColumn("Status") { row in Text(row.packet.status) }
                TableColumn("Stations") { row in Text(row.stations) }
                TableColumn("IP Address") { row in Text(row.packet.publicIp) }.width(min: 115, ideal: 130)
            }
            .contextMenu(forSelectionType: String.self) { ids in
                if let id = ids.first {
                    Button("Set as Default") { model.setDefault(id) }
                    Button("Clear Default") { model.setDefault(nil) }
                        .disabled(model.defaultID == nil)
                }
            } primaryAction: { ids in
                if let id = ids.first { activate(id) }
            }
            .overlay {
                if model.rows.isEmpty {
                    ContentUnavailableView("No radios found", systemImage: "radio")
                }
            }

            HStack {
                Button(model.selectionIsDefault ? "Clear Default" : "Set as Default") {
                    if let id = model.selection {
                        model.setDefault(model.selectionIsDefault ? nil : id)
                    }
                }
                .disabled(model.selected == nil)

                Button("Smartlink Test") { model.test() }.disabled(!model.canTest)
                switch model.testStatus {
                case .idle: EmptyView()
                case .testing: ProgressView().controlSize(.small).accessibilityLabel("Testing connection")
                case .success: Label("Passed", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                case .failure: Label("Failed", systemImage: "xmark.circle.fill").foregroundStyle(.red)
                }
                Spacer()
                Button("Close", action: close).keyboardShortcut(.cancelAction)
                Button(model.connected ? "Disconnect" : "Connect") {
                    if let id = model.selection { activate(id) }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(model.selected == nil)
            }
        }
        .padding(20)
        .frame(width: 720, height: 360)
        .sheet(isPresented: $model.showFailure) {
            SmartLinkTestResultView(results: model.failureResults)
        }
    }

    private func activate(_ id: String) {
        if model.activate(id) { close() }
    }
}

private struct SmartLinkTestResultView: View {
    let results: WanTestConnectionResults?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 16) {
            Text("Smartlink Test Results")
                .font(.title)
                .frame(maxWidth: .infinity, alignment: .center)

            Divider()

            if let results {
                Grid(alignment: .leading, horizontalSpacing: 32, verticalSpacing: 8) {
                    Text("UPnP Ports").fontWeight(.medium).gridCellAnchor(.center)
                    resultRow("TCP", results.upnpTcpPortWorking ? "PASS" : "FAIL")
                    resultRow("UDP", results.upnpUdpPortWorking ? "PASS" : "FAIL")
                    Text("Forwarded Ports").fontWeight(.medium).gridCellAnchor(.center)
                    resultRow("TCP", results.forwardTcpPortWorking ? "PASS" : "FAIL")
                    resultRow("UDP", results.forwardUdpPortWorking ? "PASS" : "FAIL")
                    resultRow("Hole Punch Supported", results.natSupportsHolePunch ? "YES" : "NO")
                }
            } else {
                Text("The connection test timed out.")
            }

            Divider()

            Button("OK") { dismiss() }
                .keyboardShortcut(.defaultAction)
        }
        .frame(width: 280)
        .padding(24)
    }

    private func resultRow(_ label: String, _ value: String) -> some View {
        GridRow {
            Text(label)
                .fixedSize(horizontal: true, vertical: false)
            Text(value)
                .foregroundStyle(value == "PASS" || value == "YES" ? Color.green : Color.red)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }
}

// MARK: - Radio picker model

@MainActor @Observable
final class RadioPickerModel: NSObject {
    struct Row: Identifiable {
        let packet: DiscoveryPacket
        let stations: String
        var id: String { "\(packet.isWan ? "wan" : "local").\(packet.serialNumber)" }

        init(_ packet: DiscoveryPacket) {
            self.packet = packet
            stations = Version(packet.firmwareVersion).isNewApi
                ? packet.guiClientStations.replacingOccurrences(of: ",", with: ", ") : "n/a"
        }
    }

    enum TestStatus { case idle, testing, success, failure }

    private weak var delegate: RadioPickerDelegate?
    @ObservationIgnored private var observations: [NSKeyValueObservation] = []
    @ObservationIgnored private var timeout: Task<Void, Never>?
    private(set) var rows: [Row] = []
    private(set) var defaultID = Defaults.defaultRadio
    private(set) var enabled = false
    private(set) var loggedIn = false
    private(set) var user: String?
    private(set) var call: String?
    private(set) var image: NSImage?
    private(set) var testStatus = TestStatus.idle
    private(set) var failureResults: WanTestConnectionResults?
    var showFailure = false
    var selection: String? {
        didSet {
            guard oldValue != selection else { return }
            timeout?.cancel()
            testStatus = .idle
            showFailure = false
        }
    }

    var accountStatus: String {
        guard enabled else { return "Disabled" }
        return call ?? (loggedIn ? "Logged in" : "Logged out")
    }

    var selected: DiscoveryPacket? { rows.first { $0.id == selection }?.packet }
    var selectionIsDefault: Bool { selection != nil && selection == defaultID }
    var connected: Bool { selected.map { Api.sharedInstance.radio?.packet == $0 } ?? false }
    var canTest: Bool { selected?.isWan == true && testStatus != .testing }

    init(delegate: RadioPickerDelegate) {
        self.delegate = delegate
        super.init()
        NCtr.makeObserver(self, with: #selector(changed), of: .discoveredRadios)
        NCtr.makeObserver(self, with: #selector(changed), of: .guiClientHasBeenAdded)
        NCtr.makeObserver(self, with: #selector(changed), of: .guiClientHasBeenRemoved)
        NCtr.makeObserver(self, with: #selector(changed), of: .radioHasBeenAdded)
        NCtr.makeObserver(self, with: #selector(changed), of: .radioWillBeRemoved)
        if let controller = delegate as? MainWindowController {
            observe(controller, \.smartLinkUser)
            observe(controller, \.smartLinkCall)
            observe(controller, \.smartLinkImage)
            observe(controller, \.smartLinkIsLoggedIn)
        }
        refreshAccount()
        update(Discovery.sharedInstance.discoveryPackets)
    }

    private func observe<Value>(_ controller: MainWindowController, _ key: KeyPath<MainWindowController, Value>) {
        observations.append(controller.observe(key) { [weak self] _, _ in
            DispatchQueue.main.async { self?.refreshAccount() }
        })
    }

    private func refreshAccount() {
        enabled = delegate?.smartLinkEnabled == true
        loggedIn = delegate?.smartLinkIsLoggedIn == true
        user = enabled ? delegate?.smartLinkUser : nil
        call = enabled ? delegate?.smartLinkCall : nil
        image = enabled ? delegate?.smartLinkImage : nil
    }

    @objc private func changed(_ notification: Notification) {
        DispatchQueue.main.async { [weak self] in
            self?.update(Discovery.sharedInstance.discoveryPackets)
        }
    }

    // Resolve actions against the same snapshot displayed in the table.
    func update(_ packets: [DiscoveryPacket]) {
        rows = packets.map(Row.init)
        if selected == nil { selection = nil }
    }

    func setDefault(_ id: String?) {
        guard id == nil || rows.contains(where: { $0.id == id }) else { return }
        Defaults.defaultRadio = id
        defaultID = id
    }

    func activate(_ id: String) -> Bool {
        guard let delegate, let packet = rows.first(where: { $0.id == id })?.packet else { return false }
        if Api.sharedInstance.radio?.packet == packet {
            delegate.closeSelectedRadio(packet)
        } else {
            delegate.openSelectedRadio(packet)
        }
        return true
    }

    func toggleLogin() {
        guard enabled else { return }
        if loggedIn {
            delegate?.smartLinkLogout()
            refreshAccount()
        } else {
            delegate?.smartLinkLogin()
        }
    }

    func test() {
        guard canTest, let packet = selected else { return }
        testStatus = .testing
        timeout = Task { [weak self] in
            do {
                try await Task.sleep(for: .seconds(30))
            } catch {
                return
            }
            self?.finishTest(serial: packet.serialNumber, success: false, results: nil)
        }
        delegate?.testWanConnection(packet)
    }

    func finishTest(serial: String, success: Bool, results: WanTestConnectionResults?) {
        guard testStatus == .testing, selected?.serialNumber == serial else { return }
        timeout?.cancel()
        testStatus = success ? .success : .failure
        failureResults = results
        showFailure = !success
    }
}
