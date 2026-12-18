//
//  KeychainManager.swift
//  Wishie
//
//  Created by Nguyễn Khang Hữu on 14/10/25.
//


import Foundation
import OSLog
import Security

final class KeychainManager {
    static let shared = KeychainManager()
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Wishie", category: "Keychain")
    private init() {}

    func save(key: String, value: String) {
        guard let data = value.data(using: .utf8) else { return }

        // Delete-then-add (not update) so an item written by an older build also picks up the
        // accessibility below the next time it is saved.
        let query = [kSecClass: kSecClassGenericPassword,
                     kSecAttrAccount: key] as CFDictionary
        SecItemDelete(query)

        // AfterFirstUnlock: the widget's background refresh must read the session while the device
        // is locked. ThisDeviceOnly: tokens never leave the device in a backup or a migration.
        let attributes = [kSecClass: kSecClassGenericPassword,
                          kSecAttrAccount: key,
                          kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
                          kSecValueData: data] as CFDictionary
        let status = SecItemAdd(attributes, nil)
        if status != errSecSuccess {
            logger.error("Keychain save failed for \(key, privacy: .public): \(status)")
        }
    }

    func load(key: String) -> String? {
        let query = [kSecClass: kSecClassGenericPassword,
                     kSecAttrAccount: key,
                     kSecReturnData: true,
                     kSecMatchLimit: kSecMatchLimitOne] as CFDictionary

        var dataTypeRef: AnyObject?
        let status = SecItemCopyMatching(query, &dataTypeRef)
        if status == errSecSuccess, let data = dataTypeRef as? Data {
            return String(data: data, encoding: .utf8)
        } else {
            return nil
        }
    }

    func delete(key: String) {
        let query = [kSecClass: kSecClassGenericPassword,
                     kSecAttrAccount: key] as CFDictionary
        SecItemDelete(query)
    }

    /// Deletes every item of every class the app can reach, including ones written by SDKs
    /// (Google Sign-In, Firebase Auth) that belong to a previous install.
    func deleteAll() {
        let classes = [kSecClassGenericPassword, kSecClassInternetPassword, kSecClassCertificate, kSecClassKey, kSecClassIdentity]
        for secClass in classes {
            let status = SecItemDelete([kSecClass: secClass] as CFDictionary)
            if status != errSecSuccess && status != errSecItemNotFound {
                logger.error("Keychain wipe failed for a class: \(status)")
            }
        }
    }
}
