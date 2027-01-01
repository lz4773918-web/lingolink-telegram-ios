import Foundation
import TelegramCore

/// Derived data is local to the message. It cannot shadow Telegram's TranslationMessageAttribute.
/// Verify the source as well as the language so that edits invalidate pending or cached results.
public struct LingoLinkMessageTranslation: Codable {
    public enum Kind: String, Codable, Hashable {
        case text, poll, transcript, rich
    }

    public struct Source: Codable, Equatable {
        public let kind: Kind
        public let parts: [String]

        public init?(message: EngineRawMessage, kind: Kind) {
            self.kind = kind
            switch kind {
            case .text:
                guard !message.text.isEmpty else { return nil }
                self.parts = [message.text]
            case .poll:
                guard let poll = message.media.first(where: { $0 is TelegramMediaPoll }) as? TelegramMediaPoll else { return nil }
                self.parts = [poll.text] + poll.options.map(\.text)
            case .transcript:
                guard let audio = message.attributes.first(where: { $0 is AudioTranscriptionMessageAttribute }) as? AudioTranscriptionMessageAttribute,
                      !audio.isPending, !audio.text.isEmpty else { return nil }
                self.parts = [audio.text]
            case .rich:
                guard let rich = message.richText else { return nil }
                let page = rich.fullInstantPage ?? rich.instantPage
                guard page.isComplete else { return nil }
                let text = lingoLinkPageText(page)
                guard !text.isEmpty else { return nil }
                self.parts = [text]
            }
        }

        public func key(language: String) -> String {
            return "lingolink.v2.\(self.kind.rawValue).\(language)"
        }

        public func cached(in message: EngineRawMessage, language: String) -> [String]? {
            guard let data = message.attributes.first(where: { $0 is DerivedDataMessageAttribute }) as? DerivedDataMessageAttribute,
                  let bytes = data.data[self.key(language: language)]?.data,
                  let entry = try? JSONDecoder().decode(LingoLinkMessageTranslation.self, from: bytes),
                  entry.source == self, entry.parts.count == self.parts.count else { return nil }
            return entry.parts
        }
    }

    private let source: Source
    private let parts: [String]

    public init(source: Source, parts: [String]) {
        self.source = source
        self.parts = parts
    }

    public static func visibleParts(_ message: EngineRawMessage, kind: Kind, language: String?) -> [String]? {
        guard let language, let source = Source(message: message, kind: kind),
              let parts = source.cached(in: message, language: language), parts != source.parts else { return nil }
        return parts
    }

    public static func pageText(_ page: InstantPage) -> String {
        return lingoLinkPageText(page)
    }
}

private func lingoLinkPageText(_ instantPage: InstantPage) -> String {
    var pieces: [String] = []
    collectInstantPageTranslationText(instantPage.blocks, into: &pieces)
    return pieces.joined(separator: "\n")
}

private func collectInstantPageTranslationText(_ blocks: [InstantPageBlock], into pieces: inout [String]) {
    func append(_ text: RichText?) {
        if let text = text?.plainText, !text.isEmpty {
            pieces.append(text)
        }
    }

    for block in blocks {
        switch block {
        case let .title(text), let .subtitle(text), let .header(text), let .subheader(text), let .paragraph(text), let .footer(text), let .kicker(text), let .thinking(text):
            append(text)
        case let .heading(text, _):
            append(text)
        case let .preformatted(text, _):
            append(text)
        case let .list(items, _):
            for item in items {
                switch item {
                case let .text(text, _, _):
                    append(text)
                case let .blocks(blocks, _, _):
                    collectInstantPageTranslationText(blocks, into: &pieces)
                case .unknown:
                    break
                }
            }
        case let .blockQuote(blocks, caption, _):
            collectInstantPageTranslationText(blocks, into: &pieces)
            append(caption)
        case let .pullQuote(text, caption):
            append(text)
            append(caption)
        case let .details(title, blocks, _):
            append(title)
            collectInstantPageTranslationText(blocks, into: &pieces)
        case let .table(title, rows, _, _, _):
            append(title)
            for row in rows {
                for cell in row.cells {
                    append(cell.text)
                }
            }
        case let .image(_, caption, _, _, _), let .video(_, caption, _, _, _), let .audio(_, caption), let .document(_, caption), let .webEmbed(_, _, _, caption, _, _, _), let .map(_, _, _, _, caption):
            append(caption.text)
        case let .postEmbed(_, _, _, _, _, blocks, caption), let .collage(blocks, caption), let .slideshow(blocks, caption):
            collectInstantPageTranslationText(blocks, into: &pieces)
            append(caption.text)
        case let .cover(block):
            collectInstantPageTranslationText([block], into: &pieces)
        case .unsupported, .authorDate, .formula, .divider, .anchor, .buttonRow, .channelBanner, .relatedArticles:
            break
        }
    }
}
