// Translates radio picker actions into SmartLink login, connection, and test requests.

import SwiftUI
import xLib6000

@MainActor @Observable
final class SmartLinkModel: RadioPickerDelegate, WanManagerDelegate {
    @ObservationIgnored weak var session: RadioSessionModel?
    @ObservationIgnored weak var picker: RadioPickerModel?

    private(set) var smartLinkEnabled = UserDefaults.standard[AppPreferences.smartLinkEnabled]
    private(set) var smartLinkIsLoggedIn = false
    private(set) var smartLinkUser: String?
    private(set) var smartLinkCall: String?
    private(set) var smartLinkImage: NSImage?

    func setEnabled(_ enabled: Bool) {
        smartLinkEnabled = enabled
        UserDefaults.standard[AppPreferences.smartLinkEnabled] = enabled
        if enabled { smartLinkLogin() } else { smartLinkLogout() }
    }

    func openSelectedRadio(_ packet: DiscoveryPacket) {
        session?.open(packet)
    }

    /// Close a Radio
    /// - Parameters:
    ///   - packet:       a DiscoveryPacket
    ///
    func closeSelectedRadio(_ packet: DiscoveryPacket) {
        session?.close(packet)
    }

    /// Test the Wan connection
    ///
    /// - Parameter packet:     a DiscoveryPacket
    ///
    func testWanConnection(_ packet: DiscoveryPacket ) {
        session?.manager.testWanConnection(packet.serialNumber)
    }

    func smartLinkLogin() {
        session?.presentation.afterPickerDismissal { [weak self] in
            self?.session?.manager.smartLinkLogin()
        }
    }

    func smartLinkLogout() {
        session?.manager.smartLinkLogout()
        smartLinkIsLoggedIn = false
        smartLinkUser = nil
        smartLinkCall = nil
        smartLinkImage = nil
    }

    nonisolated var userEmail: String? {
        get { UserDefaults.standard[AppPreferences.userEmail] }
        set { UserDefaults.standard[AppPreferences.userEmail] = newValue }
    }

    nonisolated var smartLinkWasLoggedIn: Bool {
        get { UserDefaults.standard[AppPreferences.smartLinkWasLoggedIn] }
        set { UserDefaults.standard[AppPreferences.smartLinkWasLoggedIn] = newValue }
    }

    nonisolated func setLoggedIn(_ loggedIn: Bool) {
        DispatchQueue.main.async { [weak self] in self?.smartLinkIsLoggedIn = loggedIn }
    }

    nonisolated func showLogin(_ login: Auth0Login) {
        // An automatic login can begin before the session has finished initializing.
        DispatchQueue.main.async { [weak self] in self?.session?.presentation.showLogin(login) }
    }

    nonisolated func showRadioPicker() {
        DispatchQueue.main.async { [weak self] in self?.session?.showPicker() }
    }

    nonisolated func smartLinkTestResults(results: WanTestConnectionResults) {
        // was it successful?
        let status = (results.forwardTcpPortWorking == true &&
                        results.forwardUdpPortWorking == true &&
                        results.upnpTcpPortWorking == false &&
                        results.upnpUdpPortWorking == false &&
                        results.natSupportsHolePunch  == false) ||

            (results.forwardTcpPortWorking == false &&
                results.forwardUdpPortWorking == false &&
                results.upnpTcpPortWorking == true &&
                results.upnpUdpPortWorking == true &&
                results.natSupportsHolePunch  == false)
        // Log the result
        var msg = status ? "successfully" : "with errors: "
        if status == false { msg += "\(results.forwardUdpPortWorking), \(results.upnpTcpPortWorking), \(results.upnpUdpPortWorking), \(results.natSupportsHolePunch)" }
        AppLogger.sharedInstance.logMessage("SmartLink Test completed \(msg)", .info, #function, #file, #line)

        DispatchQueue.main.async { [weak self] in
            self?.picker?.finishTest(
                serial: results.radioSerial, success: status, results: results
            )
        }
    }

    nonisolated func smartLinkConnectionReady(handle: String, serial: String) {
        DispatchQueue.main.async { [weak self] in self?.session?.wanReady(handle: handle, serial: serial) }
    }

    nonisolated func smartLinkUserSettings(name: String?, call: String?) {
        DispatchQueue.main.async { [weak self] in
            self?.smartLinkUser = name
            self?.smartLinkCall = call
        }
    }

    nonisolated func smartLinkImage(image: NSImage?) {
        DispatchQueue.main.async { [weak self] in self?.smartLinkImage = image }
    }
}
