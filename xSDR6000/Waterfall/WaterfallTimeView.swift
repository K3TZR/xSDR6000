//
//  WaterfallTimeView.swift
//  xSDR6000
//
//  Created by Douglas Adams on 10/7/17.
//  Copyright © 2017 Douglas Adams. All rights reserved.
//

import SwiftUI

struct WaterfallTimeView: View {
    @Binding var spacing: String

    var body: some View {
        Canvas { context, size in
            // Metal stretches the visible rows from newest at the top to oldest at the bottom.
            let rows = min(Int(size.height), WaterfallRenderer.historyCapacity)
            guard rows > WaterfallRenderer.rowsPerTick else { return }
            let seconds = max(1, Int(spacing) ?? 5)
            let step = Double(WaterfallRenderer.rowsPerTick) * size.height / Double(rows - 1)
            for index in 1...((rows - 1) / WaterfallRenderer.rowsPerTick) {
                let label = context.resolve(Text("\(index * seconds)")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.white))
                let bounds = label.measure(in: size)
                let y = Double(index) * step
                guard y + bounds.height / 2 <= size.height else { break }

                let tick = CGRect(x: 0, y: y - 0.5, width: 8, height: 1)
                context.fill(Path(tick), with: .color(.white.opacity(0.7)))
                context.draw(label, at: CGPoint(x: size.width - 3, y: y), anchor: .trailing)
            }
        }
        .frame(width: DbLegendView.stripWidth)
        .contentShape(Rectangle())
        .contextMenu {
            Picker("Time spacing", selection: $spacing) {
                ForEach(UserDefaults.standard[AppPreferences.timeLegendSpacings], id: \.self) { value in
                    Text("\(value) s").tag(value)
                }
            }
        }
    }
}
