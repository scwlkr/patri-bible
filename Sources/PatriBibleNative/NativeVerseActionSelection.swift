import CorpusVerifier
import Foundation

/// An immutable action snapshot; gaps and verified display order stay intact.
struct NativeVerseActionSelection {
    let passage: VerifiedPassage
    let verses: [ScriptureVerse]
    let references: [NativeReaderResume]

    init?(passage: VerifiedPassage, numbers: Set<Int>) {
        let verses = passage.verses.filter { numbers.contains($0.number) }
        let references = verses.compactMap { verse -> NativeReaderResume? in
            guard let target = NativeStoredPassageTarget(bookID: passage.target.bookID,
                chapter: passage.target.chapter, verse: verse.number) else { return nil }
            return NativeReaderResume(translationID: passage.translation.id, target: target)
        }
        guard !verses.isEmpty, Set(verses.map(\.number)) == numbers,
              references.count == verses.count else { return nil }
        self.passage = passage
        self.verses = verses
        self.references = references
    }

    var reference: String {
        var groups: [[Int]] = []
        for verse in verses {
            if let last = groups.last?.last, last + 1 == verse.number {
                groups[groups.count - 1].append(verse.number)
            } else { groups.append([verse.number]) }
        }
        let numbers = groups.map { group in
            group.count == 1 ? String(group[0]) : "\(group[0])–\(group[group.count - 1])"
        }.joined(separator: ", ")
        return "\(passage.bookName) \(passage.target.chapter):\(numbers)"
    }

    var translationLabel: String { "\(passage.translation.name) · \(passage.translation.edition)" }
    var text: String {
        verses.count == 1 ? verses[0].text
            : verses.map { "\($0.number) \($0.text)" }.joined(separator: "\n")
    }
    var shareText: String { "\(text)\n— \(reference) (\(translationLabel))" }
}

struct NativeVerseActionRequest: Identifiable {
    enum Kind { case expanded, highlight, folders }
    let id = UUID()
    let kind: Kind
    let selection: NativeVerseActionSelection
}
