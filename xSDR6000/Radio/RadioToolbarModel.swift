import SwiftUI
import SwiftyUserDefaults
import xLib6000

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

    var markersEnabled = Defaults.markersEnabled { didSet { Defaults.markersEnabled = markersEnabled } }
    var sideViewOpen = Defaults.sideViewOpen { didSet { Defaults.sideViewOpen = sideViewOpen } }
    var macAudioActive = Defaults.macAudioActive { didSet { Defaults.macAudioActive = macAudioActive } }
    var cwxViewOpen = Defaults.cwxViewOpen { didSet { Defaults.cwxViewOpen = cwxViewOpen } }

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
        Defaults.tnfsEnabled = enabled
        controls.tnfsEnabled.binding.wrappedValue = enabled
    }
}
