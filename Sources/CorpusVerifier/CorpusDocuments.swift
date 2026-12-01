import Foundation

struct CorpusSearchIndex: Decodable, Sendable {
    let schemaVersion: String
    let corpusVersion: String
    let corpusDigest: String
    let postings: [String: [String]]
}

struct CorpusDocument: Decodable, Sendable {
    let schemaVersion: String
    let corpusVersion: String
    let sourceSnapshotDigest: String
    let translation: CorpusTranslation
    let canon: CorpusCanon
    let books: [CorpusBook]
}

struct CorpusCanon: Decodable, Sendable {
    let id: String
    let bookIDs: [String]
    private enum CodingKeys: String, CodingKey {
        case id
        case bookIDs = "bookIds"
    }
}

struct CorpusTranslation: Decodable, Sendable {
    let id: String
    let name: String
    let edition: String
    let rightsNotice: String
    let requiredNotice: String
    let officialSource: String
    let sourceDate: String
}

struct CorpusBook: Decodable, Sendable {
    let id: String
    let name: String
    let chapters: [CorpusChapter]
}

struct CorpusChapter: Decodable, Sendable {
    let number: Int
    let verses: [CorpusVerse]
}

struct CorpusVerse: Decodable, Sendable {
    let number: Int
    let text: String
    let presentation: ScriptureVersePresentation?
}
