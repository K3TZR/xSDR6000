//
//  DbLegendView.swift
//  xSDR6000
//
//  Created by Douglas Adams on 9/30/17.
//  Copyright © 2017 Douglas Adams. All rights reserved.
//

// Positions signal levels along the spectrum and handles vertical scale adjustments.

import Cocoa
import SwiftUI
import xLib6000

struct DbLegendView: View {
    static let stripWidth: CGFloat = 40
    let model: PanadapterModel

    var body: some View {
        _ = model.appearanceRevision
        return DbLegend(
            minimum: model.minimumDbm,
            maximum: model.maximumDbm,
            labelColor: Color(nsColor: UserDefaults.standard[AppPreferences.dbLegend]),
            gridColor: Color(nsColor: UserDefaults.standard[AppPreferences.gridLine]),
            spacings: UserDefaults.standard[AppPreferences.dbLegendSpacings],
            adjustLevel: model.adjustLevel
        )
    }
}

private struct DbLegend: View {
    let minimum: CGFloat
    let maximum: CGFloat
    @AppStorage(AppPreferences.dbLegendSpacing.key) private var dbLegendSpacing = AppPreferences.dbLegendSpacing.defaultValue
    private var spacing: CGFloat { CGFloat(dbLegendSpacing) }
    let labelColor: Color
    let gridColor: Color

    let spacings: [String]
    let adjustLevel: (Bool, CGFloat) -> Void

    @State private var previousTranslation: CGFloat = 0

    var body: some View {
        Canvas { context, size in
            let range = maximum - minimum
            guard range.isFinite, range > 0, spacing > 0 else { return }

            let labelX = size.width - DbLegendView.stripWidth
            var grid = Path()
            let first = (minimum / spacing).rounded(.up) * spacing
            for value in stride(from: first, through: maximum, by: spacing) {
                // Canvas measures down from the top of the spectrum.
                let y = (maximum - value) / range * size.height
                grid.move(to: CGPoint(x: 0, y: y))
                grid.addLine(to: CGPoint(x: labelX, y: y))

                let label = Text(verbatim: String(format: " %4.0f", value == 0 ? 0 : value))
                    .font(.custom("Monaco", fixedSize: 12))
                    .foregroundColor(labelColor)
                context.draw(label, at: CGPoint(x: labelX, y: y), anchor: UnitPoint(x: 0, y: 2.0 / 3.0))
            }
            context.stroke(grid, with: .color(gridColor), lineWidth: 0.4)
        }
        .allowsHitTesting(false)
        .overlay(alignment: .trailing) {
            GeometryReader { geometry in
                Color.clear
                    .contentShape(Rectangle())
                    .gesture(levelDrag(height: geometry.size.height))
                    .contextMenu {
                        ForEach(spacings, id: \.self) { choice in
                            Button("\(choice) dBm") {
                                dbLegendSpacing = choice
                            }
                        }
                    }
            }
            .frame(width: DbLegendView.stripWidth)
        }
    }

    private func levelDrag(height: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 1)
            .onChanged { value in
                let translation = value.translation.height
                adjustLevel(value.startLocation.y < height / 2, translation - previousTranslation)
                previousTranslation = translation
            }
            .onEnded { _ in
                previousTranslation = 0
            }
    }
}
