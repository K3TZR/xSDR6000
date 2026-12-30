// Groups transmit output timing and timeout settings with transmit profile selection.

import SwiftUI
import xLib6000

struct TXPrefsView: View {
    let model: TXPrefsModel

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            GroupBox("Timings") {
                Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 10) {
                    timing("ACC TX", model.accTxEnabled, model.accTxDelay)
                    timing("RCA TX1", model.tx1Enabled, model.tx1Delay)
                    timing("RCA TX2", model.tx2Enabled, model.tx2Delay)
                    timing("RCA TX3", model.tx3Enabled, model.tx3Delay)
                    GridRow {
                        Text("TX Delay")
                        PreferenceField("TX Delay", model.txDelay)
                    }
                    GridRow {
                        Text("Timeout (min)")
                        PreferenceField("Timeout", model.timeout)
                    }
                    Toggle("TX Inhibit", isOn: model.inhibit.binding)
                }
                .padding(8)
            }
            VStack(spacing: 12) {
                GroupBox("Power") {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Max Power")
                            Slider(value: model.maxPowerLevel.slider, in: 0...100, step: 1)
                                .accessibilityLabel("Max Power")
                            Text(String(model.maxPowerLevel.value)).monospacedDigit()
                        }
                        Toggle("Hardware ALC", isOn: model.hwAlcEnabled.binding)
                        Toggle("Show TX in Waterfall", isOn: model.txInWaterfallEnabled.binding)
                    }
                    .padding(8)
                }
                GroupBox("Interlocks") {
                    Form {
                        interlock("RCA", model.rcaTxReqEnabled, model.rcaTxReqPolarity)
                        interlock("Accessory", model.accTxReqEnabled, model.accTxReqPolarity)
                    }
                    .padding(8)
                }
                if let profiles = model.profiles, let selection = model.selection {
                    LabeledContent("TX Profile") {
                        ProfilePicker(title: "TX Profile", choices: profiles.value, selection: selection.binding)
                    }
                }
            }
        }
    }

    private func timing(_ title: String, _ enabled: RadioValue<Bool>, _ delay: RadioValue<Int>) -> some View {
        GridRow {
            Toggle(title, isOn: enabled.binding)
            PreferenceField(title + " delay", delay)
                .frame(width: 85)
        }
    }

    private func interlock(_ title: String, _ enabled: RadioValue<Bool>, _ high: RadioValue<Bool>) -> some View {
        let mode = Binding<Int>(
            get: { enabled.value ? (high.value ? 2 : 1) : 0 },
            set: { choice in
                enabled.binding.wrappedValue = choice != 0
                if choice != 0 { high.binding.wrappedValue = choice == 2 }
            }
        )
        return Picker(title, selection: mode) {
            Text("Disabled").tag(0)
            Text("Active Low").tag(1)
            Text("Active High").tag(2)
        }
    }
}

@MainActor @Observable
final class TXPrefsModel: NSObject {
    private let radio: Radio
    private var profile: Profile?
    private(set) var profiles: RadioValue<[String]>?
    private(set) var selection: RadioValue<String>?
    let accTxEnabled: RadioValue<Bool>
    let tx1Enabled: RadioValue<Bool>
    let tx2Enabled: RadioValue<Bool>
    let tx3Enabled: RadioValue<Bool>
    let accTxDelay: RadioValue<Int>
    let tx1Delay: RadioValue<Int>
    let tx2Delay: RadioValue<Int>
    let tx3Delay: RadioValue<Int>
    let txDelay: RadioValue<Int>
    let timeout: RadioValue<Int>
    let rcaTxReqEnabled: RadioValue<Bool>
    let rcaTxReqPolarity: RadioValue<Bool>
    let accTxReqEnabled: RadioValue<Bool>
    let accTxReqPolarity: RadioValue<Bool>
    let inhibit: RadioValue<Bool>
    let hwAlcEnabled: RadioValue<Bool>
    let txInWaterfallEnabled: RadioValue<Bool>
    let maxPowerLevel: RadioValue<Int>

    init(_ radio: Radio) {
        self.radio = radio
        accTxEnabled = RadioValue(radio.interlock, \.accTxEnabled)
        tx1Enabled = RadioValue(radio.interlock, \.tx1Enabled)
        tx2Enabled = RadioValue(radio.interlock, \.tx2Enabled)
        tx3Enabled = RadioValue(radio.interlock, \.tx3Enabled)
        accTxDelay = RadioValue(radio.interlock, \.accTxDelay)
        tx1Delay = RadioValue(radio.interlock, \.tx1Delay)
        tx2Delay = RadioValue(radio.interlock, \.tx2Delay)
        tx3Delay = RadioValue(radio.interlock, \.tx3Delay)
        txDelay = RadioValue(radio.interlock, \.txDelay)
        timeout = RadioValue(radio.interlock, \.timeout)
        rcaTxReqEnabled = RadioValue(radio.interlock, \.rcaTxReqEnabled)
        rcaTxReqPolarity = RadioValue(radio.interlock, \.rcaTxReqPolarity)
        accTxReqEnabled = RadioValue(radio.interlock, \.accTxReqEnabled)
        accTxReqPolarity = RadioValue(radio.interlock, \.accTxReqPolarity)
        inhibit = RadioValue(radio.transmit, \.inhibit)
        hwAlcEnabled = RadioValue(radio.transmit, \.hwAlcEnabled)
        txInWaterfallEnabled = RadioValue(radio.transmit, \.txInWaterfallEnabled)
        maxPowerLevel = RadioValue(radio.transmit, \.maxPowerLevel)
        super.init()
        NCtr.makeObserver(self, with: #selector(added), of: .profileHasBeenAdded)
        NCtr.makeObserver(self, with: #selector(removed), of: .profileWillBeRemoved)
        observeProfile(radio.profiles[Profile.Group.tx.rawValue])
    }

    private func observeProfile(_ profile: Profile?) {
        self.profile = profile
        profiles = profile.map { RadioValue($0, observing: \.list) }
        selection = profile.map { RadioValue($0, \.selection) }
    }

    @objc private func added(_ note: Notification) {
        guard let profile = note.object as? Profile, profile.id == Profile.Group.tx.rawValue else { return }
        DispatchQueue.main.async { [weak self] in
            guard self?.radio.profiles[profile.id] === profile else { return }
            self?.observeProfile(profile)
        }
    }

    @objc private func removed(_ note: Notification) {
        guard let profile = note.object as? Profile else { return }
        DispatchQueue.main.async { [weak self] in
            if self?.profile === profile { self?.observeProfile(nil) }
        }
    }
}
