import Foundation
import Security
import SwiftSignalKit

/// LingoLink Gateway client shared by Telegram's automatic and manual translation flows.
/// Credentials are scoped to this app and stored in the iOS Keychain.
public final class LingoLinkTranslationService {
    public static let shared = LingoLinkTranslationService()
    public static let gatewayURL = URL(string: "https://lingolink-gateway.zhongdongahe.workers.dev")!

    private let queue = DispatchQueue(label: "LingoLinkTranslationService", qos: .userInitiated)
    private let session: URLSession
    private let keychainService = "com.lingolink.telegram.gateway"
    private var currentSession: SessionTokens?
    private let signedInPromise = ValuePromise<Bool>(false, ignoreRepeated: true)
    private var readingLanguage = UserDefaults.standard.string(forKey: "com.lingolink.telegram.reading-language") ?? "zh"
    private let readingLanguagePromise = ValuePromise<String>(UserDefaults.standard.string(forKey: "com.lingolink.telegram.reading-language") ?? "zh", ignoreRepeated: true)
    private var sendingLanguage = UserDefaults.standard.string(forKey: "com.lingolink.telegram.sending-language") ?? "en"
    private var peerSendingLanguages = UserDefaults.standard.dictionary(forKey: "com.lingolink.telegram.peer-sending-languages") as? [String: String] ?? [:]
    private var autoTranslatePeerKeys = Set(UserDefaults.standard.stringArray(forKey: "com.lingolink.telegram.auto-translate-peers") ?? [])
    private let autoTranslatePeerKeysPromise = ValuePromise<Set<String>>(Set(UserDefaults.standard.stringArray(forKey: "com.lingolink.telegram.auto-translate-peers") ?? []), ignoreRepeated: true)

