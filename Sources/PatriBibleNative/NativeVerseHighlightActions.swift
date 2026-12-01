import CorpusVerifier
import SwiftUI

struct NativeVerseHighlightActions: View {
    let references: [NativeReaderResume]
    let selectionLabel: String
    let defaultTranslationID: String
    @ObservedObject var readerStateModel: NativeReaderStateController
    let appearance: NativeReaderAppearance
    @State private var message: String?
    @State private var errorMessage: String?

    private var colors: [NativeProfileHighlight.Color?] {
        let byKey = Dictionary(uniqueKeysWithValues: (readerStateModel.snapshot.profile?.highlights ?? []).map {
            ($0.reference.profileKey, $0.color)
        })
        return references.map { byKey[$0.profileKey] }
    }

    private var selectedColor: NativeProfileHighlight.Color? {
        guard let first = colors.first, colors.allSatisfy({ $0 == first }) else { return nil }
        return first
    }

    var body: some View {
        VStack(alignment: .leading, spacing: NativeHighlightStyle.sectionGap) {
            Text("Highlight")
                .font(NativeHighlightStyle.titleFont)
                .accessibilityHeading(.h2)
            Text(selectionDescription)
                .font(.footnote)
                .foregroundStyle(appearance.secondary)
                .accessibilityIdentifier("highlight-selection")
            NativeHighlightColorsView(appearance: appearance, selectedColor: selectedColor) { changeColor($0) }
            Button("Remove highlight", systemImage: "highlighter", role: .destructive) { changeColor(nil) }
                .frame(minHeight: NativeCompactStyle.touchTarget)
                .disabled(!colors.contains { $0 != nil })
                .accessibilityIdentifier("highlight-remove")
            if let message { Text(message).font(.footnote).accessibilityIdentifier("highlight-result") }
            if let errorMessage { Text(errorMessage).font(.footnote).accessibilityIdentifier("highlight-error") }
        }
    }

    private var selectionDescription: String {
        let status = selectedColor.map { "\($0.name) highlight" }
            ?? (colors.allSatisfy { $0 == nil } ? "No highlight" : "Mixed highlights")
        return "\(selectionLabel) · \(status)"
    }

    private func changeColor(_ color: NativeProfileHighlight.Color?) {
        clearMessage()
        do {
            try readerStateModel.setHighlights(references: references, color: color,
                                               defaultTranslationID: defaultTranslationID)
            message = color.map { "\($0.name) highlight saved on this device." } ?? "Highlight removed and saved on this device."
        } catch { errorMessage = error.localizedDescription }
    }

    private func clearMessage() { message = nil; errorMessage = nil }
}
