// Starts and stops local playback as the radio session and Mac audio selection change.

import Foundation
import xLib6000

@MainActor
final class AudioCoordinator: NSObject {
    private var adapter: AudioStreamAdapter?
    private var playback: Task<Void, Never>?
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
            if radio.version.isNewApi { detach() } else { stopPlayback() }
        } else if radio.version.isNewApi {
            radio.requestRemoteRxAudioStream()
        } else {
            radio.startStopOpusRxAudioStream(state: true)
            startPlayback()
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
        stopPlayback()
        opus = nil
        remote = nil
    }

    private func stopPlayback() {
        opus?.delegate = nil
        remote?.delegate = nil
        playback?.cancel()
        adapter?.finish()
        adapter = nil
    }

    private func startPlayback() {
        guard adapter == nil, let streamID = opus?.id ?? remote?.id else { return }
        let next = AudioStreamAdapter()
        adapter = next
        opus?.delegate = next
        remote?.delegate = next

        // A rapid toggle or reconnect must finish stopping the previous engine first.
        let previous = playback
        playback = Task { [weak self] in
            await previous?.value
            guard !Task.isCancelled else { return }
            do {
                try await next.play(streamID: streamID)
            } catch {
                guard let self, self.adapter === next else { return }
                self.stopPlayback()
                AppLogger.sharedInstance.logMessage("Mac audio failed to start: \(error)", .error, #function, #file, #line)
            }
        }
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
            } else if let stream = stream as? RemoteRxAudioStream, UserDefaults.standard[AppPreferences.macAudioActive] {
                detach()
                remote = stream
            } else { return }
            if UserDefaults.standard[AppPreferences.macAudioActive] { startPlayback() }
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
