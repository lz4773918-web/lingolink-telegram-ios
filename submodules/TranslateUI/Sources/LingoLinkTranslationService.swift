import Foundation
import Security
import CryptoKit
import SwiftSignalKit
import AccountContext
import TelegramCore

public func lingoLinkPeerKey(_ id: EnginePeer.Id) -> String {
    return "\(id.namespace._internalGetInt32Value()):\(id.id._internalGetInt64Value())"
}

public func lingoLinkSupportsPeer(context: AccountContext, id: EnginePeer.Id) -> Bool {
    return id != context.account.peerId && id.namespace != Namespaces.Peer.SecretChat && id.id._internalGetInt64Value() != 777000
}

public func lingoLinkSupportsSubject(_ subject: ChatControllerSubject?) -> Bool {
    switch subject {
    case nil, .message?, .scheduledMessages?:
        return true
    default:
        return false
    }
}

public struct LingoLinkPreferences: Codable, Equatable {
    public var reading = "zh"
    public var sending = "en"
    public var enabled = Set<String>()
    public var readingOverrides: [String: String] = [:]
    public var sendingOverrides: [String: String] = [:]

    public func readingLanguage(_ peer: String) -> String { self.readingOverrides[peer] ?? self.reading }
    public func sendingLanguage(_ peer: String) -> String { self.sendingOverrides[peer] ?? self.sending }
}

/// One client per Telegram account. Only authenticated profiles own chat choices.
/// UI state and request completions are serialized on main, never waiting for the network.
public final class LingoLinkTranslationService {
    private static let clients = Atomic<[Int64: LingoLinkTranslationService]>(value: [:])

    public static func forAccount(_ context: AccountContext) -> LingoLinkTranslationService {
        let id = context.account.id.int64
        return clients.modify { clients in
            if clients[id] != nil { return clients }
            var updated = clients
            updated[id] = LingoLinkTranslationService(accountId: id)
            return updated
        }[id]!
    }

    private static let gatewayURL = URL(string: "https://lingolink-gateway.zhongdongahe.workers.dev")!
    private let keychainService: String
    private let session: URLSession
    private var authenticating = false
    private var currentSession: SessionTokens?
    private var profile: String?
    private var generation = UUID()
    private var waitingForRefresh: [(Result<String, Error>) -> Void] = []
    private var tasks: [UUID: URLSessionDataTask] = [:]
    private let preferencesPromise = ValuePromise<LingoLinkPreferences?>(nil, ignoreRepeated: true)
    public var settingsSignal: Signal<LingoLinkPreferences?, NoError> { self.preferencesPromise.get() }
    // Menu construction can read preferences off the main queue.
    private let snapshot = Atomic<LingoLinkPreferences?>(value: nil)
    public private(set) var settings: LingoLinkPreferences? {
        get { self.snapshot.with { $0 } }
        set {
            _ = self.snapshot.swap(newValue)
            self.preferencesPromise.set(newValue)
        }
    }
    public var isSignedIn: Bool { self.settings != nil }
    public var sessionId: UUID { self.generation }

    public func updateSettings(_ change: (inout LingoLinkPreferences) -> Void) {
        guard var value = self.settings, let profile = self.profile else { return }
        change(&value)
        guard let data = try? JSONEncoder().encode(value) else { return }
        UserDefaults.standard.set(data, forKey: self.keychainService + "." + profile)
        self.settings = value
    }

    private func loadSettings(profile: String) {
        self.profile = profile
        let data = UserDefaults.standard.data(forKey: self.keychainService + "." + profile)
        self.settings = data.flatMap { try? JSONDecoder().decode(LingoLinkPreferences.self, from: $0) } ?? LingoLinkPreferences()
    }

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

    private init(accountId: Int64) {
        self.keychainService = "com.lingolink.telegram.gateway.\(accountId)"
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 25
        configuration.timeoutIntervalForResource = 35
        configuration.waitsForConnectivity = false
        self.session = URLSession(configuration: configuration)
        if let stored = try? self.readTokens() {
            self.currentSession = stored.tokens
            self.loadSettings(profile: stored.profile)
        }
    }

