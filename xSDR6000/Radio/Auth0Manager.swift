//
//  Auth0Manager.swift
//  xSDR6000
//
//  Created by Douglas Adams on 2/20/21.
//  Copyright © 2021 Douglas Adams. All rights reserved.
//

import Cocoa
import xLib6000
import JWTDecode

public final class Auth0Manager: Auth0Delegate {
    // ----------------------------------------------------------------------------
    // MARK: - Static properties
    
    static let kServiceName             = ".oauth-token"

    // ----------------------------------------------------------------------------
    // MARK: - Private properties
    
    private var _auth0ViewController: Auth0ViewController?
    private let _log = Logger.sharedInstance.logMessage
    private var _wanManager: WanManager
    private var _radioManager: RadioManager
    private var _userEmail = ""
    
    private let kService = AppDelegate.kAppName + kServiceName

    let kAuth0Domain     = "https://frtest.auth0.com/"
    let kClientId        = "4Y9fEIIsVYyQo5u6jr7yBWc4lV5ugC2m"
    let kRedirect        = "https://frtest.auth0.com/mobile"
    let kResponseType    = "token"
    let kScope           = "openid%20offline_access%20email%20given_name%20family_name%20picture"

    // ----------------------------------------------------------------------------
    // MARK: - Initialization
    
    init(wanServer: WanServer, radioManager: RadioManager) {
        
        _wanManager = wanManager
        _radioManager = radioManager
        
        if let window = NSApplication.shared.mainWindow {
            let auth0Storyboard = NSStoryboard(name: "RadioPicker", bundle: nil)
            _auth0ViewController = auth0Storyboard.instantiateController(withIdentifier: "Auth0Login") as? Auth0ViewController
            _auth0ViewController!.delegate = self

            let state = String.random(length: 16)
            let smartLinkURL =  """
                                \(kAuth0Domain)authorize?client_id=\(kClientId)\
                                &redirect_uri=\(kRedirect)\
                                &response_type=\(kResponseType)\
                                &scope=\(kScope)\
                                &state=\(state)\
                                &device=\(AppDelegate.kAppName)
                                """

            _auth0ViewController!.load(request: URLRequest(url: URL(string: smartLinkURL)!))
            window.contentViewController!.presentAsSheet(_auth0ViewController!)
        }
    }
    
    // ----------------------------------------------------------------------------
    // MARK: - Private methods

    /// Validate an Id Token
    /// - Parameter idToken:        the Id Token
    /// - Returns:                  nil if valid, else a ValidationError
    ///
    private func isValidIdToken(_ idToken: IdToken) -> Bool {
        guard idToken != nil else { return false }
        
        do {
            // attempt to decode it
            let jwt = try decode(jwt: idToken!)
            // is it valid?
            let result = IDTokenValidation(issuer: Auth0ViewController.kAuth0Domain, audience: Auth0ViewController.kClientId).validate(jwt)
            if result == nil {
                // YES, is there an email?
                if let email = jwt.claim(name: "email").string {
                    // YES, save it
                    _userEmail = email
                }
                // is there a picture?
                if let gravatar = jwt.claim(name: "picture").string, let url = URL(string: gravatar) {
                    // YES, get the image
                    if let data = try? Data(contentsOf: url) {
                        _delegate.smartLinkImage(image: NSImage(data: data))
                    }
                }
                return true
                
            } else {
                var explanation = ""
                
                switch result {
                case .expired:                  explanation = "expired"
                case .invalidClaim(let claim):  explanation = "invalid claim - \(claim)"
                case .nonce:                    explanation = "nonce"
                case .none:                     explanation = "nil token"
                }
                _log("WanManager, SmartLink login: Id Token INVALID: \(explanation)", .error, #function, #file, #line)
                return false
            }
        } catch {
            _log("WanManager, error decoding Id Token", .error, #function, #file, #line)
            return false
        }
    }
    
    // ----------------------------------------------------------------------------
    // MARK: - Auth0Delegate methods
    
    /// Set the id and refresh token
    ///
    /// - Parameters:
    ///   - idToken:        id Token string
    ///   - refreshToken:   refresh Token string
    ///
    func setTokens(idToken: String, refreshToken: String) {
        if isValidIdToken(idToken) {
            
            // save the Refresh Token (in Keychain)
            Keychain.set(kService, account: _userEmail, data: refreshToken)
            
            // save Id Token & note that we are logged in
            _previousIdToken = idToken
            _log("Auth0Manager: tokens received", .error, #function, #file, #line)
            
            if _wanServer.connect(appName: AppDelegate.kAppName, platform: "macOS", idToken: idToken) {
                _radioManager.smartLinkWasLoggedIn = true
                _radioManager.smartLinkIsLoggedIn = true
            }
        }
    }
    
    func dismissAuth0Sheet() {
        _auth0ViewController!.dismiss(nil)
        _auth0ViewController = nil
        _log("WanManager, Auth0 view unloaded", .error, #function, #file, #line)
        
        _wanManager.showRadioPicker()
    }
}
