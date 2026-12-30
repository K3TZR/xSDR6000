// Controls receive and transmit tuning offsets independently of the slice frequency.

import SwiftUI
import xLib6000

struct FlagXritView: View {
    @AppStorage(AppPreferences.splitDistance.key) private var splitDistance = AppPreferences.splitDistance.defaultValue
    let model: RxModel
    let compact: Bool
    @State private var splitStep = false

    var body: some View {
        offset("RIT", model.binding(\.ritOffset, \.ritOffset), model.binding(\.ritEnabled, \.ritEnabled))
        offset("XIT", model.binding(\.xitOffset, \.xitOffset), model.binding(\.xitEnabled, \.xitEnabled))
        if compact {
            HStack {
                Button(splitStep ? "Split step" : "Tuning step") { splitStep.toggle() }
                    .help("Toggle tuning and split step (Option)")
                offset("Hz", splitStep ? $splitDistance : model.binding(\.step, \.step))
            }
            .onModifierKeysChanged(mask: .option) { old, new in
                if !old.contains(.option), new.contains(.option) { splitStep.toggle() }
            }
        } else {
            offset("Step", model.binding(\.step, \.step))
            offset("Split", $splitDistance)
        }
    }

    private func offset(_ title: LocalizedStringKey, _ value: Binding<Int>, _ enabled: Binding<Bool>? = nil) -> some View {
        HStack {
            if let enabled {
                Toggle(title, isOn: enabled)
                Button("Zero") { value.wrappedValue = 0 }
            } else {
                Text(title)
            }
            TextField(title, value: value, format: .number.grouping(.never))
            Stepper(title, value: value, in: enabled == nil ? -50000...50000 : -1000...1000, step: 10)
                .labelsHidden()
        }
    }
}
