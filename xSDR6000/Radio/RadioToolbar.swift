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
        .sharedBackgroundVisibility(.hidden)
        ToolbarSpacer(.flexible)
        ToolbarItem(id: "addPan") {
            Button(action: model.addPanadapter) {
                Label {
                    Text("New Pan")
                } icon: {
                    Text("+Pan")
                }
            }
            .help("Add a Panadapter")
            .disabled(!model.isConnected)
        }
        .sharedBackgroundVisibility(.hidden)
        ToolbarItem(id: "tnfsEnabled") {
            Toggle(isOn: Binding(
                get: { model.controls?.tnfsEnabled.value ?? false },
                set: model.setTnfsEnabled
            )) {
                Label {
                    Text(model.controls?.tnfsEnabled.value == true ? "disable" : "enable")
                } icon: {
                    Text("Tnfs")
                }
            }
            .toggleStyle(.button)
            .help("Tnf On/Off")
            .disabled(!model.isConnected)
        }
        .sharedBackgroundVisibility(.hidden)
        ToolbarItem(id: "markersEnabled") {
            Toggle(isOn: $markersEnabled) {
                Label {
                    Text(markersEnabled ? "disable" : "enable")
                } icon: {
                    Text("Markers")
                }
            }
            .toggleStyle(.button)
            .help("Markers On/Off")
            .disabled(!model.isConnected)
        }
        .sharedBackgroundVisibility(.hidden)
        ToolbarSpacer(.fixed)
        ToolbarItem(id: "macAudioEnabled") {
            Toggle(isOn: Binding(get: { model.macAudioActive }, set: {
                model.macAudioActive = $0
                model.changeAudio($0)
            })) {
                Label {
                    Text(model.macAudioActive ? "disable" : "enable")
                } icon: {
                    Text("Mac Audio")
                }
            }
            .toggleStyle(.button)
            .help("Rx Audio to Mac")
            .disabled(!model.isConnected)
        }
        .sharedBackgroundVisibility(.hidden)
        ToolbarSpacer(.flexible)
        ToolbarItem(id: "lineoutMute") {
            Toggle(model.controls?.lineoutMute.value == true ? "unmute" : "mute",
                   systemImage: model.controls?.lineoutMute.value == true ? "speaker.slash" : "speaker.wave.2",
                   isOn: model.controls?.lineoutMute.binding ?? .constant(false))
            .toggleStyle(.button)
            .help("Mute Lineout")
            .disabled(model.controls?.lineoutMute == nil)
        }
        .sharedBackgroundVisibility(.hidden)
        ToolbarItem(id: "lineoutGain") {
            Label {
                Text("line out")
            } icon: {
                Slider(value: model.controls?.lineoutGain.slider ?? .constant(50), in: 0...100)
                    .accessibilityLabel("line out")
                    .frame(width: 100)
            }
            .help("Speaker Gain")
            .disabled(!model.isConnected)
        }
        .sharedBackgroundVisibility(.hidden)
        ToolbarSpacer(.flexible)
        ToolbarItem(id: "headphoneMute") {
            Toggle(model.controls?.headphoneMute.value == true ? "unmute" : "mute",
                   systemImage: model.controls?.headphoneMute.value == true ? "headphones.slash" : "headphones",
                   isOn: model.controls?.headphoneMute.binding ?? .constant(false))
            .toggleStyle(.button)
            .help("Mute Headphones")
            .disabled(model.controls?.headphoneMute == nil)
        }
        .sharedBackgroundVisibility(.hidden)
        ToolbarItem(id: "headphoneGain") {
            Label {
                Text("headphones")
            } icon: {
                Slider(value: model.controls?.headphoneGain.slider ?? .constant(50), in: 0...100)
                    .accessibilityLabel("headphones")
                    .frame(width: 100)
            }
            .help("Headphone Gain")
            .disabled(!model.isConnected)
        }
        .sharedBackgroundVisibility(.hidden)
        ToolbarSpacer(.fixed)
        ToolbarItem(id: "VoltageTemp") {
            ParameterMonitor()
                .accessibilityLabel("Voltage and Temperature")
        }
        .sharedBackgroundVisibility(.hidden)
        ToolbarSpacer(.fixed)
        ToolbarItem(id: "sideEnabled") {
            Toggle("Sidebar", systemImage: "sidebar.right", isOn: Binding(
                get: { model.sideViewOpen }, set: model.changeSide
            ))
            .toggleStyle(.button)
            .help(model.sideViewOpen ? "Hide Sidebar" : "Show Sidebar")
        }
        .sharedBackgroundVisibility(.hidden)
        ToolbarItem(id: "fdxEnabled") {
            Toggle("FDX", systemImage: "arrow.left.arrow.right", isOn: model.controls?.fullDuplexEnabled.binding ?? .constant(false))
                .toggleStyle(.button)
                .help("FDX On/Off")
                .disabled(!model.isConnected)
        }
        .sharedBackgroundVisibility(.hidden)
        .defaultCustomization(.hidden)
        ToolbarItem(id: "cwxEnabled") {
            Toggle("CWX", systemImage: "keyboard", isOn: $cwxViewOpen)
                .toggleStyle(.button)
                .help("CWX On/Off")
                .disabled(!model.isConnected)
        }
        .sharedBackgroundVisibility(.hidden)
        .defaultCustomization(.hidden)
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