    private struct SessionTokens: Codable {
        var accessToken: String
        var refreshToken: String
        var expiresAt: Date
        enum CodingKeys: String, CodingKey { case accessToken = "access_token", refreshToken = "refresh_token", expiresIn = "expires_in" }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            accessToken = try c.decode(String.self, forKey: .accessToken)
            refreshToken = try c.decode(String.self, forKey: .refreshToken)
            expiresAt = Date().addingTimeInterval(TimeInterval(try c.decode(Int.self, forKey: .expiresIn)))
        }
        init(accessToken: String, refreshToken: String, expiresAt: Date) { self.accessToken = accessToken; self.refreshToken = refreshToken; self.expiresAt = expiresAt }
        func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encode(accessToken, forKey: .accessToken); try c.encode(refreshToken, forKey: .refreshToken)
            try c.encode(max(1, Int(expiresAt.timeIntervalSinceNow)), forKey: .expiresIn)
        }
    }
    private struct TranslationReply: Decodable { let ok: Bool; let translations: [Item]?; let code: String?; let message: String?; struct Item: Decodable { let text: String } }
    private struct FailureReply: Decodable { let code: String?; let message: String? }

    private init() {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 30
        configuration.waitsForConnectivity = true
        self.session = URLSession(configuration: configuration)
        self.currentSession = try? readTokens()
        self.signedInPromise.set(self.currentSession != nil)
    }

    public var isSignedIn: Bool { queue.sync { currentSession != nil } }
    public var signedInSignal: Signal<Bool, NoError> { self.signedInPromise.get() }
    public var readingLanguageSignal: Signal<String, NoError> { self.readingLanguagePromise.get() }
    public var preferredTargetLanguage: String { queue.sync { sendingLanguage } }
    public var readingTargetLanguage: String { queue.sync { readingLanguage } }
    public var sendingTargetLanguage: String { queue.sync { sendingLanguage } }
    public func sendingTargetLanguage(peerKey: String) -> String { queue.sync { peerSendingLanguages[peerKey] ?? sendingLanguage } }
    public func setSendingTargetLanguage(_ language: String, peerKey: String) {
        queue.async {
            self.peerSendingLanguages[peerKey] = language
            UserDefaults.standard.set(self.peerSendingLanguages, forKey: "com.lingolink.telegram.peer-sending-languages")
        }
    }
    public func isAutoTranslationEnabled(peerKey: String) -> Bool { queue.sync { autoTranslatePeerKeys.contains(peerKey) } }
    public func autoTranslationEnabledSignal(peerKey: String) -> Signal<Bool, NoError> {
        return self.autoTranslatePeerKeysPromise.get()
        |> map { $0.contains(peerKey) }
        |> distinctUntilChanged
    }
    public func setAutoTranslationEnabled(_ enabled: Bool, peerKey: String) {
        queue.async {
            if enabled {
                self.autoTranslatePeerKeys.insert(peerKey)
            } else {
                self.autoTranslatePeerKeys.remove(peerKey)
            }
            UserDefaults.standard.set(Array(self.autoTranslatePeerKeys), forKey: "com.lingolink.telegram.auto-translate-peers")
            self.autoTranslatePeerKeysPromise.set(self.autoTranslatePeerKeys)
        }
    }
    public func setTargetLanguage(_ language: String) { setSendingLanguage(language) }
    public func setReadingLanguage(_ language: String) { queue.async { self.readingLanguage = language; UserDefaults.standard.set(language, forKey: "com.lingolink.telegram.reading-language"); self.readingLanguagePromise.set(language) } }
    public func setSendingLanguage(_ language: String) { queue.async { self.sendingLanguage = language; UserDefaults.standard.set(language, forKey: "com.lingolink.telegram.sending-language") } }

    public func login(email: String, password: String, completion: @escaping (Result<Void, Error>) -> Void) {
        queue.async {
            let installId = Self.installId()
            let payload: [String: Any] = ["email": email, "password": password, "install_id": installId, "device_name": "Telegram iOS", "platform": "ios", "app_version": "LingoLink"]
            do {
                let data = try JSONSerialization.data(withJSONObject: payload)
                let response = try self.perform(path: "/v1/auth/login", body: data, token: nil)
                let decoder = JSONDecoder()
                let decoded = try decoder.decode(SessionTokens.self, from: response)
                try self.writeTokens(decoded)
                self.currentSession = decoded
                self.signedInPromise.set(true)
                DispatchQueue.main.async { completion(.success(())) }
            } catch { DispatchQueue.main.async { completion(.failure(error)) } }
        }
    }

    public func register(email: String, password: String, completion: @escaping (Result<Void, Error>) -> Void) {
        queue.async {
            do {
                let payload: [String: Any] = ["email": email, "password": password, "install_id": Self.installId(), "device_name": "Telegram iOS", "platform": "ios", "app_version": "LingoLink"]
                let data = try JSONSerialization.data(withJSONObject: payload)
                let response = try self.perform(path: "/v1/auth/register", body: data, token: nil)
                if let tokens = try? JSONDecoder().decode(SessionTokens.self, from: response) {
                    try self.writeTokens(tokens); self.currentSession = tokens
                    self.signedInPromise.set(true)
                }
                DispatchQueue.main.async { completion(.success(())) }
            } catch { DispatchQueue.main.async { completion(.failure(error)) } }
        }
    }

    public func logout() {
        queue.async { self.currentSession = nil; self.signedInPromise.set(false); try? self.deleteTokens() }
    }

    public func translate(texts: [String], fromLang: String?, toLang: String, completion: @escaping (Result<[String], Error>) -> Void) {
        queue.async {
            do {
                let token = try self.validAccessToken()
                var payload: [String: Any] = ["texts": texts, "target_lang": Self.apiLanguage(toLang), "request_id": UUID().uuidString]
                if let fromLang, !fromLang.isEmpty { payload["source_lang"] = Self.apiLanguage(fromLang) }
                let body = try JSONSerialization.data(withJSONObject: payload)
                let data = try self.perform(path: "/v1/translate", body: body, token: token)
                let reply = try JSONDecoder().decode(TranslationReply.self, from: data)
                guard reply.ok, let items = reply.translations, items.count == texts.count else {
                    throw self.makeError(code: reply.code ?? "BAD_RESPONSE", message: reply.message ?? "翻译结果不完整")
                }
                DispatchQueue.main.async { completion(.success(items.map(\.text))) }
            } catch { DispatchQueue.main.async { completion(.failure(error)) } }
        }
    }

    private func validAccessToken() throws -> String {
        guard let currentSession else { throw makeError(code: "LOGIN_REQUIRED", message: "请先登录 LingoLink 账号") }
        if currentSession.expiresAt.timeIntervalSinceNow > 45 { return currentSession.accessToken }
        let body = try JSONSerialization.data(withJSONObject: ["refresh_token": currentSession.refreshToken])
        let data = try perform(path: "/v1/auth/refresh", body: body, token: nil)
        let renewed = try JSONDecoder().decode(SessionTokens.self, from: data)
        try writeTokens(renewed)
        self.currentSession = renewed
        return renewed.accessToken
    }

    private func perform(path: String, body: Data, token: String?) throws -> Data {
        var request = URLRequest(url: Self.gatewayURL.appendingPathComponent(String(path.dropFirst())))
        request.httpMethod = "POST"; request.httpBody = body
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        let semaphore = DispatchSemaphore(value: 0)
        var result: Result<(Data, URLResponse), Error>!
        session.dataTask(with: request) { data, response, error in
            if let error { result = .failure(error) }
            else if let data, let response { result = .success((data, response)) }
            else { result = .failure(self.makeError(code: "EMPTY_RESPONSE", message: "LingoLink 没有返回数据")) }
            semaphore.signal()
        }.resume()
        semaphore.wait()
        let (data, response) = try result.get()
        guard let http = response as? HTTPURLResponse else { throw makeError(code: "BAD_RESPONSE", message: "无法识别 LingoLink 响应") }
        guard (200..<300).contains(http.statusCode) else {
            let failure = try? JSONDecoder().decode(FailureReply.self, from: data)
            throw makeError(code: failure?.code ?? "HTTP_\(http.statusCode)", message: failure?.message ?? "LingoLink 请求失败")
        }
        return data
    }

    private func makeError(code: String, message: String) -> NSError {
        NSError(domain: "LingoLinkTranslation", code: 1, userInfo: [NSLocalizedDescriptionKey: "\(message) [\(code)]"])
    }

    private static func apiLanguage(_ language: String) -> String { language.replacingOccurrences(of: "-", with: "_").uppercased() }
    private static func installId() -> String {
        let key = "com.lingolink.telegram.install-id"
        if let value = UserDefaults.standard.string(forKey: key) { return value }
        let value = UUID().uuidString
        UserDefaults.standard.set(value, forKey: key)
        return value
    }

    private func readTokens() throws -> SessionTokens? {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: keychainService, kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = result as? Data else { throw makeError(code: "KEYCHAIN_READ", message: "无法读取 LingoLink 登录状态") }
        struct Stored: Decodable { let accessToken: String; let refreshToken: String; let expiresAt: Date }
        let stored = try JSONDecoder().decode(Stored.self, from: data)
        return SessionTokens(accessToken: stored.accessToken, refreshToken: stored.refreshToken, expiresAt: stored.expiresAt)
    }

    private func writeTokens(_ tokens: SessionTokens) throws {
        struct Stored: Encodable { let accessToken: String; let refreshToken: String; let expiresAt: Date }
        let data = try JSONEncoder().encode(Stored(accessToken: tokens.accessToken, refreshToken: tokens.refreshToken, expiresAt: tokens.expiresAt))
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: keychainService]
        SecItemDelete(query as CFDictionary)
        var item = query; item[kSecValueData as String] = data; item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        guard SecItemAdd(item as CFDictionary, nil) == errSecSuccess else { throw makeError(code: "KEYCHAIN_WRITE", message: "无法保存 LingoLink 登录状态") }
    }

    private func deleteTokens() throws {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: keychainService]
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw makeError(code: "KEYCHAIN_DELETE", message: "无法清除 LingoLink 登录状态") }
    }
}
