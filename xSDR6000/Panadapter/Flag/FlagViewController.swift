import SwiftUI
import SwiftyUserDefaults
import xLib6000

// The panadapter and Mini window own placement. SwiftUI owns the flag and its panels.
final class FlagViewController: NSViewController {
    static let kFlagOffset: CGFloat = 7.5
    static let kFlagMinimumSeparation: CGFloat = 10
    static let kLargeFlagWidth: CGFloat = 275
    static let kLargeFlagHeight: CGFloat = 90
    static let kSmallFlagWidth: CGFloat = 123
    static let kSmallFlagHeight: CGFloat = 46

    private(set) var slice: xLib6000.Slice
    private weak var owner: NSViewController?
    private var observations = [NSKeyValueObservation]()
    private var defaultsObservation: DefaultsDisposable?
    private var model: RxModel?
    private let state = FlagState()
    private let signal = MeterReading(-127)
    private var heightConstraint: NSLayoutConstraint?
    private var widthConstraint: NSLayoutConstraint?
    var flagXPositionConstraint: NSLayoutConstraint?
    var smallFlagDisplayed: Bool { state.small }
    var isOnLeft = true
    var splitId: ObjectId? { model?.split.splitID }
    var isaSplit: Bool {
        get { state.isSplit }
        set { state.isSplit = newValue }
    }

    private init(slice: xLib6000.Slice, owner: NSViewController) {
        self.slice = slice
        self.owner = owner
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    static func createFlag(for slice: xLib6000.Slice, and pan: Panadapter, on owner: NSViewController) -> FlagViewController {
        let controller = FlagViewController(slice: slice, owner: owner)
        controller.updateFlag(slice: slice, panadapter: pan)
        return controller
    }

    static func addFlag(_ flag: FlagViewController, to parent: NSView, flagPosition: CGFloat,
                        flagHeight: CGFloat, flagWidth: CGFloat) {
        let view = flag.view
        parent.addSubview(view)
        let width = view.widthAnchor.constraint(equalToConstant: flagWidth)
        let height = view.heightAnchor.constraint(equalToConstant: flagHeight)
        let leading = view.leadingAnchor.constraint(equalTo: parent.leadingAnchor, constant: flagPosition)
        flag.widthConstraint = width
        flag.heightConstraint = height
        flag.flagXPositionConstraint = leading
        NSLayoutConstraint.activate([width, height, leading, view.topAnchor.constraint(equalTo: parent.topAnchor)])
    }

    override func loadView() {
        view = NSView()
        view.translatesAutoresizingMaskIntoConstraints = false
    }

    private func resize() {
        let height = state.small ? Self.kSmallFlagHeight : Self.kLargeFlagHeight * (state.section == nil ? 1 : 2)
        heightConstraint?.constant = height
        widthConstraint?.constant = state.small ? Self.kSmallFlagWidth : Self.kLargeFlagWidth
        (owner as? MiniViewController)?.setMiniHeight(height)
        (owner as? PanadapterViewController)?.positionFlags()
    }

    func updateFlag(slice: xLib6000.Slice, panadapter: Panadapter) {
        guard let radio = Api.sharedInstance.radio else { return }
        removeObservations()
        self.slice = slice
        signal.value = -127
        let receiver = RxModel(slice: slice, radio: radio, split: ReceiverSplit())
        model = receiver
        let content = SliceFlag(model: receiver, state: state, signal: signal,
                                canCollapse: owner is PanadapterViewController,
                                resize: { [weak self] in self?.resize() })
        let host = NSHostingView(rootView: content)
        host.sizingOptions = []
        host.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(host)
        NSLayoutConstraint.activate([
            host.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            host.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            host.topAnchor.constraint(equalTo: view.topAnchor),
            host.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])

        let pan = owner as? PanadapterViewController
        observations = [
            slice.observe(\.active, options: [.old, .new]) { slice, change in
                if change.oldValue == false, change.newValue == true {
                    NCtr.post(.sliceBecameActive, object: slice)
                }
            },
            slice.observe(\.filterHigh) { [weak pan] _, _ in
                DispatchQueue.main.async { pan?.redrawFrequencyLegend() }
            },
            slice.observe(\.filterLow) { [weak pan] _, _ in
                DispatchQueue.main.async { pan?.redrawFrequencyLegend() }
            },
            slice.observe(\.frequency) { [weak pan] _, _ in
                DispatchQueue.main.async {
                    pan?.redrawFrequencyLegend()
                    pan?.positionFlags()
                }
            },
            panadapter.observe(\.center) { [weak pan] _, _ in
                DispatchQueue.main.async { pan?.positionFlags() }
            },
            panadapter.observe(\.bandwidth) { [weak pan] _, _ in
                DispatchQueue.main.async { pan?.positionFlags() }
            }
        ]
        defaultsObservation = Defaults.observe(\.splitDistance, options: [.new]) { [weak receiver] _ in
            DispatchQueue.main.async { receiver?.splitDistance = Defaults.splitDistance }
        }
        NCtr.makeObserver(self, with: #selector(meterChanged), of: .sliceMeterUpdated)
        NCtr.makeObserver(self, with: #selector(sliceRemoved), of: .sliceWillBeRemoved)
    }

    func removeObservations() {
        observations.removeAll()
        defaultsObservation = nil
        NCtr.default.removeObserver(self)
        if isViewLoaded { view.subviews.forEach { $0.removeFromSuperview() } }
        model = nil
    }

    @objc private func sliceRemoved(_ note: Notification) {
        guard let removed = note.object as? xLib6000.Slice else { return }
        DispatchQueue.main.async { [weak self] in self?.model?.split.removed(removed) }
    }

    @objc private func meterChanged(_ note: Notification) {
        guard let meter = note.object as? Meter, meter.name == Meter.ShortName.signalPassband.rawValue,
              let id = meter.group.objectId else { return }
        let value = Double(meter.value)
        guard value.isFinite else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self, self.slice.id == id else { return }
            self.signal.value = value > -73 ? (value + 73) * 0.6 - 73 : value
        }
    }
}

@MainActor @Observable
private final class FlagState {
    var small = false
    var isSplit = false
    var section: String?
}

private struct SliceFlag: View {
    let model: RxModel
    let state: FlagState
    let signal: MeterReading
    let canCollapse: Bool
    let resize: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 3) {
                if !state.small {
                    FlagReceiverControls(model: model)
                }
                VStack(spacing: 0) {
                    HStack(spacing: 8) {
                        Button("SPLIT") { model.toggleSplit() }
                            .foregroundStyle(model.split.splitID == nil ? Color.secondary : .red)
                            .disabled(state.isSplit || model.split.requestingSplit)
                        Button("TX") {
                            NSApp.sendAction(#selector(MainWindowController.toggleXmit(_:)), to: nil, from: nil)
                        }
                        .foregroundStyle(model.txEnabled ? Color.red : .secondary)
                        Button(model.letter) {
                            state.small.toggle()
                            resize()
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
                            resize()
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
            if Defaults.flagBorderEnabled {
                Rectangle().strokeBorder(.gray, lineWidth: 0.5).allowsHitTesting(false)
            }
        }
        .toggleStyle(.button)
        .controlSize(.mini)
        .environment(\.colorScheme, .dark)
        .onChange(of: model.split.splitID) { _, _ in resize() }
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

    static func display(_ hz: Int) -> String {
        let fraction = String(format: "%03d.%03d", hz / 1_000 % 1_000, hz % 1_000)
        return hz < 1_000_000 ? fraction : "\(hz / 1_000_000)." + fraction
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
