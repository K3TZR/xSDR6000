//
//  DbLegendView.swift
//  xSDR6000
//
//  Created by Douglas Adams on 9/30/17.
//  Copyright © 2017 Douglas Adams. All rights reserved.
//

import Cocoa
import SwiftUI
import SwiftyUserDefaults
import xLib6000

public final class DbLegendView: NSView {
    private weak var panadapter: Panadapter?
    private var hostingView: LegendHostingView?
    static let stripWidth: CGFloat = 40

    func configure(panadapter: Panadapter?) {
        self.panadapter = panadapter
        refreshLegend()
    }

    // The frequency canvas underneath handles the rest of the spectrum.
    public override func hitTest(_ point: NSPoint) -> NSView? {
        guard point.x >= frame.maxX - Self.stripWidth else { return nil }
        return super.hitTest(point)
    }

    func containsLegend(_ event: NSEvent) -> Bool {
        let point = convert(event.locationInWindow, from: nil)
        return bounds.contains(point) && point.x >= bounds.maxX - Self.stripWidth
    }

    override public func resetCursorRects() {
        super.resetCursorRects()
        addCursorRect(bounds.divided(atDistance: Self.stripWidth, from: .maxXEdge).slice, cursor: .resizeUpDown)
    }

    func redraw() {
        DispatchQueue.main.async { [weak self] in
            self?.refreshLegend()
        }
    }

    private func refreshLegend() {
        guard let panadapter else {
            hostingView?.removeFromSuperview()
            hostingView = nil
            return
        }

        let legend = DbLegend(
            minimum: panadapter.minDbm,
            maximum: panadapter.maxDbm,
            spacing: CGFloat(Defaults.dbLegendSpacing),
            labelColor: Color(nsColor: Defaults.dbLegend),
            gridColor: Color(nsColor: Defaults.gridLine),
            spacings: Defaults.dbLegendSpacings,
            adjustLevel: { [weak self, weak panadapter] upper, delta in
                guard let panadapter else { return }
                if upper {
                    panadapter.maxDbm += delta
                } else {
                    panadapter.minDbm += delta
                }
                self?.redraw()
            }
        )
        if let hostingView {
            hostingView.rootView = legend
        } else {
            let host = LegendHostingView(rootView: legend)
            host.frame = bounds
            host.autoresizingMask = [.width, .height]
            addSubview(host)
            hostingView = host
        }
    }
}

// Let AppKit handle the spectrum underneath the full-width grid.
private final class LegendHostingView: NSHostingView<DbLegend> {
    override func hitTest(_ point: NSPoint) -> NSView? {
        guard point.x >= frame.maxX - DbLegendView.stripWidth else { return nil }
        return super.hitTest(point)
    }
}

private struct DbLegend: View {
    let minimum: CGFloat
    let maximum: CGFloat
    let spacing: CGFloat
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
        .overlay(alignment: .trailing) {
            GeometryReader { geometry in
                Color.clear
                    .contentShape(Rectangle())
                    .gesture(levelDrag(height: geometry.size.height))
                    .contextMenu {
                        ForEach(spacings, id: \.self) { choice in
                            Button("\(choice) dBm") {
                                Defaults.dbLegendSpacing = choice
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