    public func authenticate(email: String, password: String, register: Bool, formStartedAt: Date, completion: @escaping (Result<Void, Error>) -> Void) {
        guard !self.authenticating, !self.isSignedIn else {
            completion(.failure(self.makeError(code: "AUTH_BUSY", message: "账号正在登录或已登录")))
            return
        }
        self.authenticating = true
        let payload: [String: Any] = ["email": email, "password": password, "install_id": Self.installId(), "device_name": "Telegram iOS", "platform": "ios", "app_version": "LingoLink", "form_started_at": Int64(formStartedAt.timeIntervalSince1970 * 1000)]
        let profile = SHA256.hash(data: Data((Self.installId() + "|" + email.lowercased()).utf8)).map { String(format: "%02x", $0) }.joined()
        let finish: (Result<Data, Error>) -> Void = { result in
            self.authenticating = false
            do {
                let data = try result.get()
                if let tokens = try? JSONDecoder().decode(SessionTokens.self, from: data) {
                    try self.writeTokens(tokens, profile: profile)
                    self.generation = UUID()
                    self.currentSession = tokens
                    self.loadSettings(profile: profile)
                } else if register {
                    struct RegistrationReply: Decodable { let ok: Bool }
                    guard (try? JSONDecoder().decode(RegistrationReply.self, from: data))?.ok == true else {
                        throw self.makeError(code: "REGISTER_RESPONSE", message: "无法确认注册结果，请检查邮箱后再登录")
                    }
                } else {
                    throw self.makeError(code: "LOGIN_RESPONSE", message: "登录信息不完整，请重新登录")
                }
                completion(.success(()))
            } catch { completion(.failure(error)) }
        }
        guard register else {
            self.perform(path: "/v1/auth/login", payload: payload, token: nil, completion: finish)
            return
        }
        let generation = self.generation
        self.perform(path: "/v1/auth/challenge", payload: ["purpose": "register"], token: nil) { response in
            DispatchQueue.global(qos: .userInitiated).async {
                let proof = Result { try JSONDecoder().decode(LingoLinkRegistration.self, from: response.get()).fields() }
                DispatchQueue.main.async {
                    guard self.generation == generation else {
                        finish(.failure(URLError(.cancelled)))
                        return
                    }
                    do {
                        var body = payload
                        for (key, value) in try proof.get() { body[key] = value }
                        self.perform(path: "/v1/auth/register", payload: body, token: nil, completion: finish)
                    } catch {
                        finish(.failure(error))
                    }
                }
            }
        }
    }

    public func logout() throws {
        try self.deleteTokens()
        self.generation = UUID()
        self.currentSession = nil
        self.profile = nil
        for task in self.tasks.values { task.cancel() }
        self.tasks.removeAll()
        self.settings = nil
        self.finishRefresh(.failure(URLError(.cancelled)))
    }

    private func finishRefresh(_ result: Result<String, Error>) {
        let completions = self.waitingForRefresh
        self.waitingForRefresh.removeAll()
        for completion in completions { completion(result) }
    }

    private func accessToken(completion: @escaping (Result<String, Error>) -> Void) {
        guard let tokens = self.currentSession, let profile = self.profile else {
            completion(.failure(self.makeError(code: "LOGIN_REQUIRED", message: "请先登录 LingoLink 账号")))
            return
        }
        if tokens.expiresAt.timeIntervalSinceNow > 45 {
            completion(.success(tokens.accessToken))
            return
        }
        self.waitingForRefresh.append(completion)
        guard self.waitingForRefresh.count == 1 else { return }
        let generation = self.generation
        self.perform(path: "/v1/auth/refresh", payload: ["refresh_token": tokens.refreshToken], token: nil) { result in
            guard generation == self.generation else { return }
            do {
                let renewed = try JSONDecoder().decode(SessionTokens.self, from: result.get())
                try self.writeTokens(renewed, profile: profile)
                self.currentSession = renewed
                self.finishRefresh(.success(renewed.accessToken))
            } catch { self.finishRefresh(.failure(error)) }
        }
    }

