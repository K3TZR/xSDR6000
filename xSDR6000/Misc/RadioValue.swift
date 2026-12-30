// Connects an observed radio property to a SwiftUI binding, including integer slider conversion.

import SwiftUI

// Incoming KVO updates only change the display. Only user edits invoke the setter.
@MainActor @Observable
final class RadioValue<Value: Equatable> {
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

extension RadioValue where Value == Int {
    var slider: Binding<Double> {
        Binding(get: { Double(self.value) }, set: { self.binding.wrappedValue = Int($0.rounded()) })
    }
}
