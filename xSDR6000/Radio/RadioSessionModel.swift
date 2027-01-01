// Coordinates session startup and connection changes with the window presenter.

import Foundation
import Observation
import xLib6000

@MainActor
protocol RadioSessionPresenter: AnyObject {
    func sessionReady()
    func sessionClosed()
}

@MainActor @Observable
final class RadioSessionModel: NSObject {
    static func toggleTransmit() {
        Api.sharedInstance.radio?.findActiveSlice()?.txEnabled.toggle()
    }

    let presentation = RadioPresentation()
    let manager: RadioManager
    let toolbar: RadioToolbarModel
    private(set) var radio: Radio?
    private(set) var isReady = false
    @ObservationIgnored weak var presenter: RadioSessionPresenter?
    @ObservationIgnored private var pending: Task<Void, Never>?
    @ObservationIgnored private weak var pingRadio: Radio?
    private let api = Api.sharedInstance
    private let log = AppLogger.sharedInstance.logMessage

    var windowTitle: String {
        guard let radio else { return "" }
        let location = radio.packet.isWan ? "SmartLink" : "Local"
        return "\(radio.packet.nickname) v\(radio.version.string) \(location)"
    }

    init(manager: RadioManager, toolbar: RadioToolbarModel) {
        self.manager = manager
        self.toolbar = toolbar
        super.init()
    }

