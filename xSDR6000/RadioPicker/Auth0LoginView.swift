//
//  Auth0LoginView.swift
//  CommonCode
//
//  Created by Mario Illgen on 09.02.18.
//  Copyright © 2018 Mario Illgen. All rights reserved.
//

// Interprets browser redirects during SmartLink sign-in and passes the result back to the app.

import SwiftUI
import WebKit

struct Auth0Login {
    static let domain = "https://frtest.auth0.com/"
    static let clientID = "4Y9fEIIsVYyQo5u6jr7yBWc4lV5ugC2m"
    static let redirect = domain + "mobile"

    let state = UUID().uuidString
    let showPickerOnDismiss: Bool
    let receiveTokens: (String, String) -> Void

    var url: URL? {
        var components = URLComponents(string: Self.domain + "authorize")
        components?.queryItems = [
            URLQueryItem(name: "client_id", value: Self.clientID),
            URLQueryItem(name: "redirect_uri", value: Self.redirect),
            URLQueryItem(name: "response_type", value: "token"),
            URLQueryItem(name: "scope", value: "openid offline_access email given_name family_name picture"),
            URLQueryItem(name: "state", value: state),
            URLQueryItem(name: "device", value: AppDelegate.kAppName)
        ]
        return components?.url
    }

    enum Navigation {
        case allow, failed
        case authenticated(String, String)
    }

    func navigation(to url: URL) -> Navigation {
        guard var parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return .failed }
        let fragment = parts.percentEncodedFragment
        parts.fragment = nil
        parts.query = nil
        guard parts.string == Self.redirect else { return .allow }

        // OAuth returns the credentials in the fragment, which must belong to this login.
        guard let fragment, let items = URLComponents(string: "?" + fragment)?.queryItems else { return .failed }
        func value(_ name: String) -> String? {
            let matches = items.filter { $0.name == name }
            guard matches.count == 1, let value = matches.first?.value, !value.isEmpty else { return nil }
            return value
        }
        guard value("state") == state, let id = value("id_token"),
              let refresh = value("refresh_token") else { return .failed }
        return .authenticated(id, refresh)
    }
}

struct Auth0LoginView: View {
    let login: Auth0Login
    let close: () -> Void
    @State private var failed = false

    var body: some View {
        VStack(spacing: 0) {
            if failed {
                ContentUnavailableView {
                    Label("SmartLink sign-in failed", systemImage: "exclamationmark.triangle")
                } actions: {
                    Button("Try Again") { failed = false }
                }
            } else {
                Auth0Browser(login: login, close: close, fail: { failed = true })
            }
            Button("Cancel", action: close)
                .keyboardShortcut(.cancelAction)
                .frame(height: 64)
        }
        .frame(width: 775, height: 509)
    }
}

private struct Auth0Browser: NSViewRepresentable {
    let login: Auth0Login
    let close: () -> Void
    let fail: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        let web = WKWebView(frame: .zero, configuration: config)
        web.navigationDelegate = context.coordinator
        if let url = login.url {
            web.load(URLRequest(url: url))
        } else {
            DispatchQueue.main.async { fail() }
        }
        return web
    }

    func updateNSView(_ web: WKWebView, context: Context) {}

    static func dismantleNSView(_ web: WKWebView, coordinator: Coordinator) {
        web.navigationDelegate = nil
        web.stopLoading()
    }

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate {
        let browser: Auth0Browser
        private var finished = false

        init(_ browser: Auth0Browser) {
            self.browser = browser
        }

        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
            guard !finished, let url = action.request.url else { return .cancel }
            switch browser.login.navigation(to: url) {
            case .allow:
                return .allow
            case .failed:
                finished = true
                browser.fail()
            case .authenticated(let id, let refresh):
                finished = true
                browser.login.receiveTokens(id, refresh)
                browser.close()
            }
            return .cancel
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            handle(error)
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            handle(error)
        }

        private func handle(_ error: Error) {
            let failure = error as NSError
            guard !finished, !(failure.domain == NSURLErrorDomain && failure.code == NSURLErrorCancelled),
                  !(failure.domain == "WebKitErrorDomain" && [101, 102].contains(failure.code)) else { return }
            finished = true
            browser.fail()
        }
    }
}
