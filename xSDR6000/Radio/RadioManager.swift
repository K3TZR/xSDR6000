//
//  RadioManager.swift
//  xSDR6000
//
//  Created by Douglas Adams on 5/14/20.
//  Copyright © 2020 Douglas Adams. All rights reserved.
//

import Cocoa
import xLib6000

public final class RadioManager: NSObject {
    
    // swiftlint:disable colon
    // ----------------------------------------------------------------------------
    // MARK: - Private properties
    
    private weak var _delegate  : WanManagerDelegate!
    
    private var _activity       : NSObjectProtocol?
    private var _api            = Api.sharedInstance
    private var _clientId       : String?
    private let _log            = AppLogger.sharedInstance.logMessage
    private var _wanManager     : WanManager?
    

    
    // swiftlint:enable colon
    // ----------------------------------------------------------------------------
    // MARK: Initialization
    
    init(delegate: WanManagerDelegate?) {
        super.init()
        
        _delegate = delegate
        
        // Is this necessary???
        _activity = ProcessInfo().beginActivity(options: [.latencyCritical, .idleSystemSleepDisabled], reason: "Performance")
        
        // give the Api access to our logger
        LogProxy.sharedInstance.delegate = AppLogger.sharedInstance
        
        // start Discovery
        _ = Discovery.sharedInstance
        

        if UserDefaults.standard[AppPreferences.smartLinkEnabled] {
            // only log in if we were logged in previously
            if UserDefaults.standard[AppPreferences.smartLinkWasLoggedIn] {
                smartLinkLogin(showPicker: false)
            }
        }
        // get/create a Client Id
        _clientId = clientId()
        
        // schedule the start of other apps (if any)
        scheduleSupportingApps()
        
        addNotifications()
    }
    
    // ----------------------------------------------------------------------------
    // MARK: Internal methods
    
    func smartLinkLogin(showPicker: Bool = true) {
        // instantiate the WanManager
        let manager = WanManager(delegate: _delegate)
        _wanManager = manager
        
        // attempt a SmartLink login using existing credentials
        if manager.smartLinkLogin(UserDefaults.standard[AppPreferences.userEmail]) {
            UserDefaults.standard[AppPreferences.smartLinkWasLoggedIn] = true
            _delegate.setLoggedIn(true)
            if showPicker { _delegate.showRadioPicker() }
            
        } else {
            _delegate.showLogin(.init(showPickerOnDismiss: showPicker || UserDefaults.standard[AppPreferences.defaultRadio] != nil) { [weak manager] id, refresh in
                manager?.setTokens(idToken: id, refreshToken: refresh)
            })
        }
    }
    
    func smartLinkLogout() {
        // remember the current state
        UserDefaults.standard[AppPreferences.smartLinkWasLoggedIn] = false
        
        //    if let email = UserDefaults.standard[AppPreferences.userEmail] {
        //      // remove the Keychain entry
        //      Keychain.delete( AppDelegate.kAppName + ".oauth-token", account: email)
        //      UserDefaults.standard[AppPreferences.userEmail] = nil
        //    }
        Discovery.sharedInstance.removeSmartLinkRadios()
        
        _wanManager?.smartLinkLogout()
        _wanManager = nil
    }
    
    func openWanRadio(_ serialNumber: String, holePunchPort: Int) {
        _wanManager?.openRadio(serialNumber, holePunchPort: holePunchPort)
    }
    
    func closeWanRadio(_ serialNumber: String) {
        _wanManager?.closeRadio(serialNumber)
    }
    
    func testWanConnection(_ serialNumber: String) {
        _wanManager?.testConnection(serialNumber)
    }
    
    /// Connect the selected Radio
    ///
    /// - Parameters:
    ///   - packet:               the DiscoveryPacket for the desired radio
    ///   - pendingDisconnect:    type, if any
    /// - Returns:                success / failure
    ///
    func connectRadio(_ packet: DiscoveryPacket, isGui: Bool = true, pendingDisconnect: Api.PendingDisconnect = .none) {
        // connect to the radio
        _api.connect(packet,
                     station: AppDelegate.kAppName,
                     program: AppDelegate.kAppName,
                     clientId: _clientId,
                     isGui: isGui,
                     wanHandle: packet.wanHandle,
                     pendingDisconnect: pendingDisconnect)
    }
    
    // ----------------------------------------------------------------------------
    // MARK: - Private methods
    
    private func scheduleSupportingApps() {
        UserDefaults.standard[AppPreferences.supportingApps].forEach({
            
            // if the app is enabled
            if $0[SupportingAppKeys.kEnabled] as? Bool ?? false {
                
                // get the App name
                let appName = ($0[SupportingAppKeys.kAppName] as? String ?? "")
                
                // get the startup delay (ms)
                let delay = ($0[SupportingAppKeys.kDelay] as? Bool ?? false) ? $0[SupportingAppKeys.kInterval] as? Int ?? 0 : 0
                
                // get the Cmd Line parameters
                //        let parameters = $0[SupportingAppKeys.kParameters] as! String
                
                guard !appName.isEmpty else { return }
                DispatchQueue.main.asyncAfter(deadline: .now() + .seconds(delay)) {
                    // Preferences store app names, so let Launch Services resolve them by name.
                    let launcher = Process()
                    launcher.executableURL = URL(fileURLWithPath: "/usr/bin/open")
                    launcher.arguments = ["-a", appName]
                    do {
                        try launcher.run()
                    } catch {
                        AppLogger.sharedInstance.logMessage("Could not launch \(appName): \(error.localizedDescription)",
                                                         .error, #function, #file, #line)
                    }
                }
            }
        })
    }
    
    /// Produce a Client Id (UUID)
    ///
    /// - Returns:                a UUID
    ///
    private func clientId() -> String {
        if let id = UserDefaults.standard[AppPreferences.clientId] { return id }
        let id = UUID().uuidString
        UserDefaults.standard[AppPreferences.clientId] = id
        return id
    }
    
    // ----------------------------------------------------------------------------
    // MARK: - Notification Methods
    
    /// Add subscriptions to Notifications
    ///
    private func addNotifications() {
        NCtr.makeObserver(self, with: #selector(tcpDidDisconnect(_:)), of: .tcpDidDisconnect)
    }
    
    /// Process .tcpDidDisconnect Notification
    ///
    /// - Parameter note:         a Notification instance
    ///
    @objc private func tcpDidDisconnect(_ note: Notification) {
        // get the reason
        if let reason = note.object as? String {
            
            Api.sharedInstance.disconnect(reason: reason)

            // TCP connection disconnected
            if reason != "User Initiated" {
                
                // alert if other than normal
                DispatchQueue.main.sync {
                    let alert = NSAlert()
                    alert.alertStyle = .informational
                    alert.messageText = AppDelegate.kAppName + " has been disconnected."
                    alert.informativeText = reason
                    alert.addButton(withTitle: "Ok")
                    //        alert.beginSheetModal(for: NSApplication.shared.mainWindow!, completionHandler: { (response) in })
                    alert.runModal()
                }
            }
        }
    }
}