    func start() {
        NCtr.makeObserver(self, with: #selector(added), of: .radioHasBeenAdded)
        NCtr.makeObserver(self, with: #selector(removing), of: .radioWillBeRemoved)
        NCtr.makeObserver(self, with: #selector(ping), of: .tcpPingResponse)
        if UserDefaults.standard[AppPreferences.defaultRadio] != nil { findDefault() }
    }

    func toggleConnection() {
        if radio == nil { findDefault() } else { disconnect() }
    }

    func disconnect() {
        pending?.cancel()
        pending = nil
        if api.state != .clientDisconnected { api.disconnect(reason: "User Initiated") }
    }

    func showPicker() {
        pending?.cancel()
        pending = nil
        presentation.showPicker()
    }

    private func findDefault() {
        pending?.cancel()
        guard let selection = UserDefaults.standard[AppPreferences.defaultRadio] else { showPicker(); return }
        pending = Task { [weak self] in
            // Start the discovery timeout after automatic SmartLink authentication.
            await self?.manager.loginTask?.value
            for attempt in 0...4 {
                guard !Task.isCancelled else { return }
                if let packet = Discovery.sharedInstance.defaultFound(selection) {
                    self?.open(packet)
                    return
                }
                if attempt < 4 { try? await Task.sleep(for: .seconds(1)) }
            }
            _ = await self?.presentation.chooseConnectionAction(title: "Default Radio NOT found",
                message: "", options: ["OK"], warning: true)
            if !Task.isCancelled { self?.showPicker() }
        }
    }

    func open(_ packet: DiscoveryPacket) {
        pending?.cancel()
        if packet.isWan {
            manager.openWanRadio(packet.serialNumber, holePunchPort: packet.negotiatedHolePunchPort)
        } else {
            connect(packet)
        }
    }

    func wanReady(handle: String, serial: String) {
        let discovery = Discovery.sharedInstance
        guard let index = discovery.discoveryPackets.firstIndex(where: { $0.serialNumber == serial && $0.isWan }) else { return }
        discovery.discoveryPackets[index].wanHandle = handle
        connect(discovery.discoveryPackets[index])
    }

    private func connect(_ packet: DiscoveryPacket) {
        pending?.cancel()
        log("OpenRadio initiated: \(packet.nickname)", .debug, #function, #file, #line)
        let clients = packet.guiClients
        let modern = Version(packet.firmwareVersion).isNewApi
        switch (modern, packet.status.lowercased(), clients.count) {
        case (false, "available", _), (true, "available", 0):
            manager.connectRadio(packet)
        case (false, "in_use", _):
            pending = Task { [weak self] in
                let choice = await self?.presentation.chooseConnectionAction(
                    title: "Radio is connected to another Client", message: "Close the Client?",
                    options: ["Close current client", "Cancel"], warning: true)
                guard choice == 0, !Task.isCancelled else { return }
                self?.manager.connectRadio(packet, pendingDisconnect: .oldApi)
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled else { return }
                self?.api.disconnect()
                try? await Task.sleep(for: .seconds(1))
                if !Task.isCancelled { self?.showPicker() }
            }
        case (true, "available", _), (true, "in_use", 2):
            let multiflex = packet.status.lowercased() == "available"
            let title = multiflex ? "Radio is connected to Station: \(clients[0].station)" : "Radio is connected to multiple Stations"
            let second = multiflex ? "Multiflex Connect" : "Close \(clients[1].station)"
            pending = Task { [weak self] in
                let choice = await self?.presentation.chooseConnectionAction(
                    title: title, message: multiflex ? "Choose how to connect." : "Choose a station to close.",
                    options: ["Close \(clients[0].station)", second, nil, "Cancel"], warning: true)
                guard !Task.isCancelled, let choice, choice == 0 || choice == 1 else { return }
                if multiflex && choice == 1 {
                    self?.manager.connectRadio(packet)
                } else {
                    self?.manager.connectRadio(packet, pendingDisconnect: .newApi(handle: clients[choice].handle))
                }
            }
        default:
            break
        }
    }

    func close(_ packet: DiscoveryPacket) {
        pending?.cancel()
        if packet.isWan {
            manager.closeWanRadio(packet.serialNumber)
            return
        }
        let clients = packet.guiClients
        let status = packet.status.lowercased()
        guard Version(packet.firmwareVersion).isNewApi,
              (status == "available" && clients.count == 1 && clients[0].handle != api.connectionHandle)
                || (status == "in_use" && clients.count == 2) else {
            disconnect()
            return
        }
        let app = AppDelegate.kAppName
        let options: [String?] = clients.map { $0.station == app ? nil : "Close \($0.station)" }
        pending = Task { [weak self] in
            let choice = await self?.presentation.chooseConnectionAction(
                title: clients.count == 1 ? "Radio is connected to one Station" : "Radio is connected to multiple Stations",
                message: "Choose a station to close or disconnect \(app).",
                options: options + ["Disconnect \(app)", "Cancel"], warning: false)
            guard !Task.isCancelled, let choice else { return }
            if choice == clients.count {
                self?.disconnect()
            } else if clients.indices.contains(choice), options[choice] != nil {
                self?.api.requestClientDisconnect(packet: packet, handle: clients[choice].handle)
            }
        }
    }

    @objc private nonisolated func added(_ note: Notification) {
        guard let radio = note.object as? Radio else { return }
        let id = ObjectIdentifier(radio)
        DispatchQueue.main.async { [weak self] in
            guard let self, let radio = api.radio, ObjectIdentifier(radio) == id else { return }
            didConnect(radio)
        }
    }

    @objc private nonisolated func ping(_ note: Notification) {
        guard let radio = Api.sharedInstance.radio else { return }
        let id = ObjectIdentifier(radio)
        DispatchQueue.main.async { [weak self] in
            guard let self, let radio = api.radio, ObjectIdentifier(radio) == id else { return }
            didPing(radio)
        }
    }

    @objc private nonisolated func removing(_ note: Notification) {
        guard let radio = note.object as? Radio else { return }
        // xLib clears its radio immediately after this notification returns.
        let id = ObjectIdentifier(radio)
        if Api.sharedInstance.radio === radio, UserDefaults.standard[AppPreferences.macAudioActive] {
            AudioCoordinator.stopStream(on: radio)
        }
        radio.removeAllObjects()
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            if let pingRadio, ObjectIdentifier(pingRadio) == id { self.pingRadio = nil }
            if let current = self.radio, ObjectIdentifier(current) == id { didDisconnect(current) }
        }
    }

    func didConnect(_ current: Radio) {
        guard radio !== current else { return }
        radio = current
        isReady = false
        toolbar.connect(current)
        log("Radio initialized: \(current.nickname), v\(current.packet.firmwareVersion)", .info, #function, #file, #line)
        if pingRadio === current { didPing(current) }
    }

    func didPing(_ current: Radio) {
        pingRadio = current
        guard radio === current, !isReady else { return }
        isReady = true
        presenter?.sessionReady()
    }

    func didDisconnect(_ current: Radio) {
        if pingRadio === current { pingRadio = nil }
        guard radio === current else { return }
        isReady = false
        radio = nil
        toolbar.disconnect(current)
        presenter?.sessionClosed()
        log("Radio removed: \(current.nickname)", .info, #function, #file, #line)
    }
}
