// Stages DHCP or static address settings for validation before applying them.

import SwiftUI
import xLib6000

struct NetworkPrefsView: View {
    @Bindable var model: NetworkPrefsModel
    @State private var invalidAddress = false

    var body: some View {
        VStack(spacing: 12) {
            GroupBox("Network") {
                HStack {
                    VStack(alignment: .leading) {
                        Text("IP Address")
                        Text(model.ipAddress.value)
                    }
                    Spacer()
                    VStack(alignment: .leading) {
                        Text("Mask")
                        Text(model.mask.value)
                    }
                    Spacer()
                    VStack(alignment: .leading) {
                        Text("MAC Address")
                        Text(model.mac.value)
                    }
                }
                .textSelection(.enabled)
                .padding(8)
            }
            GroupBox("Advanced Network") {
                VStack(spacing: 12) {
                    HStack {
                        Picker("Configuration", selection: $model.draft.dhcp) {
                            Text("DHCP").tag(true)
                            Text("Static").tag(false)
                        }
                        .labelsHidden()
                        .pickerStyle(.segmented)
                        .frame(width: 160)
                        Spacer()
                        Toggle("Enforce Private IP Connections", isOn: .constant(model.enforce.value))
                            .disabled(true)
                    }
                    Form {
                        TextField("IP Address", text: $model.draft.ipAddress)
                        TextField("Mask", text: $model.draft.mask)
                        TextField("Gateway", text: $model.draft.gateway)
                    }
                    .disabled(model.draft.dhcp)
                }
                .padding(8)
            }
            HStack {
                Text("Applying changes reboots the radio and disconnects this session.")
                    .font(.callout).foregroundStyle(.secondary)
                Spacer()
                Button("Apply") {
                    guard model.draft.isValid else {
                        invalidAddress = true
                        return
                    }
                    model.apply()
                }
            }
        }
        .disabled(model.applying)
        .alert("Invalid static values", isPresented: $invalidAddress) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Enter valid IPv4 addresses for the IP address, mask and gateway.")
        }
    }
}

struct NetworkSettings: Equatable {
    var dhcp: Bool
    var ipAddress: String
    var mask: String
    var gateway: String

    var isValid: Bool {
        dhcp || (ipAddress.isValidIP4() && mask.isValidIP4() && gateway.isValidIP4())
    }
}

@MainActor @Observable
final class NetworkPrefsModel {
    private let radio: Radio
    let ipAddress: RadioValue<String>
    let mask: RadioValue<String>
    let mac: RadioValue<String>
    let enforce: RadioValue<Bool>
    private let staticIP: RadioValue<String>
    private let staticMask: RadioValue<String>
    private let staticGateway: RadioValue<String>
    private var edits: NetworkSettings?
    private(set) var applying = false

    // Follow radio updates until the user starts editing.
    var draft: NetworkSettings {
        get {
            edits ?? NetworkSettings(
                dhcp: staticIP.value.isEmpty && staticMask.value.isEmpty && staticGateway.value.isEmpty,
                ipAddress: staticIP.value, mask: staticMask.value, gateway: staticGateway.value
            )
        }
        set { edits = newValue }
    }

    init(_ radio: Radio) {
        self.radio = radio
        ipAddress = RadioValue(radio, observing: \.ipAddress)
        mask = RadioValue(radio, observing: \.netmask)
        mac = RadioValue(radio, observing: \.macAddress)
        enforce = RadioValue(radio, observing: \.enforcePrivateIpEnabled)
        staticIP = RadioValue(radio, observing: \.staticIp)
        staticMask = RadioValue(radio, observing: \.staticNetmask)
        staticGateway = RadioValue(radio, observing: \.staticGateway)
    }

    func apply() {
        let settings = draft
        guard !applying, settings.isValid, Api.sharedInstance.radio === radio else { return }
        applying = true
        if settings.dhcp {
            radio.staticNetParamsReset()
        } else {
            radio.staticIp = settings.ipAddress
            radio.staticNetmask = settings.mask
            radio.staticGateway = settings.gateway
            radio.staticNetParamsSet()
        }
        radio.requestReboot()
        Task { [radio] in
            do {
                try await Task.sleep(for: .seconds(1))
            } catch {
                return
            }
            guard Api.sharedInstance.radio === radio else { return }
            Api.sharedInstance.disconnect(reason: "Reboot")
        }
    }
}
