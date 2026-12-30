// Identifies the color scales available for mapping waterfall intensity to color.

import Foundation

// Raw values are the radio's gradient_index values.
enum WaterfallGradient: Int, CaseIterable, Identifiable {
    case basic = 0
    case dark = 1
    case deuteranopia = 2
    case grayscale = 3
    case purple = 4
    case tritanopia = 5

    var id: Int { rawValue }

    var name: String {
        switch self {
        case .basic: "Basic"
        case .dark: "Dark"
        case .deuteranopia: "Deuteranopia"
        case .grayscale: "Grayscale"
        case .purple: "Purple"
        case .tritanopia: "Tritanopia"
        }
    }

    init(index: Int) {
        self = Self(rawValue: index) ?? .basic
    }

    // Metal reads 256 BGRA pixels. Never pass a short buffer to replace(region:...).
    private static let textures: [Self: [UInt8]] = {
        var result = [Self: [UInt8]]()
        for gradient in allCases {
            guard let url = Bundle.main.url(forResource: gradient.name, withExtension: "tex"),
                  let data = try? Data(contentsOf: url), data.count == 256 * 4 else {
                NSLog("Missing or invalid waterfall gradient: %@", gradient.name)
                continue
            }
            result[gradient] = Array(data)
        }
        return result
    }()

    var bytes: [UInt8] {
        Self.textures[self] ?? Self.textures[.basic] ?? Self.fallback
    }

    private static let fallback: [UInt8] = (UInt8.min...UInt8.max).flatMap { [$0, $0, $0, 255] }
}
