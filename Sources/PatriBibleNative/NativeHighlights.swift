import Foundation

enum NativeHighlightError: Error, LocalizedError {
    case invalidSelection, profileLimit

    var errorDescription: String? {
        switch self {
        case .invalidSelection: "Choose one or more verses to highlight. Nothing was changed."
        case .profileLimit: "This highlight would exceed the local profile limit. Export a backup and remove some highlights before adding more. Nothing was changed."
        }
    }
}

extension NativeLocalProfile {
    func settingHighlights(
        references: [NativeReaderResume], color: NativeProfileHighlight.Color?
    ) throws -> Self {
        guard isValid, !references.isEmpty,
              references.allSatisfy({ $0.target.verse != nil && $0.target.endVerse == nil }) else {
            throw NativeHighlightError.invalidSelection
        }
        var result = self
        let selected = Set(references.map(\.profileKey))
        if let color {
            var indices = Dictionary(uniqueKeysWithValues: highlights.enumerated().map {
                ($0.element.reference.profileKey, $0.offset)
            })
            for reference in references {
                if let index = indices[reference.profileKey] {
                    result.highlights[index].color = color
                } else {
                    indices[reference.profileKey] = result.highlights.count
                    result.highlights.append(NativeProfileHighlight(reference: reference, color: color))
                }
            }
        } else {
            result.highlights.removeAll { selected.contains($0.reference.profileKey) }
        }
        guard result.isValid else { throw NativeHighlightError.profileLimit }
        return result
    }

    func highlightColors(translationID: String, bookID: String, chapter: Int) -> [Int: NativeProfileHighlight.Color] {
        var colors: [Int: NativeProfileHighlight.Color] = [:]
        for highlight in highlights {
            let reference = highlight.reference
            if reference.translationID == translationID,
               reference.target.bookID == bookID, reference.target.chapter == chapter,
               let verse = reference.target.verse {
                colors[verse] = highlight.color
            }
        }
        return colors
    }
}

struct NativeHighlightGroup: Identifiable, Equatable {
    let color: NativeProfileHighlight.Color
    let reference: NativeReaderResume

    var id: String { "\(color.rawValue)|\(reference.profileKey)" }
    var label: String {
        let target = reference.target
        let verses = target.endVerse.map { "\(target.verse ?? 1)–\($0)" } ?? String(target.verse ?? 1)
        return "\(target.bookID) \(target.chapter):\(verses)"
    }

    static func make(from highlights: [NativeProfileHighlight]) -> [Self] {
        let sorted = highlights.sorted { left, right in
            let lhs = left.reference, rhs = right.reference
            if left.color != right.color { return colorIndex(left.color) < colorIndex(right.color) }
            if lhs.translationID != rhs.translationID { return lhs.translationID < rhs.translationID }
            if lhs.target.bookID != rhs.target.bookID { return lhs.target.bookID < rhs.target.bookID }
            if lhs.target.chapter != rhs.target.chapter { return lhs.target.chapter < rhs.target.chapter }
            return (lhs.target.verse ?? 0) < (rhs.target.verse ?? 0)
        }
        var result: [Self] = []
        for highlight in sorted {
            let ref = highlight.reference
            guard let verse = ref.target.verse else { continue }
            if let last = result.last, last.color == highlight.color,
               last.reference.translationID == ref.translationID,
               last.reference.target.bookID == ref.target.bookID,
               last.reference.target.chapter == ref.target.chapter,
               let previousVerse = last.reference.target.endVerse ?? last.reference.target.verse,
               verse == previousVerse + 1,
               let target = NativeStoredPassageTarget(bookID: ref.target.bookID, chapter: ref.target.chapter,
                                                     verse: last.reference.target.verse, endVerse: verse),
               let range = NativeReaderResume(translationID: ref.translationID, target: target) {
                result[result.count - 1] = Self(color: highlight.color, reference: range)
            } else {
                result.append(Self(color: highlight.color, reference: ref))
            }
        }
        return result
    }

    private static func colorIndex(_ color: NativeProfileHighlight.Color) -> Int {
        NativeProfileHighlight.Color.allCases.firstIndex(of: color) ?? 0
    }
}
