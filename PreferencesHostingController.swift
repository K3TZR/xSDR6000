//
//  PreferencesHostingController.swift
//  xSDR6000
//
//  Created by Douglas Adams on 3/28/21.
//  Copyright © 2021 Douglas Adams. All rights reserved.
//

import SwiftUI

class PreferencesHostingController: NSHostingController<PreferencesView> {
    @objc required dynamic init?(coder: NSCoder) {
        super.init(coder: coder, rootView: PreferencesView())
    }
}
