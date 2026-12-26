import SwiftUI
import SwiftyUserDefaults
import xLib6000

struct RxView: View {
    let model: RxModel
    let signal: MeterReading
    @State private var section: String?

    var body: some View {
        VStack(spacing: 5) {
            HStack(spacing: 4) {
                LevelMeter(.signal, signal)
                SignalLabel(reading: signal)
            }
            HStack(spacing: 5) {
                Text(verbatim: model.letter)
                    .fontWeight(.bold)
                TextField("Frequency (MHz)", value: Binding(
                    get: { Double(model.frequency) / 1_000_000 }, set: model.tune
                ), format: .number.precision(.fractionLength(6)).grouping(.never))
                .font(.system(.body, design: .monospaced))
                .disabled(model.locked)
                Toggle("Lock", isOn: model.binding(\.locked, \.locked))
                Toggle("TX", isOn: model.binding(\.txEnabled, \.txEnabled))
                Button("×") { model.slice.remove() }.accessibilityLabel("Remove slice")
            }
            HStack {
                ProfilePicker(title: "RX antenna", choices: model.rxAntList, selection: model.binding(\.rxAnt, \.rxAnt))
                ProfilePicker(title: "TX antenna", choices: model.txAntList, selection: model.binding(\.txAnt, \.txAnt))
                Text(verbatim: model.mode)
                Text("\(model.filterHigh - model.filterLow) Hz").monospacedDigit()
            }
            HStack(spacing: 4) {
                Toggle("NB", isOn: model.binding(\.nbEnabled, \.nbEnabled))
                Toggle("NR", isOn: model.binding(\.nrEnabled, \.nrEnabled))
                if model.mode == "CW" {
                    Toggle("APF", isOn: model.binding(\.apfEnabled, \.apfEnabled))
                    Toggle("QSK", isOn: model.binding(\.qskEnabled, \.qskEnabled))
                } else {
                    Toggle("ANF", isOn: model.binding(\.anfEnabled, \.anfEnabled))
                        .disabled(!["USB", "LSB"].contains(model.mode))
                }
                Button(model.split.splitID == nil ? "Split" : "End Split") { model.toggleSplit() }
                    .disabled(model.split.requestingSplit)
            }
            HStack(spacing: 4) {
                ForEach(["AUD", "DSP", "MODE", "X/RIT", "DAX"], id: \.self) { tab in
                    Toggle(isOn: Binding(get: { section == tab }, set: { section = $0 ? tab : nil })) {
                        Text(verbatim: tab)
                    }
                }
            }
            if let section {
                Divider()
                RxControls(model: model, section: section)
            }
        }
        .toggleStyle(.button)
        .controlSize(.small)
        .padding(.horizontal, 6)
        .padding(.bottom, 6)
    }
}

private struct RxControls: View {
    @Bindable var model: RxModel
    let section: String

    var body: some View {
        switch section {
        case "AUD":
            HStack {
                Toggle("Mute", isOn: model.binding(\.audioMute, \.audioMute))
                ProfilePicker(title: "AGC", choices: xLib6000.Slice.AgcMode.allCases.map(\.rawValue),
                              selection: model.binding(\.agcMode, \.agcMode))
            }
            RxLevel("Gain", model.binding(\.audioGain, \.audioGain))
            RxLevel("Pan", model.binding(\.audioPan, \.audioPan))
            if model.agcMode.lowercased() == "off" {
                RxLevel("AGC off", model.binding(\.agcOffLevel, \.agcOffLevel))
            } else {
                RxLevel("AGC-T", model.binding(\.agcThreshold, \.agcThreshold))
            }
        case "DSP":
            RxLevel("WNB", model.binding(\.wnbLevel, \.wnbLevel), model.binding(\.wnbEnabled, \.wnbEnabled))
            RxLevel("NB", model.binding(\.nbLevel, \.nbLevel), model.binding(\.nbEnabled, \.nbEnabled))
            RxLevel("NR", model.binding(\.nrLevel, \.nrLevel), model.binding(\.nrEnabled, \.nrEnabled))
            if model.mode == "CW" {
                RxLevel("APF", model.binding(\.apfLevel, \.apfLevel), model.binding(\.apfEnabled, \.apfEnabled))
            } else if ["USB", "LSB"].contains(model.mode) {
                RxLevel("ANF", model.binding(\.anfLevel, \.anfLevel), model.binding(\.anfEnabled, \.anfEnabled))
            }
        case "MODE":
            ProfilePicker(title: "Mode", choices: model.modeList, selection: model.binding(\.mode, \.mode))
            HStack {
                ForEach(quickModes, id: \.self) { mode in
                    Button(mode) { model.slice.mode = mode }
                }
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 5)) {
                ForEach(SliceFilters.filterValues[model.mode] ?? [], id: \.self) { width in
                    Button(String(width)) {
                        SliceFilters.setFilterWidth(width, forMode: model.mode, andSlice: model.slice)
                    }
                }
            }
        case "X/RIT":
            offset("RIT", model.binding(\.ritOffset, \.ritOffset), model.binding(\.ritEnabled, \.ritEnabled))
            offset("XIT", model.binding(\.xitOffset, \.xitOffset), model.binding(\.xitEnabled, \.xitEnabled))
            offset("Step", model.binding(\.step, \.step))
            offset("Split", $model.splitDistance)
        default:
            Picker("DAX", selection: model.binding(\.daxChannel, \.daxChannel)) {
                Text("Off").tag(0)
                ForEach(1..<9) { channel in Text("\(channel)").tag(channel) }
            }
        }
    }

    private var quickModes: [String] {
        let choices = [Defaults.quickMode0, Defaults.quickMode1, Defaults.quickMode2, Defaults.quickMode3]
        var seen = Set<String>()
        return choices.map { $0.uppercased() }.filter { model.modeList.contains($0) && seen.insert($0).inserted }
    }

    private func offset(_ title: LocalizedStringKey, _ value: Binding<Int>, _ enabled: Binding<Bool>? = nil) -> some View {
        HStack {
            if let enabled {
                Toggle(title, isOn: enabled)
                Button("Zero") { value.wrappedValue = 0 }
            } else {
                Text(title)
            }
            TextField(title, value: value, format: .number.grouping(.never))
            Stepper(title, value: value, in: enabled == nil ? -50000...50000 : -1000...1000, step: 10)
                .labelsHidden()
        }
    }
}

private struct RxLevel: View {
    let title: LocalizedStringKey
    @Binding var level: Int
    let enabled: Binding<Bool>?

    init(_ title: LocalizedStringKey, _ level: Binding<Int>, _ enabled: Binding<Bool>? = nil) {
        self.title = title
        _level = level
        self.enabled = enabled
    }

    var body: some View {
        HStack {
            if let enabled {
                Toggle(title, isOn: enabled).frame(width: 60)
            } else {
                Text(title).frame(width: 60)
            }
            Slider(value: Binding(get: { Double(level) }, set: { level = Int($0.rounded()) }), in: 0...100) {
                Text(title)
            }
            .labelsHidden()
            Text(level, format: .number).frame(width: 30)
        }
    }
}

private struct SignalLabel: View {
    let reading: MeterReading

    var body: some View {
        let units = Int((min(-43, max(-127, reading.value)) + 127) / 6)
        Text(verbatim: units <= 9 ? "S\(units)" : "+\((units - 9) * 10)")
            .monospacedDigit()
            .frame(width: 34)
    }
}
