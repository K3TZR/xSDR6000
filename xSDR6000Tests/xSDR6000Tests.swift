// Exercises SmartLink claim validation and log rotation using controlled test inputs.

import Foundation
import Metal
import MetalKit
import Testing
import xLib6000
@testable import xSDR6000

struct SmartLinkTokenTests {
    private func segment(_ json: String) -> String {
        Data(json.utf8).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    private func decode(_ payload: String, nonce: String? = nil) throws -> SmartLinkToken {
        let header = segment(#"{"alg":"RS256"}"#)
        return try SmartLinkToken.decode(header + "." + segment(payload) + ".AQ",
                                         issuer: "issuer", audience: "app", nonce: nonce,
                                         now: Date(timeIntervalSince1970: 100))
    }

    @Test func profile() throws {
        let claims = try decode(#"{"iss":"issuer","aud":"app","exp":101,"email":"a@example.org","picture":"https://example.org/a"}"#)
        #expect(claims.email == "a@example.org")
        #expect(claims.picture == "https://example.org/a")
    }

    @Test func severalAudiencesAndNonce() throws {
        let payload = #"{"iss":"issuer","aud":["other","app"],"exp":101,"nonce":"abc"}"#
        _ = try decode(payload, nonce: "abc")
        #expect(throws: SmartLinkToken.ValidationError.nonce) { try decode(payload) }
        #expect(throws: SmartLinkToken.ValidationError.nonce) { try decode(payload, nonce: "xyz") }
    }

    @Test func rejectsInvalidClaims() {
        #expect(throws: SmartLinkToken.ValidationError.expired) {
            try decode(#"{"iss":"issuer","aud":"app","exp":100}"#)
        }
        #expect(throws: SmartLinkToken.ValidationError.issuer) {
            try decode(#"{"iss":"other","aud":"app","exp":101}"#)
        }
        #expect(throws: SmartLinkToken.ValidationError.audience) {
            try decode(#"{"iss":"issuer","aud":["other"],"exp":101}"#)
        }
        #expect(throws: SmartLinkToken.ValidationError.malformed) {
            try decode(#"{"iss":"issuer","aud":"app"}"#)
        }
    }

    @Test func rejectsMalformedTokens() {
        let payload = segment(#"{"iss":"issuer","aud":"app","exp":101}"#)
        let header = segment(#"{"alg":"RS256"}"#)
        let unsigned = segment(#"{"alg":"none"}"#)
        for token in ["", "a.b", "a.b.c.d", header + ".!.AQ", header + "." + payload + ".",
                      unsigned + "." + payload + ".AQ", header + ".e30.AQ"] {
            #expect(throws: SmartLinkToken.ValidationError.malformed) {
                try SmartLinkToken.decode(token, issuer: "issuer", audience: "app")
            }
        }
    }
}

struct RotatingLogFileTests {
    @Test func rotationPreservesNewestFiveFiles() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("test.log")
        let writer = RotatingLogFile(url: url, maxBytes: 45)
        for index in 1...7 {
            writer.append("entry \(index)", level: .info)
        }
        writer.flush()
        #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path).count == 5)
        for index in 0...4 {
            let file = index == 0 ? url : directory.appendingPathComponent("test.\(index).log")
            let text = try String(contentsOf: file, encoding: .utf8)
            #expect(text.hasSuffix(" [Info] entry \(7 - index)\n"))
        }
    }

    @Test func existingLogAndViewerFilters() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        try "previous session\n".write(to: url, atomically: true, encoding: .utf8)
        let writer = RotatingLogFile(url: url)
        writer.append("detail", level: .debug)
        writer.append("warning", level: .warning)
        writer.append("failure", level: .severe)
        writer.flush()
        let text = try String(contentsOf: url, encoding: .utf8)
        #expect(text.hasPrefix("previous session\n"))
        let lines = text.split(whereSeparator: \.isNewline)
        let filtered = LogViewerModel.filteredText(lines, level: .warning, limit: .none, query: "")
        #expect(filtered.contains("[Warning] warning"))
        #expect(filtered.contains("[Error] [Severe] failure"))
        #expect(!filtered.contains("detail"))
    }
}

struct SmartLinkRefreshTests {
    @Test func distinguishesRejectedCredentialsFromTransientFailures() {
        let rejection = Data(#"{"error":"invalid_grant"}"#.utf8)
        let success = Data(#"{"id_token":"sample","expires_in":3600}"#.utf8)
        #expect(WanManager.refreshResult(status: 200, data: success) == .token("sample"))
        #expect(WanManager.refreshResult(status: 400, data: rejection) == .invalidGrant)
        #expect(WanManager.refreshResult(status: 503, data: rejection) == .failure)
        #expect(WanManager.refreshResult(status: 401, data: success) == .failure)
        #expect(WanManager.refreshResult(status: 200, data: Data()) == .failure)
    }
}

struct MetalPipelineTests {
    @Test(.enabled(if: MTLCreateSystemDefaultDevice() != nil))
    func concurrentRequestsSharePipelines() async throws {
        let device = try #require(MTLCreateSystemDefaultDevice())
        let cache = MetalPipelineCache()
        async let first = cache.pipeline(for: .panadapter, device: device)
        async let second = cache.pipeline(for: .panadapter, device: device)
        async let waterfall = cache.pipeline(for: .waterfall, device: device)
        let (a, b, c) = try await (first, second, waterfall)
        #expect(a === b)
        #expect(a !== c)
        let cached = try await cache.pipeline(for: .waterfall, device: device)
        #expect(c === cached)
    }
}

struct SpectrumSchedulingTests {
    private final class CountingView: MTKView {
        var draws = 0

        override func draw() {
            draws += 1
        }
    }

    @MainActor
    @Test(.enabled(if: MTLCreateSystemDefaultDevice() != nil))
    func frameAndResizeRespectDrawingState() async throws {
        let device = try #require(MTLCreateSystemDefaultDevice())
        let view = CountingView(frame: CGRect(x: 0, y: 0, width: 320, height: 160), device: device)
        view.isPaused = true
        view.enableSetNeedsDisplay = false
        let renderer = PanadapterRenderer(view: view, clearColor: NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 1))
        try await renderer.setup(device: device)
        var frame = PanadapterFrame(frameSize: 320)
        frame.totalBins = 320

        // Wait for the frame's queued invalidation without relying on a timer.
        func drainMainQueue() async {
            await withCheckedContinuation { continuation in
                DispatchQueue.main.async { continuation.resume() }
            }
        }

        renderer.drawingEnabled = true
        renderer.streamHandler(frame)
        renderer.streamHandler(frame)
        await drainMainQueue()
        #expect(view.draws == 1)

        renderer.streamHandler(frame)
        renderer.drawingEnabled = false
        await drainMainQueue()
        #expect(view.draws == 1)

        renderer.drawingEnabled = true
        renderer.mtkView(view, drawableSizeWillChange: view.drawableSize)
        await drainMainQueue()
        #expect(view.draws == 2)
    }
}

struct WaterfallDrawingTests {
    @Test(.enabled(if: MTLCreateSystemDefaultDevice() != nil))
    func wrappedHistoryUsesMatchingIntensitiesAndBinData() async throws {
        let device = try #require(MTLCreateSystemDefaultDevice())
        let pipeline = try await MetalPipelineCache.shared.pipeline(for: .waterfall, device: device)
        let queue = try #require(device.makeCommandQueue())
        let command = try #require(queue.makeCommandBuffer())
        let target = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm,
                                                              width: 8, height: 16, mipmapped: false)
        target.usage = .renderTarget
        target.storageMode = .shared
        let image = try #require(device.makeTexture(descriptor: target))
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = image
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].storeAction = .store
        let encoder = try #require(command.makeRenderCommandEncoder(descriptor: pass))
        encoder.setRenderPipelineState(pipeline)

        // With row 1 newest, the interior rows from top to bottom are 0, 4, 3.
        // Row 4 has no bin data and must be blank despite its nonzero intensity.
        let history: [UInt16] = [8192, 8192, 16384, 16384, 24576, 24576, 32768, 32768, 40960, 40960]
        let bins: [Float] = [0, 1, 0, 1, 0, 1, 0, 1, 0, 0]
        var constants = WaterfallRenderer.Constants(numberOfBufferLines: 5, numberOfScreenLines: 5,
                                                   topLineIndex: 1, binsPerLine: 2, endingFrequency: 1)
        encoder.setVertexBytes(history, length: history.count * MemoryLayout<UInt16>.stride, index: 0)
        encoder.setVertexBytes(bins, length: bins.count * MemoryLayout<Float>.stride, index: 1)
        encoder.setVertexBytes(&constants, length: MemoryLayout<WaterfallRenderer.Constants>.size, index: 2)

        let descriptor = MTLTextureDescriptor()
        descriptor.textureType = .type1D
        descriptor.pixelFormat = .r8Unorm
        descriptor.width = 8
        let gradient = try #require(device.makeTexture(descriptor: descriptor))
        let levels: [UInt8] = [0, 32, 64, 96, 128, 160, 192, 224]
        gradient.replace(region: MTLRegionMake1D(0, 8), mipmapLevel: 0, withBytes: levels, bytesPerRow: 8)
        encoder.setFragmentTexture(gradient, index: 0)
        encoder.setFragmentSamplerState(device.makeSamplerState(descriptor: MTLSamplerDescriptor()), index: 0)
        encoder.drawPrimitives(type: .lineStrip, vertexStart: 0, vertexCount: 2, instanceCount: 5)
        encoder.endEncoding()
        command.commit()
        await command.completed()
        #expect(command.status == .completed)

        // Sample around each line to allow for pixel center rounding.
        var pixels = [UInt8](repeating: 0, count: 8 * 16 * 4)
        image.getBytes(&pixels, bytesPerRow: 32, from: MTLRegionMake2D(0, 0, 8, 16), mipmapLevel: 0)
        func red(near y: Int) -> UInt8 {
            max(pixels[(y - 1) * 32 + 18], pixels[y * 32 + 18])
        }
        #expect(red(near: 4) == 32)
        #expect(red(near: 8) == 0)
        #expect(red(near: 12) == 128)
    }
}
