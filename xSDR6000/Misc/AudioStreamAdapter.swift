// Bridges incoming Opus frames to asynchronous playback for a specific stream ID.

import xLib6000

/// Both radio APIs deliver Opus frames on the stream queue.
final class AudioStreamAdapter: StreamHandler, Sendable {
    // Bound queued latency to 100 ms if decoding falls behind.
    private let packets = AsyncStream<[UInt8]>.makeStream(bufferingPolicy: .bufferingNewest(10))

    func streamHandler<T>(_ streamFrame: T) {
        guard let frame = streamFrame as? RemoteRxAudioFrame,
              frame.numberOfSamples == frame.samples.count else { return }
        // Empty frames represent a lost packet and preserve its playback interval.
        packets.continuation.yield(frame.samples)
    }

    func finish() {
        packets.continuation.finish()
    }

    func play(streamID: UInt32) async throws {
        let output = RxAudioOutput(streamID)
        try await output.start()
        for await packet in packets.stream {
            guard !Task.isCancelled else { break }
            await output.audioProcessor(packet)
        }
        await output.stop()
    }
}
