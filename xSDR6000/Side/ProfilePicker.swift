// Shares profile selection behavior across sidebar controls.

import SwiftUI

struct ProfilePicker: View {
    let title: LocalizedStringKey
    let choices: [String]
    @Binding var selection: String

    var body: some View {
        Picker(title, selection: $selection) {
            if !choices.contains(selection) {
                Text(verbatim: selection).tag(selection)
            }
            ForEach(choices, id: \.self) { name in
                Text(verbatim: name).tag(name)
            }
        }
        .labelsHidden()
        .disabled(choices.isEmpty)
    }
}
