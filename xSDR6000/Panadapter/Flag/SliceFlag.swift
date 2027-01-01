// Keeps the receiver controls and expanded panels associated with their slice.

import SwiftUI
import xLib6000

// Each slice owns its receiver bindings and meter independently of layout changes.
@MainActor
final class SliceFlagModel: NSObject {
    let receiver: RxModel
    let signal = MeterReading(-127)
    let state: FlagState
    private var activeObservation: NSKeyValueObservation?

    init(slice: xLib6000.Slice, radio: Radio, state: FlagState? = nil) {
        let receiver = RxModel(slice: slice, radio: radio, split: ReceiverSplit())
        self.receiver = receiver
        self.state = state ?? FlagState()
        super.init()
        activeObservation = slice.observe(\.active, options: [.old, .new]) { slice, change in
            if change.oldValue == false, change.newValue == true {
                NCtr.post(.sliceBecameActive, object: slice)
            }
        }
        NCtr.makeObserver(self, with: #selector(meterChanged), of: .sliceMeterUpdated)
        NCtr.makeObserver(self, with: #selector(sliceRemoved), of: .sliceWillBeRemoved)
    }

    @objc private nonisolated func sliceRemoved(_ note: Notification) {
        guard let id = (note.object as? xLib6000.Slice)?.id else { return }
        DispatchQueue.main.async { [weak self] in self?.receiver.split.removed(id: id) }
    }

    @objc private nonisolated func meterChanged(_ note: Notification) {
        guard let meter = note.object as? Meter, meter.name == Meter.ShortName.signalPassband.rawValue,
              let id = meter.group.objectId else { return }
        let value = Double(meter.value)
        guard value.isFinite else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self, self.receiver.slice.id == id else { return }
            self.signal.value = value > -73 ? (value + 73) * 0.6 - 73 : value
        }
    }
}

@MainActor @Observable
final class FlagState {
    var small = false
    var section: String?

    var width: CGFloat {
        small ? 123 : 275
    }

