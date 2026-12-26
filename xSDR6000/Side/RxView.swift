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

// MARK: - Rx model

@MainActor @Observable
final class RxModel {
    typealias Receiver = xLib6000.Slice
    let slice: Receiver
    private let radio: Radio
    @ObservationIgnored private var observations = [NSKeyValueObservation]()
    let split: ReceiverSplit
    var splitDistance = Defaults.splitDistance { didSet { Defaults.splitDistance = splitDistance } }
    private(set) var frequency: Int = 0
    private(set) var filterLow: Int = 0
    private(set) var filterHigh: Int = 0
    private(set) var audioGain: Int = 0
    private(set) var audioPan: Int = 0
    private(set) var agcOffLevel: Int = 0
    private(set) var agcThreshold: Int = 0
    private(set) var nbLevel: Int = 0
    private(set) var nrLevel: Int = 0
    private(set) var anfLevel: Int = 0
    private(set) var apfLevel: Int = 0
    private(set) var wnbLevel: Int = 0
    private(set) var ritOffset: Int = 0
    private(set) var xitOffset: Int = 0
    private(set) var step: Int = 0
    private(set) var daxChannel: Int = 0
    private(set) var audioMute: Bool = false
    private(set) var nbEnabled: Bool = false
    private(set) var nrEnabled: Bool = false
    private(set) var anfEnabled: Bool = false
    private(set) var apfEnabled: Bool = false
    private(set) var wnbEnabled: Bool = false
    private(set) var ritEnabled: Bool = false
    private(set) var xitEnabled: Bool = false
    private(set) var locked: Bool = false
    private(set) var txEnabled: Bool = false
    private(set) var qskEnabled: Bool = false
    private(set) var mode: String = ""
    private(set) var rxAnt: String = ""
    private(set) var txAnt: String = ""
    private(set) var agcMode: String = ""
    private(set) var modeList: [String] = [String]()
    private(set) var rxAntList: [String] = [String]()
    private(set) var txAntList: [String] = [String]()
    private(set) var sliceLetter: String? = nil

    init(slice: Receiver, radio: Radio, split: ReceiverSplit) {
        self.split = split
        self.slice = slice
        self.radio = radio
        observe(\.frequency, \.frequency)
        observe(\.filterLow, \.filterLow)
        observe(\.filterHigh, \.filterHigh)
        observe(\.audioGain, \.audioGain)
        observe(\.audioPan, \.audioPan)
        observe(\.agcOffLevel, \.agcOffLevel)
        observe(\.agcThreshold, \.agcThreshold)
        observe(\.nbLevel, \.nbLevel)
        observe(\.nrLevel, \.nrLevel)
        observe(\.anfLevel, \.anfLevel)
        observe(\.apfLevel, \.apfLevel)
        observe(\.wnbLevel, \.wnbLevel)
        observe(\.ritOffset, \.ritOffset)
        observe(\.xitOffset, \.xitOffset)
        observe(\.step, \.step)
        observe(\.daxChannel, \.daxChannel)
        observe(\.audioMute, \.audioMute)
        observe(\.nbEnabled, \.nbEnabled)
        observe(\.nrEnabled, \.nrEnabled)
        observe(\.anfEnabled, \.anfEnabled)
        observe(\.apfEnabled, \.apfEnabled)
        observe(\.wnbEnabled, \.wnbEnabled)
        observe(\.ritEnabled, \.ritEnabled)
        observe(\.xitEnabled, \.xitEnabled)
        observe(\.locked, \.locked)
        observe(\.txEnabled, \.txEnabled)
        observe(\.qskEnabled, \.qskEnabled)
        observe(\.mode, \.mode)
        observe(\.rxAnt, \.rxAnt)
        observe(\.txAnt, \.txAnt)
        observe(\.agcMode, \.agcMode)
        observe(\.modeList, \.modeList)
        observe(\.rxAntList, \.rxAntList)
        observe(\.txAntList, \.txAntList)
        observe(\.sliceLetter, \.sliceLetter)
    }

    private func observe<Value>(_ key: KeyPath<Receiver, Value>,
                                _ local: ReferenceWritableKeyPath<RxModel, Value>) {
        observations.append(slice.observe(key) { [weak self] _, _ in
            DispatchQueue.main.async {
                guard let self else { return }
                self[keyPath: local] = self.slice[keyPath: key]
            }
        })
        self[keyPath: local] = self.slice[keyPath: key]
    }

    func binding<Value>(_ local: KeyPath<RxModel, Value>,
                        _ key: ReferenceWritableKeyPath<Receiver, Value>) -> Binding<Value> {
        Binding(get: { self[keyPath: local] }, set: { self.slice[keyPath: key] = $0 })
    }

    var letter: String {
        if let sliceLetter, !sliceLetter.isEmpty { return sliceLetter }
        let letters = Array("ABCDEFGH")
        let index = Int(slice.id)
        return letters.indices.contains(index) ? String(letters[index]) : String(index)
    }

    func tune(_ mhz: Double) {
        guard mhz.isFinite, mhz > 0.001001, mhz < 74.00001, !slice.locked else { return }
        let previous = slice.frequency
        let next = Int((mhz * 1_000_000).rounded())
        guard previous != next else { return }
        let pan = radio.panadapters[slice.panadapterId]
        let center = pan?.center
        slice.frequency = next
        if let center { pan?.center = center + next - previous }
    }

    func toggleSplit() {
        split.toggle(radio: radio, slice: slice, distance: splitDistance)
    }
}

// Creating the split can change the active slice before the reply arrives.
@MainActor @Observable
final class ReceiverSplit {
    private(set) var splitID: ObjectId?
    private(set) var requestingSplit = false

    func toggle(radio: Radio, slice: xLib6000.Slice, distance: Int) {
        if let splitID {
            radio.slices[splitID]?.remove()
            self.splitID = nil
            return
        }
        guard !requestingSplit, let pan = radio.panadapters[slice.panadapterId] else { return }
        requestingSplit = true
        radio.requestSlice(panadapter: pan, frequency: slice.frequency + distance) { [weak self] _, _, response, reply in
            DispatchQueue.main.async {
                self?.requestingSplit = false
                if response == Api.kNoError { self?.splitID = reply.objectId }
            }
        }
    }

    func removed(_ other: xLib6000.Slice) {
        if splitID == other.id { splitID = nil }
    }
}
