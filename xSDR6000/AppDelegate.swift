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

  nonisolated static let kAppName = "xSDR6000"

  let radio = RadioWindowModel()

  func applicationWillTerminate(_ notification: Notification) {
    radio.shutdown()
  }

  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {    
    return true
  }
}