    public func translate(texts: [String], toLang: String, allowed: @escaping () -> Bool, completion: @escaping (Result<[String], Error>) -> Void) {
        let generation = self.generation
        self.accessToken { tokenResult in
            guard generation == self.generation, allowed() else {
                completion(.failure(URLError(.cancelled)))
                return
            }
            switch tokenResult {
            case let .failure(error):
                completion(.failure(error))
            case let .success(token):
                // Omit source_lang. Languages can differ even on neighboring messages.
                let payload: [String: Any] = ["texts": texts, "target_lang": Self.apiLanguage(toLang), "request_id": UUID().uuidString]
                self.perform(path: "/v1/translate", payload: payload, token: token) { result in
                    guard generation == self.generation, allowed() else {
                        completion(.failure(URLError(.cancelled)))
                        return
                    }
                    do {
                        let reply = try JSONDecoder().decode(TranslationReply.self, from: result.get())
                        guard reply.ok, let items = reply.translations, items.count == texts.count, items.allSatisfy({ !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) else {
                            throw self.makeError(code: reply.code ?? "BAD_RESPONSE", message: reply.message ?? "翻译结果不完整")
                        }
                        completion(.success(items.map(\.text)))
                    } catch { completion(.failure(error)) }
                }
            }
        }
    }

    private func perform(path: String, payload: [String: Any], token: String?, completion: @escaping (Result<Data, Error>) -> Void) {
        var request = URLRequest(url: Self.gatewayURL.appendingPathComponent(String(path.dropFirst())))
        request.httpMethod = "POST"
        do {
            request.httpBody = try JSONSerialization.data(withJSONObject: payload)
        } catch {
            completion(.failure(error))
            return
        }
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        let id = UUID()
        let generation = self.generation
        let task = self.session.dataTask(with: request) { data, response, error in
            DispatchQueue.main.async {
                self.tasks[id] = nil
                guard self.generation == generation else {
                    completion(.failure(URLError(.cancelled)))
                    return
                }
                if let error {
                    completion(.failure(error))
                } else if let data, let http = response as? HTTPURLResponse {
                    if (200..<300).contains(http.statusCode) {
                        completion(.success(data))
                    } else {
                        let failure = try? JSONDecoder().decode(FailureReply.self, from: data)
                        completion(.failure(self.makeError(code: failure?.code ?? "HTTP_\(http.statusCode)", message: failure?.message ?? "LingoLink 请求失败")))
                    }
                } else {
                    completion(.failure(self.makeError(code: "EMPTY_RESPONSE", message: "LingoLink 没有返回数据")))
                }
            }
        }
        self.tasks[id] = task
        task.resume()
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

    private func readTokens() throws -> (tokens: SessionTokens, profile: String)? {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: keychainService, kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = result as? Data else { throw makeError(code: "KEYCHAIN_READ", message: "无法读取 LingoLink 登录状态") }
        struct Stored: Decodable { let accessToken: String; let refreshToken: String; let expiresAt: Date; let profile: String }
        let stored = try JSONDecoder().decode(Stored.self, from: data)
        return (SessionTokens(accessToken: stored.accessToken, refreshToken: stored.refreshToken, expiresAt: stored.expiresAt), stored.profile)
    }

    private func writeTokens(_ tokens: SessionTokens, profile: String) throws {
        struct Stored: Encodable { let accessToken: String; let refreshToken: String; let expiresAt: Date; let profile: String }
        let data = try JSONEncoder().encode(Stored(accessToken: tokens.accessToken, refreshToken: tokens.refreshToken, expiresAt: tokens.expiresAt, profile: profile))
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: keychainService]
        let status = SecItemUpdate(query as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        if status == errSecSuccess { return }
        var item = query; item[kSecValueData as String] = data; item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        guard SecItemAdd(item as CFDictionary, nil) == errSecSuccess else { throw makeError(code: "KEYCHAIN_WRITE", message: "无法保存 LingoLink 登录状态") }
    }

    private func deleteTokens() throws {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: keychainService]
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw makeError(code: "KEYCHAIN_DELETE", message: "无法清除 LingoLink 登录状态") }
    }
}
