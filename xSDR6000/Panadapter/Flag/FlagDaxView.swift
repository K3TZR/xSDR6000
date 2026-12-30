// Routes the selected slice’s audio to a DAX channel.

import SwiftUI
import xLib6000

struct FlagDaxView: View {
    let model: RxModel
    let compact: Bool

    var body: some View {
        Picker("DAX", selection: model.binding(\.daxChannel, \.daxChannel)) {
            ForEach(Array(Api.kDaxChannels.enumerated()), id: \.element) { index, label in
                Text(verbatim: index == 0 && !compact ? "Off" : label).tag(index)
            }
        }
    }
}
