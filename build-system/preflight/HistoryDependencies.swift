// Type signatures for the early, compile-only check of LingoLinkHistory.swift.
// Never linked into the app. Bazel checks the real Telegram APIs in the full build.
import Foundation

enum Namespaces {
    enum Message {
        static let Cloud: Int32 = 0
    }
}

enum EngineMessage {
    struct Id: Hashable {
        let namespace: Int32
        let peerId: Int64
        let id: Int32
    }
}

public struct EngineRawMessage {
    let id: EngineMessage.Id
    let adAttribute: String?
}

struct LingoLinkMessageTranslation {
    enum Kind: Hashable { case text, poll, transcript, rich }
    struct Source: Equatable {
        let parts: [String]
        init?(message: EngineRawMessage, kind: Kind) { fatalError() }
        func cached(in message: EngineRawMessage, language: String) -> [String]? { fatalError() }
        func key(language: String) -> String { fatalError() }
    }
    let source: Source
    let parts: [String]
}

struct EngineCodableEntry {
    init?(_ translation: LingoLinkMessageTranslation) { fatalError() }
}

public struct AccountContext {
    let engine: Engine
    struct Engine {
        let messages: Messages
        struct Messages {
            func storeLocallyDerivedData(messageId: EngineMessage.Id, key: String, value: EngineCodableEntry?) -> WriteSignal { fatalError() }
        }
    }
}

struct WriteSignal {
    func startStandalone(completed: @escaping () -> Void) -> AnyObject { fatalError() }
}

func normalizeTranslationLanguage(_ code: String) -> String { fatalError() }
func lingoLinkPeerKey(_ id: Int64) -> String { fatalError() }

final class LingoLinkTranslationService {
    struct Settings {
        let enabled: Set<String>
        func readingLanguage(_ peer: String) -> String { fatalError() }
    }
    var sessionId: UUID { fatalError() }
    var settings: Settings? { fatalError() }
    static func forAccount(_ context: AccountContext) -> LingoLinkTranslationService { fatalError() }
    func translate(texts: [String], toLang: String, allowed: @escaping () -> Bool, completion: @escaping (Result<[String], Error>) -> Void) { fatalError() }
}
