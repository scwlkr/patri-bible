import CorpusVerifier
import SwiftUI

struct NativeSaveFoldersView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var readerStateModel: NativeReaderStateController
    let defaultTranslationID: String
    private let passage: VerifiedPassage?
    private let fixedReferences: [NativeReaderResume]
    @State private var startVerse: Int
    @State private var endVerse: Int
    @State private var editorRequest: NativeFolderEditorRequest?
    @State private var errorMessage: String?
    @State private var message: String?

    init(passage: VerifiedPassage, verseNumber: Int, readerStateModel: NativeReaderStateController) {
        self.passage = passage
        fixedReferences = []
        self.readerStateModel = readerStateModel
        defaultTranslationID = passage.translation.id
        _startVerse = State(initialValue: verseNumber)
        _endVerse = State(initialValue: verseNumber)
    }

    init(references: [NativeReaderResume], readerStateModel: NativeReaderStateController, defaultTranslationID: String) {
        passage = nil
        fixedReferences = references
        self.readerStateModel = readerStateModel
        self.defaultTranslationID = defaultTranslationID
        _startVerse = State(initialValue: 1)
        _endVerse = State(initialValue: 1)
    }

    private var appearance: NativeReaderAppearance {
        NativeReaderAppearance(preference: readerStateModel.snapshot.presentation.appearance)
    }
    private var profile: NativeLocalProfile { readerStateModel.snapshot.profile ?? .defaults }
    private var references: [NativeReaderResume] {
        guard let passage else { return fixedReferences }
        return NativeVerseRangeSelection.references(in: passage, start: startVerse, end: endVerse)
    }

    var body: some View {
        NavigationStack {
            List {
                Section("Selected passages") {
                    if let passage {
                        NativeVerseRangePicker(passage: passage, appearance: appearance, identifierPrefix: "save",
                                               startVerse: $startVerse, endVerse: $endVerse)
                        Text("\(references.count) selected displayed verses · \(passage.translation.id)")
                            .accessibilityIdentifier("save-selection")
                    } else {
                        ForEach(references, id: \.profileKey) { reference in
                            Text("\(reference.profileReferenceLabel) · \(reference.translationID)")
                        }
                    }
                }
                Section("Folders") {
                    NativeSavedMembershipRows(profile: profile, references: references, appearance: appearance,
                                              onChange: changeMembership)
                    Button("Create folder", systemImage: "folder.badge.plus") {
                        editorRequest = NativeFolderEditorRequest(folder: nil)
                    }
                    .accessibilityIdentifier("save-create-folder")
                }
                if let message { Section { Text(message).accessibilityIdentifier("save-folders-result") } }
                if let errorMessage { Section { Text(errorMessage).accessibilityIdentifier("save-folders-error") } }
            }
            .nativeProfileListAppearance(appearance)
            .navigationTitle("Save to folders")
            .nativeReaderInlineTitle()
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .sheet(item: $editorRequest) { request in
                NativeFolderNameEditor(request: request, appearance: appearance) { name in
                    _ = try readerStateModel.createSavedFolder(name: name, references: references,
                                                               defaultTranslationID: defaultTranslationID)
                    message = "Folder created and selected passages saved on this device."
                    errorMessage = nil
                }
                .nativeReaderSheetPresentation()
            }
            .onChange(of: startVerse) { _, _ in clearMessages() }
            .onChange(of: endVerse) { _, _ in clearMessages() }
        }
    }

    private func changeMembership(_ folderID: String, _ included: Bool) {
        clearMessages()
        do {
            try readerStateModel.setSaveMembership(references: references, folderID: folderID, included: included,
                                                   defaultTranslationID: defaultTranslationID)
            message = included ? "Selected passages saved to this folder on this device."
                : "Selected passages removed from this folder only and saved on this device."
        } catch { errorMessage = error.localizedDescription }
    }

    private func clearMessages() { message = nil; errorMessage = nil }
}
