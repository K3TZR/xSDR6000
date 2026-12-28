//
//  AppDelegate.swift
//  xSDR6000
//
//  Created by Douglas Adams on 10/7/15.
//  Copyright © 2015 Douglas Adams. All rights reserved.
//

import Cocoa

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {

  static let kAppName = "xSDR6000"

  let radio = RadioWindowModel()

  func applicationWillTerminate(_ notification: Notification) {
    radio.shutdown()
  }

  private var preferencesWindowController: PreferencesWindowController?

  private var profilesWindowController: ProfilesWindowController?

  private var helpWindowController: HelpWindowController?

  @IBAction func showHelpManual(_ sender: Any?) {
    if helpWindowController == nil {
      let controller = HelpWindowController()
      controller.onClose = { [weak self] in self?.helpWindowController = nil }
      helpWindowController = controller
    }
    helpWindowController?.showWindow(sender)
    helpWindowController?.window?.deminiaturize(sender)
    helpWindowController?.window?.makeKeyAndOrderFront(sender)
  }

  @IBAction func showProfiles(_ sender: Any?) {
    if profilesWindowController == nil {
      let controller = ProfilesWindowController()
      controller.onClose = { [weak self] in self?.profilesWindowController = nil }
      profilesWindowController = controller
    }
    profilesWindowController?.showWindow(sender)
    profilesWindowController?.window?.deminiaturize(sender)
    profilesWindowController?.window?.makeKeyAndOrderFront(sender)
  }

  @IBAction func showPreferences(_ sender: Any?) {
    if preferencesWindowController == nil {
      let controller = PreferencesWindowController()
      controller.onClose = { [weak self] in self?.preferencesWindowController = nil }
      preferencesWindowController = controller
    }
    preferencesWindowController?.showWindow(sender)
    preferencesWindowController?.window?.deminiaturize(sender)
    preferencesWindowController?.window?.makeKeyAndOrderFront(sender)
  }
    
  // ----------------------------------------------------------------------------
  // MARK: - Internal methods
  
  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {    
    return true
  }
}
