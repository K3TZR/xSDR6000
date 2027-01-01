// Maps available bands to button slots and tracks which band is selected.

import SwiftUI
import xLib6000

struct BandButtonView: View {
    @Environment(\.buttonActivity) private var activity
    let model: BandButtonModel

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.fixed(62)), count: 3), spacing: 8) {
            ForEach(model.slots) { slot in
                if slot.number == 0 {
                    Color.clear.frame(height: 24)
                } else {
                    Button {
                        activity?.restart()
                        model.select(slot)
                    } label: {
                        Text(slot.title).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .tint(model.isSelected(slot) ? Color.accentColor : nil)
                    .accessibilityAddTraits(model.isSelected(slot) ? .isSelected : [])
                }
            }
        }
        .frame(width: 202)
    }
}

@MainActor @Observable
final class BandButtonModel {
    struct Slot: Identifiable {
        let id: Int
        let number: Int
        let title: String
    }

    // Empty positions share band number zero, so identify each grid position separately.
    private static func slots(_ bands: [(Int, String)]) -> [Slot] {
        bands.enumerated().map { Slot(id: $0.offset, number: $0.element.0, title: $0.element.1) }
    }

    private static let hfSlots = slots(Band.hfList)
    private static let xvtr = slots(Band.xvtrList)
    private let band: RadioValue<String>
    private var showingXvtr = false
    var slots: [Slot] { showingXvtr ? Self.xvtr : Self.hfSlots }

    init(_ panadapter: Panadapter) {
        band = RadioValue(panadapter, \.band)
    }

    func isSelected(_ slot: Slot) -> Bool {
        slot.number > 0 && (Int(band.value) == slot.number || band.value == slot.title)
    }

    func select(_ slot: Slot) {
        switch slot.number {
        case -1: showingXvtr = true
        case -2: showingXvtr = false
        case 0: break
        default: band.binding.wrappedValue = String(slot.number)
        }
    }
}
