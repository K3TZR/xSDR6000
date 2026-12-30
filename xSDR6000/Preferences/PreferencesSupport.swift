// Keeps a field’s editable draft separate from its bound preference value.

import SwiftUI

// Keep partial text and numbers local until Return or focus loss.
struct PreferenceField: View {
    let title: String
    @Binding var value: String
    @State private var draft = ""
    @FocusState private var focused: Bool

    init(_ title: String, _ value: Binding<String>) {
        self.title = title
        _value = value
    }

    init(_ title: String, _ number: RadioValue<Int>) {
        self.init(title, Binding(get: { String(number.value) }, set: {
            if let newValue = Int($0) { number.binding.wrappedValue = newValue }
        }))
    }

    var body: some View {
        TextField(title, text: $draft)
            .focused($focused)
            .onChange(of: value, initial: true) { _, newValue in
                if !focused { draft = newValue }
            }
            .onSubmit { commit() }
            .onChange(of: focused) { _, active in
                if !active { commit() }
            }
    }

    private func commit() {
        value = draft
        draft = value
    }
}
