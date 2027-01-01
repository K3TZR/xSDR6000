//
//  WanManager.swift
//  xSDR6000
//
//  Created by Douglas Adams on 5/5/20.
//  Copyright © 2020 Douglas Adams. All rights reserved.
//

// Relays WAN server events, connection handles, and test results to the SmartLink delegate.

import Cocoa
import xLib6000

// MARK: - WanManager Delegate protocol

protocol WanManagerDelegate: AnyObject {
    // swiftlint:disable colon
    
    var userEmail               : String? { get set}
    var smartLinkWasLoggedIn    : Bool { get set}
    func setLoggedIn(_ loggedIn: Bool)
    
    func showLogin(_ login: Auth0Login)
    func smartLinkTestResults(results: WanTestConnectionResults)
    func smartLinkConnectionReady(handle: String, serial: String)
    func smartLinkUserSettings(name: String?, call: String?)
    func smartLinkImage(image: NSImage?)
    
    func showRadioPicker()
    // swiftlint:enable colon
}

public final class WanManager: WanServerDelegate {
    
    // MARK: - Static properties
    
    static let kServiceName             = ".oauth-token"
    
    // MARK: - Private properties
    
    private weak var _delegate: WanManagerDelegate!
    
    private let _log                    = AppLogger.sharedInstance.logMessage
    private var _previousIdToken: IdToken?
    private var _imageRequestId: UUID?
    private var _wanServer: WanServer?
    
    // constants
    private let kService                = AppDelegate.kAppName + kServiceName

    // MARK: - Initialization
    
    init(delegate: WanManagerDelegate) {
        _delegate = delegate
        _wanServer = WanServer(delegate: self)
    }
    
    // MARK: - Public methods
    
