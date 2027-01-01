import Foundation
import NaturalLanguage
import AccountContext
import TelegramCore
import SwiftSignalKit

public func lingoLinkNeedsTranslation(_ text: String, target: String) -> Bool {
    let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !value.isEmpty else { return false }
    // Ignore standalone links, commands, handles, numbers and emoji. Never guess the
    // source language for a whole conversation from one message.
    let sample = value.split(whereSeparator: { $0.isWhitespace }).filter { token in
        let lower = token.lowercased()
        return !["https://", "http://", "www.", "t.me/", "@", "/"].contains(where: { lower.hasPrefix($0) })
    }.joined(separator: " ")
    let letters = sample.unicodeScalars.filter { CharacterSet.letters.contains($0) }
    guard !letters.isEmpty else { return false }
    let han: (Unicode.Scalar) -> Bool = { (0x3400...0x9fff).contains($0.value) || (0x20000...0x323af).contains($0.value) }
    let kana: (Unicode.Scalar) -> Bool = { (0x3040...0x30ff).contains($0.value) || (0xff66...0xff9f).contains($0.value) }
    let hangul: (Unicode.Scalar) -> Bool = { (0xac00...0xd7af).contains($0.value) || (0x3130...0x318f).contains($0.value) }
    if target == "zh" { return !letters.allSatisfy(han) }
    if target == "ko" { return !letters.allSatisfy(hangul) }
    if target == "ja", letters.contains(where: kana) { return !letters.allSatisfy { kana($0) || han($0) } }
    // Do not let one dominant language hide fragments in another writing system.
    if letters.contains(where: { han($0) || kana($0) || hangul($0) }) { return true }
    if letters.contains(where: { (0x400...0x52f).contains($0.value) }) && letters.contains(where: { $0.value < 128 }) { return true }
    if target == "en", ["ok", "hi", "no", "yes", "hey", "hello", "thanks", "thank you"].contains(sample.lowercased().trimmingCharacters(in: .punctuationCharacters)) {
        return false
    }
    guard letters.count >= 5 else { return true }
    let recognizer = NLLanguageRecognizer()
    recognizer.processString(String(sample.prefix(512)))
    guard let dominant = recognizer.dominantLanguage, normalizeTranslationLanguage(dominant.rawValue) == target,
          let confidence = recognizer.languageHypotheses(withMaximum: 3)[dominant], confidence >= 0.85 else { return true }
    return false
}

/// The history owns only the visible window. A source stays reserved until Postbox
/// commits it. The user can continue reading the original throughout.
public final class LingoLinkHistory {
    private typealias Translation = LingoLinkMessageTranslation
    private struct Key: Hashable {
        let session: UUID
        let id: EngineMessage.Id
        let language: String
        let kind: Translation.Kind
    }

    // Two chat views can briefly overlap during navigation. Wake the other view on
    // completion, including when the first view disappeared or its message was edited.
    private typealias Waiter = (Translation.Source?) -> Void
    private static var pending: [Key: [ObjectIdentifier: Waiter]] = [:]

    private static func release(_ jobs: [Key: Translation.Source], completed: [Key: Translation.Source]) {
        for key in jobs.keys {
            guard let waiters = self.pending.removeValue(forKey: key) else { continue }
            for notify in waiters.values { notify(completed[key]) }
        }
    }

    private var visible: [Key: Translation.Source] = [:]
    private var finished: [Key: Translation.Source] = [:]
    private var failures: [Key: Int] = [:]
    private var nextAttempt: [Key: Date] = [:]
    private var lastNotice = Date.distantPast
    private var running = false

    public init() {}

    public func update(context: AccountContext, messages: [EngineRawMessage], language: String?, failure: @escaping () -> Void) {
        guard language != nil || !self.visible.isEmpty else { return }
        let client = LingoLinkTranslationService.forAccount(context)
        var visible: [Key: Translation.Source] = [:]
        if let language, let settings = client.settings {
            for message in messages where message.id.namespace == Namespaces.Message.Cloud && message.adAttribute == nil {
                let peer = lingoLinkPeerKey(message.id.peerId)
                guard settings.enabled.contains(peer), settings.readingLanguage(peer) == language else { continue }
                for kind in [Translation.Kind.text, .poll, .transcript, .rich] {
                    guard let source = Translation.Source(message: message, kind: kind),
                          source.cached(in: message, language: language) == nil else { continue }
                    let key = Key(session: client.sessionId, id: message.id, language: language, kind: kind)
                    visible[key] = source
                }
            }
        }
        self.finished = self.finished.filter { visible[$0.key] == $0.value }
        self.failures = self.failures.filter { visible[$0.key] != nil && visible[$0.key] == self.visible[$0.key] }
        self.nextAttempt = self.nextAttempt.filter { visible[$0.key] != nil && visible[$0.key] == self.visible[$0.key] }
        self.visible = visible
        self.pump(context: context, failure: failure)
    }

