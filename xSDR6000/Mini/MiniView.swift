import SwiftUI
import xLib6000

@MainActor @Observable
final class MiniModel: NSObject {
    let pan: Panadapter
    private(set) var flag: SliceFlagModel
    var slice: xLib6000.Slice { flag.receiver.slice }

    init(slice: xLib6000.Slice, pan: Panadapter, radio: Radio) {
        self.pan = pan
        flag = SliceFlagModel(slice: slice, radio: radio)
        super.init()
        NCtr.makeObserver(self, with: #selector(sliceChanged), of: .sliceHasBeenAdded)
        NCtr.makeObserver(self, with: #selector(sliceChanged), of: .sliceBecameActive)
    }

    @objc private nonisolated func sliceChanged(_ note: Notification) {
        guard let slice = note.object as? xLib6000.Slice else { return }
        let id = slice.id
        DispatchQueue.main.async { [weak self] in
            guard let self, let radio = Api.sharedInstance.radio,
                  let next = radio.slices[id], next !== self.slice,
                  radio.panadapters[next.panadapterId] === pan else { return }
            flag = SliceFlagModel(slice: next, radio: radio, state: flag.state)
        }
    }
}

struct MiniView: View {
    let model: MiniModel

    var body: some View {
        SliceFlag(flag: model.flag, canCollapse: false, isSplit: false)
            .id(ObjectIdentifier(model.slice))
            .frame(width: 276, height: model.flag.state.height, alignment: .leading)
    }
}
