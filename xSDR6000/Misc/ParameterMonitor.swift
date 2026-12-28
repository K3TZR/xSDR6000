//
//  ParameterMonitor.swift
//  xSDR6000
//
//  Created by Douglas Adams on 5/12/16.
//  Copyright © 2016 Douglas Adams. All rights reserved.
//

import SwiftUI
import xLib6000

struct ParameterMonitor: View {
    @State private var readings = ParameterReadings()

    var body: some View {
        VStack(spacing: 1) {
            readings.voltage.label.help("Voltage")
            readings.temperature.label.help("PA Temp")
        }
        .font(.system(size: 11, design: .monospaced))
        .accessibilityElement(children: .contain)
    }
}

@MainActor @Observable
private final class ParameterReadings: NSObject {
    struct Reading {
        var text = "----"
        var color = Color.green

        @MainActor var label: some View {
            Text(verbatim: text)
                .frame(width: 68, height: 13)
                .background(color.opacity(0.5))
        }
    }

    var voltage = Reading()
    var temperature = Reading()

    override init() {
        super.init()
        NCtr.makeObserver(self, with: #selector(reset), of: .radioWillBeRemoved)
        NCtr.makeObserver(self, with: #selector(update), of: .paramMeterUpdated)
    }

    @objc private nonisolated func reset(_ note: Notification) {
        DispatchQueue.main.async { [weak self] in
            self?.voltage = Reading()
            self?.temperature = Reading()
        }
    }

    @objc private nonisolated func update(_ note: Notification) {
        guard let meter = note.object as? xLib6000.Meter else { return }
        let name = meter.name
        let value = meter.value
        let color: Color = value <= meter.low ? .yellow : (value >= meter.high ? .red : .green)
        let text = String(format: "%.2f", value)
        DispatchQueue.main.async { [weak self] in
            switch name {
            case xLib6000.Meter.ShortName.voltageAfterFuse.rawValue:
                self?.voltage = Reading(text: text + " v", color: color)
            case xLib6000.Meter.ShortName.temperaturePa.rawValue:
                self?.temperature = Reading(text: text + " c", color: color)
            default:
                break
            }
        }
    }
}
