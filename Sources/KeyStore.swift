import Foundation
import Security

enum KeyStore {
 private static let service = "local.qianpeng.EquationNewsDesktop"
 private static let account = "blockbeats-api-key"
 private static var query: [String: Any] { [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: account] }
 static func load() throws -> String? {
  var q = query; q[kSecReturnData as String] = true; q[kSecMatchLimit as String] = kSecMatchLimitOne
  var result: CFTypeRef?
  let status = SecItemCopyMatching(q as CFDictionary, &result)
  if status == errSecItemNotFound { return nil }
  guard status == errSecSuccess, let data = result as? Data else { throw KeyError(status: status) }
  return String(data: data, encoding: .utf8)
 }
 static func save(_ input: String) throws {
  let key = input.trimmingCharacters(in: .whitespacesAndNewlines)
  guard !key.isEmpty, !key.contains("\n"), !key.contains("\r") else { throw KeyError(status: errSecParam) }
  let data = Data(key.utf8)
  let status = SecItemUpdate(query as CFDictionary, [kSecValueData as String: data] as CFDictionary)
  if status == errSecItemNotFound {
   var q = query; q[kSecValueData as String] = data
   q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
   let added = SecItemAdd(q as CFDictionary, nil)
   guard added == errSecSuccess else { throw KeyError(status: added) }
  } else if status != errSecSuccess { throw KeyError(status: status) }
 }
 struct KeyError: LocalizedError {
  let status: OSStatus
  var errorDescription: String? { "钥匙串访问失败（\(status)），请重试并允许本应用访问。" }
 }
}