    /// Open a connection to the SmartLink server using existing credentials
    /// - Parameter auth0Email:     saved email (if any)
    ///
    @MainActor
    public func smartLinkLogin(_ userEmail: String?) async -> Bool {
        // is there an Id Token available?
        if let idToken = await getIdToken(userEmail), !Task.isCancelled {
            // YES, save the ID Token
            _previousIdToken = idToken
            
            _log("WanManager, Smartlink login: saved/refreshed ID Token found", .debug, #function, #file, #line)
            
            // try to connect
            return _wanServer?.connect(appName: AppDelegate.kAppName, platform: "macOS", idToken: idToken) == true
        }
        // NO, user will need to reenter Auth0 user/pwd to authenticate (i.e. obtain credentials)
        _log("WanManager, Smartlink login: saved/refreshed ID Token NOT found", .debug, #function, #file, #line)
        return false
    }
    
    /// Close the connection to the SmartLink server
    ///
    public func smartLinkLogout() {
        _imageRequestId = nil
        _delegate.setLoggedIn(false)
        _wanServer?.disconnect()
        _wanServer = nil
    }
    
    /// Open a SmartLink connection to a Radio
    /// - Parameters:
    ///   - serialNumber:       the serial number of the Radio
    ///   - holePunchPort:      the negotiated Hole Punch port number
    ///
    public func openRadio(_ serialNumber: String, holePunchPort: Int) {
        _wanServer?.sendConnectMessage(for: serialNumber, holePunchPort: holePunchPort)
    }
    
    /// Close the SmartLink connection to a Radio
    /// - Parameter serialNumber:     serial number of the Radio
    ///
    public func closeRadio(_ serialNumber: String) {
        _wanServer?.sendDisconnectMessage(for: serialNumber)
    }
    
    /// Test the connection to the SmartLink server
    /// - Parameter serialNumber:     serial number of the Radio
    ///
    public func testConnection(_ serialNumber: String) {
        _wanServer?.sendTestConnection(for: serialNumber)
    }
    
    // MARK: - Private methods
    
    /// Obtain an Id Token from previous credentials
    /// - Parameter userEmail:      saved email (if any)
    /// - Returns:                  an ID Token (if any)
    ///
    @MainActor
    private func getIdToken(_ userEmail: String?) async -> IdToken? {
        if let previous = _previousIdToken, isValidIdToken(previous) { return previous }
        guard let userEmail,
              let refreshToken = await Keychain.shared.get(kService, account: userEmail),
              !Task.isCancelled else { return nil }
        return await requestIdToken(from: refreshToken, account: userEmail)
    }

    @MainActor
    private func requestIdToken(from refreshToken: String, account: String) async -> IdToken? {
        guard let url = URL(string: "https://frtest.auth0.com/delegation") else { return nil }
        var urlRequest = URLRequest(url: url)
        urlRequest.httpMethod = "POST"
        urlRequest.addValue("application/json", forHTTPHeaderField: "content-type")
        
        // create & populate the dictionary
        var dict = [String: String]()
        dict["client_id"] = Auth0Login.clientID
        dict["grant_type"] = "urn:ietf:params:oauth:grant-type:jwt-bearer"
        dict["refresh_token"] = refreshToken
        dict["target"] = Auth0Login.clientID
        dict["scope"] = "openid email given_name family_name picture"
        
        do {
            urlRequest.httpBody = try JSONSerialization.data(withJSONObject: dict)
            let (data, response) = try await URLSession.shared.data(for: urlRequest)
            try Task.checkCancellation()
            guard let http = response as? HTTPURLResponse else { return nil }
            switch Self.refreshResult(status: http.statusCode, data: data) {
            case .token(let token):
                return isValidIdToken(token) ? token : nil
            case .invalidGrant:
                await Keychain.shared.delete(kService, account: account)
                return nil
            case .failure:
                return nil
            }
        } catch {
            if !Task.isCancelled {
                _log("WanManager, SmartLink token refresh failed", .error, #function, #file, #line)
            }
            return nil
        }
    }

    enum RefreshResult: Equatable {
        case token(String)
        case invalidGrant
        case failure
    }

    // Only an explicit rejection of the refresh grant warrants deleting credentials.
    static func refreshResult(status: Int, data: Data) -> RefreshResult {
        guard let body = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return .failure }
        if status == 400, body["error"] as? String == "invalid_grant" { return .invalidGrant }
        guard (200..<300).contains(status), let token = body["id_token"] as? String,
              !token.isEmpty else { return .failure }
        return .token(token)
    }

    private func isValidIdToken(_ idToken: IdToken?) -> Bool {
        guard let idToken else { return false }
        do {
            let claims = try SmartLinkToken.decode(idToken, issuer: Auth0Login.domain,
                                                   audience: Auth0Login.clientID)
            if let email = claims.email { _delegate.userEmail = email }

            // Ignore responses from earlier tokens or a session that has logged out.
            let requestId = UUID()
            _imageRequestId = requestId
            if let picture = claims.picture, let url = URL(string: picture), url.scheme == "https" {
                URLSession.shared.dataTask(with: url) { [weak self] data, _, error in
                    guard let data, error == nil else { return }
                    DispatchQueue.main.async { [weak self] in
                        guard let self, self._imageRequestId == requestId else { return }
                        self._delegate?.smartLinkImage(image: NSImage(data: data))
                    }
                }.resume()
            }
            return true
        } catch {
            _log("WanManager, SmartLink ID token rejected: \(error)", .error, #function, #file, #line)
            return false
        }
    }

    // MARK: - SmartLink authentication
    
    /// Set the id and refresh token
    ///
    /// - Parameters:
    ///   - idToken:        id Token string
    ///   - refreshToken:   refresh Token string
    ///
    @MainActor
    func setTokens(idToken: String, refreshToken: String) async {
        guard !Task.isCancelled else { return }
        if isValidIdToken(idToken), let email = _delegate.userEmail {
            
            // save the Refresh Token (in Keychain)
            await Keychain.shared.set(kService, account: email, data: refreshToken)
            guard !Task.isCancelled else { return }
            
            // save Id Token & note that we are logged in
            _previousIdToken = idToken
            _log("WanManager, SmartLink login: tokens received", .info, #function, #file, #line)
            
            if _wanServer?.connect(appName: AppDelegate.kAppName, platform: "macOS", idToken: idToken) == true {
                _delegate.smartLinkWasLoggedIn = true
                _delegate.setLoggedIn(true)
            }
        }
    }
    
    // MARK: - WanServerDelegate methods
    
    public func wanSettings(name: String, call: String) {
        _delegate.smartLinkUserSettings(name: name, call: call)
    }
    
    public func wanConnectReady(handle: String, serial: String) {
        _delegate.smartLinkConnectionReady(handle: handle, serial: serial)
    }
    
  public func wanTestResults(_ results: WanTestConnectionResults) {
        _delegate.smartLinkTestResults(results: results)
    }
}
