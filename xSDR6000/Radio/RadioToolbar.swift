// Exposes radio audio levels, muting, and display options as customizable toolbar items.

import SwiftUI
import xLib6000

struct RadioToolbar: CustomizableToolbarContent {
    let model: RadioToolbarModel
    @AppStorage(AppPreferences.markersEnabled.key) private var markersEnabled = AppPreferences.markersEnabled.defaultValue
    @AppStorage(AppPreferences.cwxViewOpen.key) private var cwxViewOpen = AppPreferences.cwxViewOpen.defaultValue

    var body: some CustomizableToolbarContent {
        ToolbarItem(id: "connect") {
            Button(model.connectionTitle) { model.toggleConnection() }
                .help("Connect / Disconnect")
        }
        ToolbarSpacer(.flexible)
        ToolbarItem(id: "addPan") {
            Button("Pan", action: model.addPanadapter)
                .help("Add a Panadapter")
                .disabled(!model.isConnected)
        }
        ToolbarItem(id: "tnfsEnabled") {
            Toggle("Tnf", isOn: Binding(
                get: { model.controls?.tnfsEnabled.value ?? false },
                set: model.setTnfsEnabled
            ))
            .toggleStyle(.button)
            .help("Tnf On/Off")
            .disabled(!model.isConnected)
        }
        ToolbarItem(id: "markersEnabled") {
            Toggle("Mark", isOn: $markersEnabled)
                .toggleStyle(.button)
                .help("Markers On/Off")
                .disabled(!model.isConnected)
        }
        ToolbarSpacer(.fixed)
        ToolbarItem(id: "macAudioEnabled") {
            Toggle("Mac Audio", isOn: Binding(get: { model.macAudioActive }, set: {
                model.macAudioActive = $0
                model.changeAudio($0)
            }))
            .toggleStyle(.button)
            .help("Rx Audio to Mac")
            .disabled(!model.isConnected)
        }
        ToolbarSpacer(.flexible)
        ToolbarItem(id: "lineoutMute") {
            MuteButton(mute: model.controls?.lineoutMute, title: "Mute Lineout",
                       symbol: "speaker.wave.2", mutedSymbol: "speaker.slash")
        }
        ToolbarItem(id: "lineoutGain") {
            Slider(value: model.controls?.lineoutGain.slider ?? .constant(50), in: 0...100) {
                Text("Lineout Gain")
            }
            .labelsHidden()
            .frame(width: 100)
            .help("Speaker Gain")
            .disabled(!model.isConnected)
        }
        ToolbarSpacer(.flexible)
        ToolbarItem(id: "headphoneMute") {
            MuteButton(mute: model.controls?.headphoneMute, title: "Mute Headphones",
                       symbol: "headphones", mutedSymbol: "headphones.slash")
        }
        ToolbarItem(id: "headphoneGain") {
            Slider(value: model.controls?.headphoneGain.slider ?? .constant(50), in: 0...100) {
                Text("Headphone Gain")
            }
            .labelsHidden()
            .frame(width: 100)
            .help("Headphone Gain")
            .disabled(!model.isConnected)
        }
        ToolbarSpacer(.fixed)
        ToolbarItem(id: "VoltageTemp") {
            ParameterMonitor()
        }
        .sharedBackgroundVisibility(.hidden)
        ToolbarSpacer(.fixed)
        ToolbarItem(id: "sideEnabled") {
            Toggle("Sidebar", systemImage: "sidebar.right", isOn: Binding(
                get: { model.sideViewOpen }, set: model.changeSide
            ))
            .labelStyle(.iconOnly)
            .toggleStyle(.button)
            .help(model.sideViewOpen ? "Hide Sidebar" : "Show Sidebar")
        }
        ToolbarItem(id: "fdxEnabled") {
            Toggle("FDX", isOn: model.controls?.fullDuplexEnabled.binding ?? .constant(false))
                .toggleStyle(.button)
                .help("FDX On/Off")
                .disabled(!model.isConnected)
        }
        .defaultCustomization(.hidden)
        ToolbarItem(id: "cwxEnabled") {
            Toggle("CWX", isOn: $cwxViewOpen)
                .toggleStyle(.button)
                .help("CWX On/Off")
                .disabled(!model.isConnected)
        }
        .defaultCustomization(.hidden)
    }
}

private struct MuteButton: View {
    let mute: RadioValue<Bool>?
    let title: LocalizedStringKey
    let symbol: String
    let mutedSymbol: String

    var body: some View {
        Toggle(isOn: mute?.binding ?? .constant(false)) {
            Label(title, systemImage: mute?.value == true ? mutedSymbol : symbol)
                .labelStyle(.iconOnly)
        }
        .toggleStyle(.button)
        .help(Text(title))
        .disabled(mute == nil)
    }
}
// MARK: - Radio toolbar model

@MainActor @Observable
final class RadioToolbarModel {
    // Replacing the session releases all six KVO subscriptions together.
    @MainActor
    struct Controls {
        let radio: Radio
        let tnfsEnabled: RadioValue<Bool>
        let fullDuplexEnabled: RadioValue<Bool>
        let lineoutMute: RadioValue<Bool>
        let headphoneMute: RadioValue<Bool>
        let lineoutGain: RadioValue<Int>
        let headphoneGain: RadioValue<Int>

        init(_ radio: Radio) {
            self.radio = radio
            tnfsEnabled = RadioValue(radio, \.tnfsEnabled)
            fullDuplexEnabled = RadioValue(radio, \.fullDuplexEnabled)
            lineoutMute = RadioValue(radio, \.lineoutMute)
            headphoneMute = RadioValue(radio, \.headphoneMute)
            lineoutGain = RadioValue(radio, \.lineoutGain)
            headphoneGain = RadioValue(radio, \.headphoneGain)
        }
    }

    @ObservationIgnored var toggleConnection: () -> Void = {}
    @ObservationIgnored var changeAudio: (Bool) -> Void = { _ in }
    @ObservationIgnored var changeSide: (Bool) -> Void = { _ in }

    func addPanadapter() {
        // The spectrum reports its actual dimensions after the new pane appears.
        controls?.radio.requestPanadapter(CGSize(width: 50, height: 50))
    }

    private(set) var controls: Controls?
    var isConnected: Bool { controls != nil }
    var connectionTitle: String { isConnected ? "Disconnect" : "Connect" }

    var sideViewOpen = UserDefaults.standard[AppPreferences.sideViewOpen] {
        didSet { UserDefaults.standard[AppPreferences.sideViewOpen] = sideViewOpen }
    }
    var macAudioActive = UserDefaults.standard[AppPreferences.macAudioActive] {
        didSet { UserDefaults.standard[AppPreferences.macAudioActive] = macAudioActive }
    }

    func connect(_ radio: Radio) {
        guard controls?.radio !== radio else { return }
        controls = Controls(radio)
    }

    func disconnect(_ radio: Radio) {
        guard controls?.radio === radio else { return }
        controls = nil
    }

    func setTnfsEnabled(_ enabled: Bool) {
        guard let controls else { return }
        UserDefaults.standard[AppPreferences.tnfsEnabled] = enabled
        controls.tnfsEnabled.binding.wrappedValue = enabled
    }
}
