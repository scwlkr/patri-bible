import CorpusVerifier
import Foundation

public struct NativeStoredPassageTarget: Codable, Equatable, Sendable {
    public let bookID: String
    public let chapter: Int
    public let verse: Int?
    public let endVerse: Int?

    public init?(
        bookID: String,
        chapter: Int,
        verse: Int? = nil,
        endVerse: Int? = nil
    ) {
        guard
            NativeLocalProfile.matches(bookID, "^[A-Z0-9]{3}$"),
            chapter > 0, chapter <= 9_007_199_254_740_991
        else {
            return nil
        }
        if let verse, verse <= 0 || verse > 9_007_199_254_740_991 { return nil }
        if let endVerse {
            guard let verse, endVerse >= verse, endVerse <= 9_007_199_254_740_991 else { return nil }
        }
        self.bookID = bookID
        self.chapter = chapter
        self.verse = verse
        self.endVerse = endVerse
    }

    public init?(passageTarget: PassageTarget) {
        self.init(
            bookID: passageTarget.bookID,
            chapter: passageTarget.chapter,
            verse: passageTarget.verse,
            endVerse: passageTarget.endVerse
        )
    }

    public var passageTarget: PassageTarget {
        PassageTarget(
            bookID: bookID,
            chapter: chapter,
            verse: verse,
            endVerse: endVerse
        )
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        guard let value = NativeStoredPassageTarget(
            bookID: try container.decode(String.self, forKey: .bookID),
            chapter: try container.decode(Int.self, forKey: .chapter),
            verse: try container.decodeIfPresent(Int.self, forKey: .verse),
            endVerse: try container.decodeIfPresent(Int.self, forKey: .endVerse)
        ) else {
            throw DecodingError.dataCorruptedError(
                forKey: .bookID,
                in: container,
                debugDescription: "Invalid saved Passage Target"
            )
        }
        self = value
    }
}

public struct NativeReaderResume: Codable, Equatable, Sendable {
    public let translationID: String
    public let target: NativeStoredPassageTarget

    public init?(translationID: String, target: NativeStoredPassageTarget) {
        guard Self.isValidTranslationID(translationID) else { return nil }
        self.translationID = translationID
        self.target = target
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        guard let value = NativeReaderResume(
            translationID: try container.decode(String.self, forKey: .translationID),
            target: try container.decode(NativeStoredPassageTarget.self, forKey: .target)
        ) else {
            throw DecodingError.dataCorruptedError(
                forKey: .translationID,
                in: container,
                debugDescription: "Invalid saved translation identity"
            )
        }
        self = value
    }

    private static func isValidTranslationID(_ value: String) -> Bool {
        NativeLocalProfile.matches(value, "^[a-z0-9][a-z0-9-]{0,79}$")
    }
}

public struct NativeReaderPresentation: Codable, Equatable, Sendable {
    public enum TextSize: String, Codable, CaseIterable, Hashable, Sendable {
        case small
        case standard
        case large
    }

    public enum TypeTreatment: String, Codable, CaseIterable, Hashable, Sendable {
        case serif
        case system
    }

    public enum LineSpacing: String, Codable, CaseIterable, Hashable, Sendable {
        case compact
        case standard
        case relaxed
    }

    public enum ReadingMeasure: String, Codable, CaseIterable, Hashable, Sendable {
        case focused
        case standard
        case wide
    }

    public enum Appearance: String, Codable, CaseIterable, Hashable, Sendable {
        case light
        case paper
        case dark
    }

    public var textSize: TextSize
    public var typeTreatment: TypeTreatment
    public var lineSpacing: LineSpacing
    public var readingMeasure: ReadingMeasure
    public var appearance: Appearance

    public init(
        textSize: TextSize = .standard,
        typeTreatment: TypeTreatment = .serif,
        lineSpacing: LineSpacing = .standard,
        readingMeasure: ReadingMeasure = .standard,
        appearance: Appearance = .paper
    ) {
        self.textSize = textSize
        self.typeTreatment = typeTreatment
        self.lineSpacing = lineSpacing
        self.readingMeasure = readingMeasure
        self.appearance = appearance
    }
}

public struct NativeStoredReaderState: Codable, Equatable, Sendable {
    public var schemaVersion: Int
    public var resume: NativeReaderResume?
    public var presentation: NativeReaderPresentation
    public var profile: NativeLocalProfile?

    public init(
        schemaVersion: Int = 2,
        resume: NativeReaderResume? = nil,
        presentation: NativeReaderPresentation = NativeReaderPresentation(),
        profile: NativeLocalProfile? = nil
    ) {
        self.schemaVersion = schemaVersion
        self.resume = resume
        self.presentation = presentation
        self.profile = profile
    }

