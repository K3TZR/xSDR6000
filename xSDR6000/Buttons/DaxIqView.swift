// Assigns a panadapter to a DAX IQ channel for external signal processing.

import SwiftUI
import xLib6000

struct DaxIqView: View {
    @Environment(\.buttonActivity) private var activity
    let model: DaxIqModel

    var body: some View {
        Picker("DAX IQ Channel", selection: model.channel.binding.tracking(activity)) {
            ForEach(model.choices.indices, id: \.self) { channel in
                Text(model.choices[channel]).tag(channel)
            }
        }
        .frame(width: 220)
    }
}

@MainActor
final class DaxIqModel {
    let choices: [String]
    let channel: RadioValue<Int>

    init(_ panadapter: Panadapter) {
        choices = panadapter.daxIqChoices
        channel = RadioValue(panadapter, \.daxIqChannel)
    }
}
