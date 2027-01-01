//
//  Keychain.swift
//  CommonCode
//
//  Created by Mario Illgen on 12.02.18.
//  Copyright © 2018 Mario Illgen. All rights reserved.
//

// Identifies stored credentials by service and account for reads, updates, and deletion.

import Foundation

import Security

final class Keychain {
    private static func query(_ service: String, account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
    }

    static func set(_ service: String, account: String, data: String) {
        var item = query(service, account: account)
        let value = Data(data.utf8)
        let changes = [kSecValueData as String: value]
        var status = SecItemUpdate(item as CFDictionary, changes as CFDictionary)
        if status == errSecItemNotFound {
            item[kSecValueData as String] = value
            status = SecItemAdd(item as CFDictionary, nil)
        }
        if status != errSecSuccess {
            print("Error setting keychain item: \(status)")
        }
    }

    static func get(_ service: String, account: String) -> String? {
        var item = query(service, account: account)
        item[kSecReturnData as String] = true
        item[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        guard SecItemCopyMatching(item as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func delete(_ service: String, account: String) {
        let item = query(service, account: account)
        let status = SecItemDelete(item as CFDictionary)
        if status != errSecSuccess && status != errSecItemNotFound {
            print("Error deleting keychain item: \(status)")
        }
    }
}