    public static let defaults = NativeStoredReaderState()

    private enum CodingKeys: String, CodingKey {
        case schemaVersion
        case resume
        case presentation
        case profile
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(schemaVersion, forKey: .schemaVersion)
        if let resume {
            try container.encode(resume, forKey: .resume)
        } else {
            try container.encodeNil(forKey: .resume)
        }
        try container.encode(presentation, forKey: .presentation)
        try container.encodeIfPresent(profile, forKey: .profile)
    }

    fileprivate var isValid: Bool {
        schemaVersion == 2
            && (profile?.isValid ?? true)
    }
}

public enum NativeReaderStateLoadResult: Equatable, Sendable {
    case missing
    case ready(NativeStoredReaderState)
    case rejected(code: String)
}

public enum NativeReaderRestorePlan: Equatable, Sendable {
    case defaults
    case resume(NativeStoredReaderState)

    public static func forLoadResult(_ result: NativeReaderStateLoadResult) -> Self {
        if case let .ready(state) = result { return .resume(state) }
        return .defaults
    }
}

public enum NativeReaderStateStorageError: Error, Equatable, Sendable {
    case corrupt
    case unavailable
}



private enum NativeReaderStateCodec {
    static let maximumBytes = 4 * 1_024 * 1_024

    static func encode(_ state: NativeStoredReaderState) throws -> String {
        guard state.isValid else { throw NativeReaderStateStorageError.corrupt }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(state)
        guard
            data.count <= maximumBytes,
            let value = String(data: data, encoding: .utf8)
        else {
            throw NativeReaderStateStorageError.corrupt
        }
        return value
    }

    static func decode(_ value: String) -> NativeStoredReaderState? {
        var data = Data(value.utf8)
        guard data.count <= maximumBytes else { return nil }
        if let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           readerJSONInteger(root["schemaVersion"]) == 1 {
            guard let projected = try? NativeRetiredProfileV1.reader(root),
                  let upgraded = try? JSONSerialization.data(withJSONObject: projected) else { return nil }
            data = upgraded
        }
        guard hasExactShape(data) else { return nil }
        guard
            let state = try? JSONDecoder().decode(NativeStoredReaderState.self, from: data),
            state.isValid
        else {
            return nil
        }
        return state
    }

    private static func hasExactShape(_ data: Data) -> Bool {
        guard
            let root = try? JSONSerialization.jsonObject(with: data),
            let state = root as? [String: Any],
            Set(state.keys).isSuperset(of: ["schemaVersion", "resume", "presentation"]),
            Set(state.keys).isSubset(of: ["schemaVersion", "resume", "presentation", "profile"]),
            let presentation = state["presentation"] as? [String: Any],
            hasExactKeys(
                presentation,
                ["textSize", "typeTreatment", "lineSpacing", "readingMeasure", "appearance"]
            )
        else {
            return false
        }
        if let profile = state["profile"], !NativeLocalProfileShape.profile(profile) { return false }
        if state["resume"] is NSNull { return true }
        guard
            let resume = state["resume"] as? [String: Any],
            hasExactKeys(resume, ["translationID", "target"])
        else {
            return false
        }
        return targetHasExactShape(resume["target"])
    }

    private static func targetHasExactShape(_ value: Any?) -> Bool {
        guard let target = value as? [String: Any] else { return false }
        let keys = Set(target.keys)
        return keys.isSuperset(of: ["bookID", "chapter"])
            && keys.isSubset(of: ["bookID", "chapter", "verse", "endVerse"])
    }

    private static func hasExactKeys(_ value: [String: Any], _ keys: Set<String>) -> Bool {
        Set(value.keys) == keys
    }
}

@MainActor
protocol NativeReaderStatePersisting: AnyObject {
    func load() -> NativeReaderStateLoadResult
    func readForWrite() -> NativeReaderStateWriteSource
    func save(_ state: NativeStoredReaderState) throws
    func save(_ state: NativeStoredReaderState, defaultTranslationID: String) throws
    func save(_ state: NativeStoredReaderState, defaultTranslationID: String, source: NativeReaderStateWriteSource) throws
    func saveAcknowledged(_ state: NativeStoredReaderState, defaultTranslationID: String,
                          source: NativeReaderStateWriteSource) throws -> NativeReaderStateWriteSource
    func clear() throws
}

