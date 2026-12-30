// Decodes SmartLink identity claims and checks their expected values without verifying signatures.

import Foundation

/// Checks SmartLink claims. This does not authenticate the JWT signature.
struct SmartLinkToken: Decodable {
    enum ValidationError: Error {
        case malformed, issuer, audience, expired, nonce
    }

    private struct Header: Decodable {
        let alg: String
    }

    private struct Audience: Decodable {
        let values: [String]

        init(from decoder: Decoder) throws {
            let container = try decoder.singleValueContainer()
            if let value = try? container.decode(String.self) {
                values = [value]
            } else {
                values = try container.decode([String].self)
            }
        }

        func contains(_ value: String) -> Bool {
            values.contains(value)
        }
    }

    private let iss: String
    private let aud: Audience
    private let exp: TimeInterval
    private let nonce: String?
    let email: String?
    let picture: String?

    static func decode(_ token: String, issuer: String, audience: String,
                       nonce: String? = nil, now: Date = Date()) throws -> SmartLinkToken {
        let parts = token.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 3,
              let headerData = decodeSegment(parts[0]),
              let header = try? JSONDecoder().decode(Header.self, from: headerData),
              !header.alg.isEmpty, header.alg.lowercased() != "none",
              let payload = decodeSegment(parts[1]),
              decodeSegment(parts[2]) != nil,
              let claims = try? JSONDecoder().decode(Self.self, from: payload) else {
            throw ValidationError.malformed
        }
        guard claims.iss == issuer else { throw ValidationError.issuer }
        guard claims.aud.contains(audience) else { throw ValidationError.audience }
        guard claims.exp > now.timeIntervalSince1970 else { throw ValidationError.expired }
        guard claims.nonce == nonce else { throw ValidationError.nonce }
        return claims
    }

    private static func decodeSegment(_ segment: Substring) -> Data? {
        guard !segment.isEmpty, segment.utf8.allSatisfy({ byte in
            switch byte {
            case 65...90, 97...122, 48...57, 45, 95: true
            default: false
            }
        }) else { return nil }
        var base64 = segment.replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        base64 += String(repeating: "=", count: (4 - base64.utf8.count % 4) % 4)
        return Data(base64Encoded: base64)
    }
}
