// Couples demodulation mode selection with the filter widths available for that mode.

import SwiftUI
import xLib6000

struct FlagModeView: View {
    let model: RxModel
    let compact: Bool
    @AppStorage(AppPreferences.quickMode0.key) private var quickMode0 = AppPreferences.quickMode0.defaultValue
    @AppStorage(AppPreferences.quickMode1.key) private var quickMode1 = AppPreferences.quickMode1.defaultValue
    @AppStorage(AppPreferences.quickMode2.key) private var quickMode2 = AppPreferences.quickMode2.defaultValue
    @AppStorage(AppPreferences.quickMode3.key) private var quickMode3 = AppPreferences.quickMode3.defaultValue

    var body: some View {
        ProfilePicker(title: "Mode", choices: model.modeList, selection: model.binding(\.mode, \.mode))
        HStack {
            ForEach(quickModes, id: \.self) { mode in
                Button(mode) { model.slice.mode = mode }
            }
        }
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: compact ? 2 : nil), count: 5), spacing: compact ? 2 : nil) {
            ForEach(SliceFilters.filterValues[model.mode] ?? [], id: \.self) { width in
                Button(compact ? flagWidthLabel(width) : String(width)) {
                    SliceFilters.setFilterWidth(width, forMode: model.mode, andSlice: model.slice)
                }
            }
        }
    }

    private var quickModes: [String] {
        let choices = [quickMode0, quickMode1, quickMode2, quickMode3]
        var seen = Set<String>()
        return choices.map { $0.uppercased() }.filter { model.modeList.contains($0) && seen.insert($0).inserted }
    }
}

func flagWidthLabel(_ width: Int) -> String {
    width >= 1_000 ? String(format: "%.1fk", Double(width) / 1_000) : String(max(0, width))
}

enum SliceFilters {
    // filter values dictionary (by mode)
    static let filterValues = [
        "AM"    : [3_000, 4_000, 5_600, 6_000, 8_000, 10_000, 12_000, 14_000, 16_000, 20_000],
        "SAM"   : [3_000, 4_000, 5_600, 6_000, 8_000, 10_000, 12_000, 14_000, 16_000, 20_000],
        "CW"    : [50, 75, 100, 150, 250, 400, 800, 1_000, 1_500, 3_000],
        "USB"   : [1_200, 1_400, 1_600, 1_800, 2_100, 2_400, 2_700, 2_900, 3_300, 4_000],
        "LSB"   : [1_200, 1_400, 1_600, 1_800, 2_100, 2_400, 2_700, 2_900, 3_300, 4_000],
        "FM"    : [],
        "NFM"   : [],
        "DFM"   : [3_000, 4_000, 6_000, 8_000, 10_000, 12_000, 14_000, 16_000, 18_000, 20_000],
        "DIGU"  : [100, 200, 300, 400, 600, 1_000, 1_500, 2_000, 3_000, 5_000],
        "DIGL"  : [100, 200, 300, 400, 600, 1_000, 1_500, 2_000, 3_000, 5_000],
        "RTTY"  : [250, 300, 350, 400, 450, 500, 750, 1_000, 1_500, 3_000],
        "RAW"   : [1_400, 1_800, 2_100, 2_400, 2_700, 2_900, 3_300, 4_000, 5_000, 6_000],
        "ARQ"   : [1_400, 1_800, 2_100, 2_400, 2_700, 2_900, 3_300, 4_000, 5_000, 6_000],
    ]

    /// Calculate the filter values for a given mode
    /// - Parameters:
    ///   - width: the overall width
    ///   - mode: the mode string
    ///   - slice: a Slice reference
    ///
    static func setFilterWidth(_ width: Int, forMode mode: String, andSlice slice: xLib6000.Slice) {

        var hiCut = 0
        var loCut = 0

        switch mode {
        case "CW", "CWL", "CWU", "AM", "SAM":
            loCut = -1 * width / 2
            hiCut = +1 * width / 2
        case "LSB":
            hiCut = -100
            loCut = hiCut - width
        case "USB":
            loCut = 100
            hiCut = loCut + width
        case "DIGL":
            let offset = -1 * slice.digitalLowerOffset       // offset value from the slice is a positive value!
            loCut = offset - (width / 2)
            hiCut = offset + (width / 2)
            if hiCut > 0 {
                hiCut = 0
                loCut = -1 * width
            }
        case "DIGU":
            let offset = slice.digitalUpperOffset
            loCut = offset - (width / 2)
            hiCut = offset + (width / 2)
            if loCut < 0 {
                loCut = 0
                hiCut = width
            }
        case "RTTY":
            let shift = slice.rttyShift
            let side = (width - shift) / 2
            hiCut = side
            loCut = -1 * (shift + side)

        case "RAW", "ARQ":
            loCut = 100
            hiCut = loCut + width

        default:
            // UNKNOWN MODE, no change
            loCut = slice.filterLow
            hiCut = slice.filterHigh
        }
        slice.filterLow = loCut
        slice.filterHigh = hiCut
    }
}
