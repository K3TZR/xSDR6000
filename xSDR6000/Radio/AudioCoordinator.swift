import Foundation
import xLib6000

@MainActor
final class AudioCoordinator: NSObject {
    private var player: OpusPlayer?
    private weak var opus: OpusAudioStream?
    private weak var remote: RemoteRxAudioStream?

    override init() {
        super.init()
        NCtr.makeObserver(self, with: #selector(added), of: .opusAudioStreamHasBeenAdded)
        NCtr.makeObserver(self, with: #selector(added), of: .remoteRxAudioStreamHasBeenAdded)
        NCtr.makeObserver(self, with: #selector(removed), of: .opusAudioStreamWillBeRemoved)
        NCtr.makeObserver(self, with: #selector(removed), of: .remoteRxAudioStreamWillBeRemoved)
    }

    func setActive(_ active: Bool) {
        guard let radio = Api.sharedInstance.radio else { return }
        if !active {
            Self.stopStream(on: radio)
            if radio.version.isNewApi { detach() } else { player?.stop() }
        } else if radio.version.isNewApi {
            radio.requestRemoteRxAudioStream()
        } else {
            radio.startStopOpusRxAudioStream(state: true)
            player?.start()
        }
    }

    nonisolated static func stopStream(on radio: Radio) {
        if radio.version.isNewApi {
            radio.removeRemoteRxAudioStream()
        } else {
            radio.startStopOpusRxAudioStream(state: false)
        }
    }

    func detach() {
        opus?.delegate = nil
        remote?.delegate = nil
        opus = nil
        remote = nil
        player?.stop()
        player = nil
    }

    @objc private nonisolated func added(_ note: Notification) {
        guard let radio = Api.sharedInstance.radio else { return }
        let radioID = ObjectIdentifier(radio)
        let stream = note.object
        DispatchQueue.main.async { [weak self] in
            guard let self, Api.sharedInstance.radio.map(ObjectIdentifier.init) == radioID else { return }
            if let stream = stream as? OpusAudioStream {
                detach()
                opus = stream
                player = OpusPlayer()
                stream.delegate = player
            } else if let stream = stream as? RemoteRxAudioStream, UserDefaults.standard[AppPreferences.macAudioActive] {
                detach()
                remote = stream
                player = OpusPlayer()
                stream.delegate = player
            } else { return }
            if UserDefaults.standard[AppPreferences.macAudioActive] { player?.start() }
        }
    }

    @objc private nonisolated func removed(_ note: Notification) {
        guard let stream = note.object as AnyObject? else { return }
        let id = ObjectIdentifier(stream)
        DispatchQueue.main.async { [weak self] in
            guard let self, opus.map(ObjectIdentifier.init) == id || remote.map(ObjectIdentifier.init) == id else { return }
            detach()
        }
    }
}
