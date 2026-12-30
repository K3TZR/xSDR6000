// Displays hardware identification and provides controls for radio-specific settings.

import SwiftUI
import xLib6000

struct RadioPrefsView: View {
    let model: RadioPrefsModel

    @State private var unavailable = false

    var body: some View {
        VStack(spacing: 14) {
            GroupBox("Radio Information") {
                Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 8) {
                    GridRow {
                        Text("Serial number")
                        Text(model.radio.serialNumber)
                        Text("HW version")
                        Text(model.radio.version.longString)
                    }
                    GridRow {
                        Text("Options")
                        Text(model.radio.radioOptions)
                        Text("Region")
                        HStack {
                            Text(model.radio.region)
                            Button("Change") { unavailable = true }
                        }
                    }
                }
                .textSelection(.enabled)
                .frame(maxWidth: .infinity)
                .padding(8)
            }
            GroupBox("Radio Identification") {
                Form {
                    LabeledContent("Model", value: model.radio.radioModel)
                    PreferenceField("Callsign", model.callsign.binding)
                    PreferenceField("Nickname", model.nickname.binding)
                    Picker("Screen saver", selection: model.radioScreenSaver.binding) {
                        Text("Model").tag("model")
                        Text("Callsign").tag("callsign")
                        Text("Nickname").tag("nickname")
                    }
                    .pickerStyle(.segmented)
                }
                .padding(8)
            }
            HStack(spacing: 24) {
                Toggle("Remote On", isOn: model.remoteOnEnabled.binding)
                Toggle("FlexControl", isOn: Binding(get: { false }, set: { _ in unavailable = true }))
            }
        }
        .alert("Not implemented", isPresented: $unavailable) {
            Button("OK", role: .cancel) {}
        }
    }
}

@MainActor
final class RadioPrefsModel {
    let radio: Radio
    let callsign: RadioValue<String>
    let nickname: RadioValue<String>
    let radioScreenSaver: RadioValue<String>
    let remoteOnEnabled: RadioValue<Bool>

    init(_ radio: Radio) {
        self.radio = radio
        callsign = RadioValue(radio, \.callsign)
        nickname = RadioValue(radio, \.nickname)
        radioScreenSaver = RadioValue(radio, \.radioScreenSaver)
        remoteOnEnabled = RadioValue(radio, \.remoteOnEnabled)
    }
}
