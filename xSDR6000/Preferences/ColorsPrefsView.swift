// Binds spectrum, grid, and slice color choices to their saved preferences.

import SwiftUI

struct ColorsPrefsView: View {
    private let display = [
        ColorPreference("Spectrum", AppPreferences.spectrum),
        ColorPreference("Background", AppPreferences.spectrumBackground),
        ColorPreference("Freq legend", AppPreferences.frequencyLegend),
        ColorPreference("dB legend", AppPreferences.dbLegend),
        ColorPreference("Grid lines", AppPreferences.gridLine),
        ColorPreference("Active TNF", AppPreferences.tnfActive),
        ColorPreference("Inactive TNF", AppPreferences.tnfInactive)
    ]
    private let overlays = [
        ColorPreference("Active slice", AppPreferences.sliceActive),
        ColorPreference("Inactive slice", AppPreferences.sliceInactive),
        ColorPreference("Slice filter", AppPreferences.sliceFilter),
        ColorPreference("Marker", AppPreferences.marker),
        ColorPreference("Segment edge", AppPreferences.markerSegment),
        ColorPreference("Band edge", AppPreferences.markerEdge)
    ]

    var body: some View {
        VStack(spacing: 14) {
            HStack(alignment: .top, spacing: 16) {
                group("Panadapter", display)
                group("Slices and markers", overlays)
            }
            Button("Reset All") {
                for item in display + overlays { item.reset() }
            }
        }
    }

    private func group(_ title: String, _ items: [ColorPreference]) -> some View {
        GroupBox(title) {
            VStack(spacing: 8) {
                ForEach(items) { item in
                    HStack {
                        Text(item.title)
                        Spacer()
                        ColorPicker(item.title, selection: item.binding)
                            .labelsHidden()
                        Button("Reset") { item.reset() }
                            .accessibilityLabel("Reset " + item.title)
                    }
                }
            }
            .padding(8)
        }
    }
}

@MainActor @Observable
private final class ColorPreference: Identifiable {
    let title: String
    private let preference: Preference<NSColor>
    private var color: NSColor
    @ObservationIgnored private var observation: PreferenceObservation?

    init(_ title: String, _ preference: Preference<NSColor>) {
        self.title = title
        self.preference = preference
        color = UserDefaults.standard[preference]
        observation = PreferenceObservation([preference.key]) { [weak self] in
            DispatchQueue.main.async { self?.color = UserDefaults.standard[preference] }
        }
    }

    var binding: Binding<Color> {
        Binding(get: { Color(nsColor: self.color) }, set: { self.set(NSColor($0)) })
    }

    func reset() {
        set(preference.defaultValue)
    }

    private func set(_ value: NSColor) {
        color = value
        UserDefaults.standard[preference] = value
    }
}
