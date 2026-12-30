// Exercises SmartLink claim validation and log rotation using controlled test inputs.

import Foundation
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