    private func pump(context: AccountContext, failure: @escaping () -> Void) {
        guard !self.running, !self.visible.isEmpty else { return }
        let client = LingoLinkTranslationService.forAccount(context)
        let now = Date()
        var batch: [Key: Translation.Source] = [:]
        for (key, source) in self.visible where self.finished[key] != source {
            guard Self.allowed(client, key), (self.nextAttempt[key] ?? .distantPast) <= now else { continue }
            if Self.pending[key] != nil {
                Self.pending[key]?[ObjectIdentifier(self)] = { [weak self] completed in
                    guard let self, let current = self.visible[key] else { return }
                    if current == completed { self.finished[key] = current }
                    self.pump(context: context, failure: failure)
                }
                continue
            }
            batch[key] = source
            Self.pending[key] = [:]
            if batch.count == 6 { break }
        }
        guard let language = batch.keys.first?.language else { return }
        self.running = true
        let jobs = batch
        // Match the main-queue capture. Even after the chat closes, dispatch
        // the completion so it releases the pending keys for other chat views.
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let texts = Array(Set(jobs.values.flatMap(\.parts).filter { lingoLinkNeedsTranslation($0, target: language) }))
            DispatchQueue.main.async { [weak self] in
                let complete: (Result<[String], Error>) -> Void = { [weak self] result in
                    guard let self else {
                        Self.release(jobs, completed: [:])
                        return
                    }
                    self.finish(context: context, jobs: jobs, texts: texts, result: result, failure: failure)
                }
                if self == nil || texts.isEmpty {
                    complete(.success([]))
                } else {
                    client.translate(texts: texts, toLang: language, allowed: {
                        jobs.keys.allSatisfy { Self.allowed(client, $0) }
                    }, completion: complete)
                }
            }
        }
    }

    private static func allowed(_ client: LingoLinkTranslationService, _ key: Key) -> Bool {
        let peer = lingoLinkPeerKey(key.id.peerId)
        guard client.sessionId == key.session, let settings = client.settings else { return false }
        return settings.enabled.contains(peer) && settings.readingLanguage(peer) == key.language
    }

    private func finish(context: AccountContext, jobs: [Key: Translation.Source], texts: [String], result: Result<[String], Error>, failure: @escaping () -> Void) {
        let group = DispatchGroup()
        let client = LingoLinkTranslationService.forAccount(context)
        var replacements: [String: String]?
        if case let .success(translations) = result, translations.count == texts.count {
            replacements = Dictionary(uniqueKeysWithValues: zip(texts, translations))
        }
        var retry = false
        for (key, source) in jobs {
            guard self.visible[key] == source, Self.allowed(client, key) else { continue }
            if let replacements {
                let parts = source.parts.map { replacements[$0] ?? $0 }
                self.finished[key] = source
                // Also remember a server-confirmed unchanged translation. Pure emoji,
                // links and same-language text skipped locally never need a database write.
                // Postbox's adapted encoder traps on the single-value container
                // requested by the raw-value Kind enum. Store opaque JSON bytes.
                guard source.parts.contains(where: { replacements[$0] != nil }),
                      let bytes = try? JSONEncoder().encode(Translation(source: source, parts: parts)) else { continue }
                let value = EngineCodableEntry(data: bytes)
                group.enter()
                let _ = context.engine.messages.storeLocallyDerivedData(messageId: key.id, key: source.key(language: key.language), value: value).startStandalone(completed: {
                    group.leave()
                })
            } else {
                let count = (self.failures[key] ?? 0) + 1
                self.failures[key] = count
                self.nextAttempt[key] = count == 1 ? Date().addingTimeInterval(5) : .distantFuture
                if count == 1 {
                    retry = true
                } else if Date().timeIntervalSince(self.lastNotice) > 60 {
                    self.lastNotice = Date()
                    failure()
                }
            }
        }
        if retry {
            DispatchQueue.main.asyncAfter(deadline: .now() + 5.1) { [weak self] in
                self?.pump(context: context, failure: failure)
            }
        }
        let completed = self.finished
        group.notify(queue: .main) { [weak self] in
            Self.release(jobs, completed: completed)
            self?.running = false
            self?.pump(context: context, failure: failure)
        }
    }
}
