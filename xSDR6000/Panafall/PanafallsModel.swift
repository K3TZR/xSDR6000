import Foundation
import Observation
import xLib6000

@MainActor @Observable
final class PanafallsModel: NSObject {
    private(set) var displays: [Params] = []

    private let api = Api.sharedInstance
    private let log = Logger.sharedInstance.logMessage
    @ObservationIgnored private var pending: [PanadapterStreamId: (owner: ObjectIdentifier, waterfall: Waterfall)] = [:]

    override init() {
        super.init()
        NCtr.makeObserver(self, with: #selector(added), of: .panadapterHasBeenAdded)
        NCtr.makeObserver(self, with: #selector(added), of: .waterfallHasBeenAdded)
        NCtr.makeObserver(self, with: #selector(removed), of: .waterfallWillBeRemoved)
        NCtr.makeObserver(self, with: #selector(removed), of: .panadapterWillBeRemoved)
        NCtr.makeObserver(self, with: #selector(removed), of: .radioWillBeRemoved)
    }

    @objc private nonisolated func added(_ note: Notification) {
        if let pan = note.object as? Panadapter {
            let id = pan.id
            let identity = ObjectIdentifier(pan)
            DispatchQueue.main.async { [weak self] in
                guard let self, let radio = api.radio, let current = radio.panadapters[id],
                      ObjectIdentifier(current) == identity, accepts(current.clientHandle, on: radio) else { return }
                log("Panadapter added: id = \(id.hex)", .info, #function, #file, #line)
                if let entry = pending[id], entry.owner == ObjectIdentifier(radio) {
                    pair(entry.waterfall, on: radio)
                }
            }
        } else if let waterfall = note.object as? Waterfall {
            let id = waterfall.id
            let identity = ObjectIdentifier(waterfall)
            DispatchQueue.main.async { [weak self] in
                guard let self, let radio = api.radio, let current = radio.waterfalls[id],
                      ObjectIdentifier(current) == identity, accepts(current.clientHandle, on: radio) else { return }
                pair(current, on: radio)
            }
        }
    }

    private func accepts(_ handle: Handle, on radio: Radio) -> Bool {
        radio.version.isOldApi || (radio.version.isNewApi && handle == api.connectionHandle)
    }

    private func pair(_ waterfall: Waterfall, on radio: Radio) {
        let id = waterfall.panadapterId
        pending[id] = nil
        guard radio.waterfalls[waterfall.id] === waterfall else { return }
        guard let pan = radio.panadapters[id], accepts(pan.clientHandle, on: radio) else {
            pending[id] = (ObjectIdentifier(radio), waterfall)
            return
        }
        guard !displays.contains(where: { $0.panadapter === pan && $0.waterfall === waterfall }) else { return }
        let params = Params(api: api, log: log, radio: radio, panadapter: pan, waterfall: waterfall)
        if let index = displays.firstIndex(where: { $0.panadapter.id == id }) {
            displays[index] = params
        } else {
            displays.append(params)
        }
        log("Waterfall added: id = \(waterfall.id.hex)", .info, #function, #file, #line)
    }

    @objc private nonisolated func removed(_ note: Notification) {
        guard let object = note.object as? NSObject else { return }
        let identity = ObjectIdentifier(object)
        let isRadio = object is Radio
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            pending = pending.filter { entry in
                isRadio ? entry.value.owner != identity : ObjectIdentifier(entry.value.waterfall) != identity
            }
            // Stream IDs can be reused after a reconnect.
            displays.removeAll {
                ObjectIdentifier($0.radio) == identity || ObjectIdentifier($0.panadapter) == identity ||
                    ObjectIdentifier($0.waterfall) == identity
            }
        }
    }
}