    var height: CGFloat {
        small ? 46 : 90 * (section == nil ? 1 : 2)
    }
}

struct SliceFlag: View {
    @AppStorage(AppPreferences.splitDistance.key) private var splitDistance = AppPreferences.splitDistance.defaultValue
    @AppStorage(AppPreferences.flagBorderEnabled.key) private var flagBorderEnabled = AppPreferences.flagBorderEnabled.defaultValue
    let flag: SliceFlagModel
    let canCollapse: Bool
    let isSplit: Bool
    private var model: RxModel { flag.receiver }
    private var state: FlagState { flag.state }
    private var signal: MeterReading { flag.signal }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 3) {
                if !state.small {
                    FlagReceiverControls(model: model)
                }
                VStack(spacing: 0) {
                    HStack(spacing: 8) {
                        Button("SPLIT") { model.toggleSplit(distance: splitDistance) }
                            .foregroundStyle(model.split.splitID == nil ? Color.secondary : .red)
                            .disabled(isSplit || model.split.requestingSplit)
                        Button("TX") {
                            RadioSessionModel.toggleTransmit()
                        }
                        .foregroundStyle(model.txEnabled ? Color.red : .secondary)
                        Button(model.letter) {
                            state.small.toggle()
                        }
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(.yellow)
                        .disabled(!canCollapse)
                        .accessibilityLabel("Slice \(model.letter)")
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 11, weight: .bold))
                    FlagFrequency(model: model)
                }
                .frame(width: 120)
            }
            .frame(height: state.small ? 46 : 40)
            if !state.small {
                HStack(spacing: 0) {
                    LevelMeter(.signal, signal)
                    SignalLabel(reading: signal)
                }
                .frame(height: 30)
                HStack(spacing: 2) {
                    ForEach(["AUD", "DSP", "MODE", "X/RIT", "DAX"], id: \.self) { section in
                        Button {
                            state.section = state.section == section ? nil : section
                        } label: {
                            Text(verbatim: section == "MODE" ? model.mode : section)
                                .frame(maxWidth: .infinity, minHeight: 17)
                                .background(state.section == section ? Color.accentColor : .white.opacity(0.16),
                                            in: RoundedRectangle(cornerRadius: 4))
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 3)
                .frame(height: 20)
                if let section = state.section {
                    VStack(spacing: 2) {
                        RxControls(model: model, section: section, compact: true)
                    }
                    .padding(.horizontal, 6)
                    .frame(height: 90)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.black)
        .overlay {
            if flagBorderEnabled {
                Rectangle().strokeBorder(.gray, lineWidth: 0.5).allowsHitTesting(false)
            }
        }
        .toggleStyle(.button)
        .controlSize(.mini)
        .environment(\.colorScheme, .dark)
    }
}

private struct FlagReceiverControls: View {
    let model: RxModel

    var body: some View {
        VStack(spacing: 1) {
            HStack(spacing: 1) {
                Button { model.slice.remove() } label: { Image(systemName: "xmark.circle") }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Remove slice")
                ProfilePicker(title: "RX antenna", choices: model.rxAntList, selection: model.binding(\.rxAnt, \.rxAnt))
                ProfilePicker(title: "TX antenna", choices: model.txAntList, selection: model.binding(\.txAnt, \.txAnt))
                Text(verbatim: flagWidthLabel(model.filterHigh - model.filterLow))
                    .monospacedDigit()
                    .frame(width: 32)
            }
            HStack(spacing: 2) {
                Toggle(isOn: model.binding(\.locked, \.locked)) {
                    Image(systemName: model.locked ? "lock.fill" : "lock.open")
                }
                .accessibilityLabel("Lock frequency")
                Toggle("NB", isOn: model.binding(\.nbEnabled, \.nbEnabled))
                Toggle("NR", isOn: model.binding(\.nrEnabled, \.nrEnabled))
                if model.mode == "CW" {
                    Toggle("APF", isOn: model.binding(\.apfEnabled, \.apfEnabled))
                } else {
                    Toggle("ANF", isOn: model.binding(\.anfEnabled, \.anfEnabled))
                        .disabled(!["USB", "LSB"].contains(model.mode))
                }
                Toggle("QSK", isOn: model.binding(\.qskEnabled, \.qskEnabled))
            }
        }
        .padding(.leading, 3)
        .frame(width: 149)
    }
}

private struct FlagFrequency: View {
    let model: RxModel
    @State private var draft = ""
    @FocusState private var editing: Bool

    var body: some View {
        TextField("Frequency (MHz)", text: $draft)
            .textFieldStyle(.plain)
            .font(.system(size: 18, weight: .medium, design: .monospaced))
            .multilineTextAlignment(.trailing)
            .focused($editing)
            .disabled(model.locked)
            .onChange(of: model.frequency, initial: true) { _, frequency in
                if !editing { draft = Self.display(frequency) }
            }
            .onSubmit { editing = false }
            .onExitCommand {
                draft = Self.display(model.frequency)
                editing = false
            }
            .onChange(of: editing) { _, focused in
                guard !focused else { return }
                if draft != Self.display(model.frequency), let mhz = Self.parse(draft) {
                    model.tune(mhz)
                }
                draft = Self.display(model.slice.frequency)
            }
    }

    static func display(_ hertz: Int) -> String {
        let fraction = String(format: "%03d.%03d", hertz / 1_000 % 1_000, hertz % 1_000)
        return hertz < 1_000_000 ? fraction : "\(hertz / 1_000_000)." + fraction
    }

    static func parse(_ text: String) -> Double? {
        let parts = text.trimmingCharacters(in: .whitespaces).components(separatedBy: ".")
        switch parts.count {
        case 1:
            guard let number = Double(parts[0]) else { return nil }
            return (1_000..<10_000).contains(number) ? number / 1_000 : number
        case 2 where parts[0].count == 3:
            return Double("0." + parts.joined())
        case 2:
            return Double(parts.joined(separator: "."))
        case 3:
            return Double(parts[0] + "." + parts[1] + parts[2])
        default:
            return nil
        }
    }
}
