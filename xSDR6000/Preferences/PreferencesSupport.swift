import SwiftUI

// Incoming KVO updates only change the display. Only user edits invoke the setter.
@MainActor @Observable
final class PreferenceValue<Value: Equatable> {
    private(set) var value: Value
    @ObservationIgnored private var observation: NSKeyValueObservation?
    private let write: (Value) -> Void

    convenience init<Source: NSObject>(_ source: Source, _ key: ReferenceWritableKeyPath<Source, Value>) {
        self.init(source, observing: key) { source[keyPath: key] = $0 }
    }

    init<Source: NSObject>(_ source: Source, observing key: KeyPath<Source, Value>,
                           write: @escaping (Value) -> Void = { _ in }) {
        value = source[keyPath: key]
        self.write = write
        observation = source.observe(key, options: [.initial, .new]) { [weak self] _, change in
            guard let updated = change.newValue else { return }
            DispatchQueue.main.async { self?.value = updated }
        }
    }

    var binding: Binding<Value> {
        Binding(get: { self.value }, set: { newValue in
            guard newValue != self.value else { return }
            self.value = newValue
            self.write(newValue)
        })
    }
}

extension PreferenceValue where Value == Int {
    var slider: Binding<Double> {
        Binding(get: { Double(self.value) }, set: { self.binding.wrappedValue = Int($0.rounded()) })
    }
}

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

    init(_ title: String, _ number: PreferenceValue<Int>) {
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
