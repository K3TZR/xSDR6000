import SwiftUI
import SwiftyUserDefaults
import xLib6000

@MainActor @Observable
final class RxModel {
    typealias Receiver = xLib6000.Slice
    let slice: Receiver
    private let radio: Radio
    @ObservationIgnored private var observations = [NSKeyValueObservation]()
    let split: ReceiverSplit
    var splitDistance = Defaults.splitDistance { didSet { Defaults.splitDistance = splitDistance } }
    private(set) var frequency: Int = 0
    private(set) var filterLow: Int = 0
    private(set) var filterHigh: Int = 0
    private(set) var audioGain: Int = 0
    private(set) var audioPan: Int = 0
    private(set) var agcOffLevel: Int = 0
    private(set) var agcThreshold: Int = 0
    private(set) var nbLevel: Int = 0
    private(set) var nrLevel: Int = 0
    private(set) var anfLevel: Int = 0
    private(set) var apfLevel: Int = 0
    private(set) var wnbLevel: Int = 0
    private(set) var ritOffset: Int = 0
    private(set) var xitOffset: Int = 0
    private(set) var step: Int = 0
    private(set) var daxChannel: Int = 0
    private(set) var audioMute: Bool = false
    private(set) var nbEnabled: Bool = false
    private(set) var nrEnabled: Bool = false
    private(set) var anfEnabled: Bool = false
    private(set) var apfEnabled: Bool = false
    private(set) var wnbEnabled: Bool = false
    private(set) var ritEnabled: Bool = false
    private(set) var xitEnabled: Bool = false
    private(set) var locked: Bool = false
    private(set) var txEnabled: Bool = false
    private(set) var qskEnabled: Bool = false
    private(set) var mode: String = ""
    private(set) var rxAnt: String = ""
    private(set) var txAnt: String = ""
    private(set) var agcMode: String = ""
    private(set) var modeList: [String] = [String]()
    private(set) var rxAntList: [String] = [String]()
    private(set) var txAntList: [String] = [String]()
    private(set) var sliceLetter: String? = nil

    init(slice: Receiver, radio: Radio, split: ReceiverSplit) {
        self.split = split
        self.slice = slice
        self.radio = radio
        observe(\.frequency, \.frequency)
        observe(\.filterLow, \.filterLow)
        observe(\.filterHigh, \.filterHigh)
        observe(\.audioGain, \.audioGain)
        observe(\.audioPan, \.audioPan)
        observe(\.agcOffLevel, \.agcOffLevel)
        observe(\.agcThreshold, \.agcThreshold)
        observe(\.nbLevel, \.nbLevel)
        observe(\.nrLevel, \.nrLevel)
        observe(\.anfLevel, \.anfLevel)
        observe(\.apfLevel, \.apfLevel)
        observe(\.wnbLevel, \.wnbLevel)
        observe(\.ritOffset, \.ritOffset)
        observe(\.xitOffset, \.xitOffset)
        observe(\.step, \.step)
        observe(\.daxChannel, \.daxChannel)
        observe(\.audioMute, \.audioMute)
        observe(\.nbEnabled, \.nbEnabled)
        observe(\.nrEnabled, \.nrEnabled)
        observe(\.anfEnabled, \.anfEnabled)
        observe(\.apfEnabled, \.apfEnabled)
        observe(\.wnbEnabled, \.wnbEnabled)
        observe(\.ritEnabled, \.ritEnabled)
        observe(\.xitEnabled, \.xitEnabled)
        observe(\.locked, \.locked)
        observe(\.txEnabled, \.txEnabled)
        observe(\.qskEnabled, \.qskEnabled)
        observe(\.mode, \.mode)
        observe(\.rxAnt, \.rxAnt)
        observe(\.txAnt, \.txAnt)
        observe(\.agcMode, \.agcMode)
        observe(\.modeList, \.modeList)
        observe(\.rxAntList, \.rxAntList)
        observe(\.txAntList, \.txAntList)
        observe(\.sliceLetter, \.sliceLetter)
    }

    private func observe<Value>(_ key: KeyPath<Receiver, Value>,
                                _ local: ReferenceWritableKeyPath<RxModel, Value>) {
        observations.append(slice.observe(key) { [weak self] _, _ in
            DispatchQueue.main.async {
                guard let self else { return }
                self[keyPath: local] = self.slice[keyPath: key]
            }
        })
        self[keyPath: local] = self.slice[keyPath: key]
    }

    func binding<Value>(_ local: KeyPath<RxModel, Value>,
                        _ key: ReferenceWritableKeyPath<Receiver, Value>) -> Binding<Value> {
        Binding(get: { self[keyPath: local] }, set: { self.slice[keyPath: key] = $0 })
    }

    var letter: String {
        if let sliceLetter, !sliceLetter.isEmpty { return sliceLetter }
        let letters = Array("ABCDEFGH")
        let index = Int(slice.id)
        return letters.indices.contains(index) ? String(letters[index]) : String(index)
    }

    func tune(_ mhz: Double) {
        guard mhz.isFinite, mhz > 0.001001, mhz < 74.00001, !slice.locked else { return }
        let previous = slice.frequency
        let next = Int((mhz * 1_000_000).rounded())
        guard previous != next else { return }
        let pan = radio.panadapters[slice.panadapterId]
        let center = pan?.center
        slice.frequency = next
        if let center { pan?.center = center + next - previous }
    }

    func toggleSplit() {
        split.toggle(radio: radio, slice: slice, distance: splitDistance)
    }
}

// Creating the split can change the active slice before the reply arrives.
@MainActor @Observable
final class ReceiverSplit {
    private(set) var splitID: ObjectId?
    private(set) var requestingSplit = false

    func toggle(radio: Radio, slice: xLib6000.Slice, distance: Int) {
        if let splitID {
            radio.slices[splitID]?.remove()
            self.splitID = nil
            return
        }
        guard !requestingSplit, let pan = radio.panadapters[slice.panadapterId] else { return }
        requestingSplit = true
        radio.requestSlice(panadapter: pan, frequency: slice.frequency + distance) { [weak self] _, _, response, reply in
            DispatchQueue.main.async {
                self?.requestingSplit = false
                if response == Api.kNoError { self?.splitID = reply.objectId }
            }
        }
    }

    func removed(_ other: xLib6000.Slice) {
        if splitID == other.id { splitID = nil }
    }
}
