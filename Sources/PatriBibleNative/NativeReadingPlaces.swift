import Foundation

enum NativeReadingPlaceSlot: Int, CaseIterable, Identifiable, Sendable {
    case blue = 1, purple = 2, green = 3
    var id: Int { rawValue }
    var color: NativeProfileHighlight.Color {
        switch self { case .blue: .blue; case .purple: .purple; case .green: .green }
    }
    var name: String { "Place \(rawValue) · \(color.rawValue.capitalized)" }
}

enum NativeReadingPlaceError: Error, LocalizedError {
    case invalidSlot, invalidChapter, slotChanged
    var errorDescription: String? {
        switch self {
        case .invalidSlot: "Choose a reading-place slot from 1 to 3. Nothing was changed."
        case .invalidChapter: "Choose a whole chapter for this bookmark. Nothing was changed."
        case .slotChanged: "This slot changed. Choose the place to replace or remove again. Nothing was changed."
        }
    }
}

struct NativeReadingPlaceChange {
    let slot: Int
    let before: NativeReaderResume?
    let after: NativeReaderResume?
    let source: NativeReaderStateWriteSource
}

struct NativeReadingPlaceUndo: Equatable {
    let id = UUID()
    let slot: Int
    let before: NativeReaderResume
    let after: NativeReaderResume?
    var expectedSource: NativeReaderStateWriteSource

    var message: String { "Place \(slot) \(after == nil ? "removed" : "moved")" }
}

extension NativeLocalProfile {
    func settingReadingPlace(slot: Int, reference: NativeReaderResume,
                             replacing: NativeReaderResume? = nil) throws -> Self {
        guard isValid, NativeReadingPlaceSlot(rawValue: slot) != nil else { throw NativeReadingPlaceError.invalidSlot }
        let current = readingPlaces.first { $0.slot == slot }
        guard current?.reference == replacing else { throw NativeReadingPlaceError.slotChanged }
        var next = self
        next.readingPlaces.removeAll { $0.slot == slot }
        next.readingPlaces.append(NativeProfileReadingPlace(slot: slot, reference: reference))
        next.readingPlaces.sort { $0.slot < $1.slot }
        guard next.isValid else { throw NativeLocalProfileError.invalid }
        return next
    }

    func removingReadingPlace(slot: Int, reference: NativeReaderResume) throws -> Self {
        guard readingPlaces.first(where: { $0.slot == slot })?.reference == reference else {
            throw NativeReadingPlaceError.slotChanged
        }
        var next = self
        next.readingPlaces.removeAll { $0.slot == slot }
        return next
    }
}

extension NativeReaderResume {
    func hasSameChapter(as other: NativeReaderResume) -> Bool {
        translationID == other.translationID && target.bookID == other.target.bookID
            && target.chapter == other.target.chapter
    }

    var readingPlaceLabel: String {
        let suffix = target.verse.map { ":\($0)" } ?? ""
        let range = target.endVerse.map { "–\($0)" } ?? ""
        return "\(target.bookID) \(target.chapter)\(suffix)\(range) · \(translationID)"
    }

    func readingPlaceLabel(bookName: String?) -> String {
        let suffix = target.verse.map { ":\($0)" } ?? ""
        let range = target.endVerse.map { "–\($0)" } ?? ""
        let shortName = NativeCompactStyle.translationName(translationID)
        return "\(bookName ?? target.bookID) \(target.chapter)\(suffix)\(range) · \(shortName == "Edition" ? translationID : shortName)"
    }
}
