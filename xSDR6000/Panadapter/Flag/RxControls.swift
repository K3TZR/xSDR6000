// Provides compact access to the audio, DSP, mode, offset, and DAX panels.

import SwiftUI

struct RxControls: View {
    let model: RxModel
    let section: String
    var compact = false

    var body: some View {
        switch section {
        case "AUD": FlagAudioView(model: model)
        case "DSP": FlagDspView(model: model)
        case "MODE": FlagModeView(model: model, compact: compact)
        case "X/RIT": FlagXritView(model: model, compact: compact)
        case "DAX": FlagDaxView(model: model, compact: compact)
        default: EmptyView()
        }
    }
}
