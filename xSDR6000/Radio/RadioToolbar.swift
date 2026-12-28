import SwiftUI

struct RadioToolbar: CustomizableToolbarContent {
    @Bindable var model: RadioToolbarModel

    var body: some CustomizableToolbarContent {
        ToolbarItem(id: "connect") {
            Button(model.connectionTitle, action: model.toggleConnection)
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
            Toggle("Mark", isOn: $model.markersEnabled)
                .toggleStyle(.button)
                .help("Markers On/Off")
                .disabled(!model.isConnected)
        }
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
            MuteButton(mute: model.controls?.lineoutMute, title: "Mute Lineout")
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
            MuteButton(mute: model.controls?.headphoneMute, title: "Mute Headphones")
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
        ToolbarItem(id: "VoltageTemp") {
            ParameterMonitor()
        }
        ToolbarItem(id: "sideEnabled") {
            Toggle("Side", isOn: Binding(get: { model.sideViewOpen }, set: model.changeSide))
                .toggleStyle(.button)
                .help("Sidebar On/Off")
        }
        ToolbarItem(id: "fdxEnabled") {
            Toggle("FDX", isOn: model.controls?.fullDuplexEnabled.binding ?? .constant(false))
                .toggleStyle(.button)
                .help("FDX On/Off")
                .disabled(!model.isConnected)
        }
        .defaultCustomization(.hidden)
        ToolbarItem(id: "cwxEnabled") {
            Toggle("CWX", isOn: $model.cwxViewOpen)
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

    var body: some View {
        Toggle(isOn: mute?.binding ?? .constant(false)) {
            Image(nsImage: NSImage(named: mute?.value == true ? NSImage.statusUnavailableName : NSImage.statusAvailableName) ?? NSImage())
                .accessibilityLabel(Text(title))
        }
        .toggleStyle(.button)
        .help(Text(title))
        .disabled(mute == nil)
    }
}