extension NativeReaderStatePersisting {
    func readForWrite() -> NativeReaderStateWriteSource { NativeReaderStateWriteSource(result: load(), version: nil, payload: nil) }
    func save(_ state: NativeStoredReaderState, defaultTranslationID _: String) throws { try save(state) }
    func save(_ state: NativeStoredReaderState, defaultTranslationID: String, source: NativeReaderStateWriteSource) throws {
        guard load() == source.result else { throw NativeReaderStateStorageError.unavailable }
        try save(state, defaultTranslationID: defaultTranslationID)
    }
    func saveAcknowledged(_ state: NativeStoredReaderState, defaultTranslationID: String,
                          source: NativeReaderStateWriteSource) throws -> NativeReaderStateWriteSource {
        try save(state, defaultTranslationID: defaultTranslationID, source: source)
        // Legacy in-memory adapters acknowledge the value, but provide no durable
        // version/owner fence. They cannot authorize a guarded Place or Undo.
        return NativeReaderStateWriteSource(result: .ready(state), version: nil, payload: nil)
    }
}

public struct NativeReaderRevision: Codable, Equatable, Sendable {
    let epoch: UUID
    let change: UUID
}

public struct NativeReaderStateWriteSource: Equatable, Sendable {
    public let result: NativeReaderStateLoadResult
    public let version: NativeReaderRevision?
    let payload: Data?
}

@MainActor
public final class NativeReaderStateStore: NativeReaderStatePersisting {
    private struct Record: Codable {
        let version: NativeReaderRevision
        let payload: String?
    }

    private let file: URL
    private var writeSource: NativeReaderStateWriteSource?

    private init(file: URL) {
        self.file = file
    }

    public static func live() throws -> NativeReaderStateStore {
        let support = try FileManager.default.url(
            for: .applicationSupportDirectory, in: .userDomainMask,
            appropriateFor: nil, create: true
        )
        var directory = support.appending(path: "PatriBibleReaderState", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try directory.setResourceValues(values)
        return NativeReaderStateStore(file: directory.appending(path: "ReaderState.json"))
    }

    public func load() -> NativeReaderStateLoadResult {
        readForWrite().result
    }

    public func readForWrite() -> NativeReaderStateWriteSource {
        let source: NativeReaderStateWriteSource
        do {
            let record = try readRecord()
            if let payload = record.payload {
                guard let state = NativeReaderStateCodec.decode(payload) else {
                    throw NativeReaderStateStorageError.corrupt
                }
                source = .init(result: .ready(state), version: record.version, payload: Data(payload.utf8))
            } else {
                source = .init(result: .missing, version: record.version, payload: nil)
            }
        } catch NativeReaderStateStorageError.corrupt {
            source = .init(result: .rejected(code: "READER_STATE_CORRUPT"), version: nil, payload: nil)
        } catch {
            source = .init(result: .rejected(code: "READER_STATE_UNAVAILABLE"), version: nil, payload: nil)
        }
        writeSource = source.version == nil ? nil : source
        return source
    }

    public func save(_ state: NativeStoredReaderState) throws {
        try save(state, defaultTranslationID: "kjv-1769")
    }

    public func save(_ state: NativeStoredReaderState, defaultTranslationID: String) throws {
        guard let writeSource else { throw NativeReaderStateStorageError.unavailable }
        _ = try saveAcknowledged(state, defaultTranslationID: defaultTranslationID, source: writeSource)
    }

    public func saveAcknowledged(_ state: NativeStoredReaderState, defaultTranslationID _: String,
                                 source: NativeReaderStateWriteSource) throws -> NativeReaderStateWriteSource {
        let record = try readRecord()
        guard record.version == source.version, record.payload.map({ Data($0.utf8) }) == source.payload else {
            throw NativeReaderStateStorageError.unavailable
        }
        let payload = try NativeReaderStateCodec.encode(state)
        let next = Record(version: .init(epoch: record.version.epoch, change: UUID()), payload: payload)
        try write(next)
        let acknowledged = NativeReaderStateWriteSource(result: .ready(state), version: next.version, payload: Data(payload.utf8))
        writeSource = acknowledged
        return acknowledged
    }

    public func clear() throws {
        let empty = Record(version: .init(epoch: UUID(), change: UUID()), payload: nil)
        try write(empty)
        writeSource = .init(result: .missing, version: empty.version, payload: nil)
    }

    private func readRecord() throws -> Record {
        let data: Data
        do {
            data = try Data(contentsOf: file)
        } catch CocoaError.fileReadNoSuchFile {
            let initial = Record(version: .init(epoch: UUID(), change: UUID()), payload: nil)
            try write(initial)
            return initial
        }
        do {
            return try JSONDecoder().decode(Record.self, from: data)
        } catch {
            throw NativeReaderStateStorageError.corrupt
        }
    }

    private func write(_ record: Record) throws {
        try JSONEncoder().encode(record).write(to: file, options: .atomic)
    }
}
