import CorpusVerifier
import SwiftUI

enum NativeVerseRangeSelection {
    static func references(in passage: VerifiedPassage, start: Int, end: Int) -> [NativeReaderResume] {
        references(verseNumbers: passage.verses.map(\.number), translationID: passage.translation.id,
                   bookID: passage.target.bookID, chapter: passage.target.chapter, start: start, end: end)
    }

    static func references(verseNumbers: [Int], translationID: String, bookID: String, chapter: Int,
                           start: Int, end: Int) -> [NativeReaderResume] {
        let bounds = min(start, end)...max(start, end)
        return verseNumbers.filter { bounds.contains($0) }.compactMap { verse in
            guard let target = NativeStoredPassageTarget(bookID: bookID, chapter: chapter, verse: verse) else { return nil }
            return NativeReaderResume(translationID: translationID, target: target)
        }
    }
}

struct NativeVerseRangePicker: View {
    let passage: VerifiedPassage
    let appearance: NativeReaderAppearance
    let identifierPrefix: String
    @Binding var startVerse: Int
    @Binding var endVerse: Int

    var body: some View {
        Group {
            if passage.verses.count > 1 {
                VStack(spacing: 0) {
                    versePicker("From verse", suffix: "start-verse", selection: $startVerse)
                    versePicker("Through verse", suffix: "end-verse", selection: $endVerse)
                }
            } else {
                Text("Use View Chapter to select a range.")
                    .font(.footnote)
                    .foregroundStyle(appearance.secondary)
            }
        }
        .onChange(of: startVerse) { _, value in if endVerse < value { endVerse = value } }
        .onChange(of: endVerse) { _, value in if startVerse > value { startVerse = value } }
    }

    private func versePicker(_ title: String, suffix: String, selection: Binding<Int>) -> some View {
        Picker(title, selection: selection) {
            ForEach(passage.verses, id: \.number) { Text("\($0.number)").tag($0.number) }
        }
        .pickerStyle(.menu)
        .frame(minHeight: NativeCompactStyle.touchTarget)
        .accessibilityIdentifier("\(identifierPrefix)-\(suffix)")
    }
}
