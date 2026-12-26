import SwiftUI
import SwiftyUserDefaults

struct ColorsPrefsView: View {
    private let display = [
        ColorPreference("Spectrum", \.spectrum),
        ColorPreference("Background", \.spectrumBackground),
        ColorPreference("Freq legend", \.frequencyLegend),
        ColorPreference("dB legend", \.dbLegend),
        ColorPreference("Grid lines", \.gridLine),
        ColorPreference("Active TNF", \.tnfActive),
        ColorPreference("Inactive TNF", \.tnfInactive)
    ]
    private let overlays = [
        ColorPreference("Active slice", \.sliceActive),
        ColorPreference("Inactive slice", \.sliceInactive),
        ColorPreference("Slice filter", \.sliceFilter),
        ColorPreference("Marker", \.marker),
        ColorPreference("Segment edge", \.markerSegment),
        ColorPreference("Band edge", \.markerEdge)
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
    private let key: KeyPath<DefaultsKeys, DefaultsKey<NSColor>>
    private var color: NSColor
    @ObservationIgnored private var observation: DefaultsDisposable?

    init(_ title: String, _ key: KeyPath<DefaultsKeys, DefaultsKey<NSColor>>) {
        self.title = title
        self.key = key
        color = Defaults[dynamicMember: key]
        observation = Defaults.observe(key, options: [.new]) { [weak self] change in
            guard let value = change.newValue else { return }
            DispatchQueue.main.async { self?.color = value }
        }
    }

    var binding: Binding<Color> {
        Binding(get: { Color(nsColor: self.color) }, set: { self.set(NSColor($0)) })
    }

    func reset() {
        if let original = DefaultsKeys()[keyPath: key].defaultValue { set(original) }
    }

    private func set(_ value: NSColor) {
        color = value
        Defaults[dynamicMember: key] = value
    }
}
