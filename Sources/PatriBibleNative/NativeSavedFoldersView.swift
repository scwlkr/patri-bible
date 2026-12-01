import SwiftUI

struct NativeSavedFoldersView: View {
    @ObservedObject var readerStateModel: NativeReaderStateController
    let defaultTranslationID: String
    let availableEditionIDs: Set<String>
    let onOpenReference: (NativeReaderResume) async -> String?
    @State private var editorRequest: NativeFolderEditorRequest?

    private var profile: NativeLocalProfile { readerStateModel.snapshot.profile ?? .defaults }
    private var appearance: NativeReaderAppearance {
        NativeReaderAppearance(preference: readerStateModel.snapshot.presentation.appearance)
    }

    var body: some View {
        let counts = profile.saves.reduce(into: [String: Int]()) { counts, save in
            for id in save.folderIDs { counts[id, default: 0] += 1 }
        }
        List {
            Section {
                ForEach(profile.folders, id: \.id) { folder in
                    NavigationLink {
                        NativeSavedFolderDetailView(folderID: folder.id, readerStateModel: readerStateModel,
                                                    defaultTranslationID: defaultTranslationID,
                                                    availableEditionIDs: availableEditionIDs,
                                                    onOpenReference: onOpenReference)
                    } label: {
                        HStack(spacing: NativeSavedFolderStyle.rowGap) {
                            Label(folder.name, systemImage: "folder")
                            Spacer()
                            Text("\(counts[folder.id, default: 0])").foregroundStyle(appearance.secondary)
                        }
                        .frame(minHeight: NativeCompactStyle.touchTarget)
                    }
                    .accessibilityLabel("\(folder.name), \(counts[folder.id, default: 0]) saved passages")
                    .accessibilityIdentifier("saved-folder-open-\(folder.id)")
                }
            }
        }
        .nativeProfileListAppearance(appearance)
        .navigationTitle("Saved folders")
        .nativeReaderInlineTitle()
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Create folder", systemImage: "folder.badge.plus") {
                    editorRequest = NativeFolderEditorRequest(folder: nil)
                }
                .accessibilityIdentifier("profile-create-folder")
            }
        }
        .sheet(item: $editorRequest) { request in
            NativeFolderNameEditor(request: request, appearance: appearance) { name in
                _ = try readerStateModel.createSavedFolder(name: name, defaultTranslationID: defaultTranslationID)
            }
            .nativeReaderSheetPresentation()
        }
    }
}

private struct NativeSavedSelection: Identifiable {
    let reference: NativeReaderResume
    var id: String { reference.profileKey }
}

private struct NativeSavedFolderDetailView: View {
    @Environment(\.dismiss) private var dismiss
    let folderID: String
    @ObservedObject var readerStateModel: NativeReaderStateController
    let defaultTranslationID: String
    let availableEditionIDs: Set<String>
    let onOpenReference: (NativeReaderResume) async -> String?
    @State private var editorRequest: NativeFolderEditorRequest?
    @State private var selectedSave: NativeSavedSelection?
    @State private var confirmsDelete = false
    @State private var openingKey: String?
    @State private var errorMessage: String?

    private var profile: NativeLocalProfile { readerStateModel.snapshot.profile ?? .defaults }
    private var folder: NativeProfileFolder? { profile.folders.first { $0.id == folderID } }
    private var saves: [NativeProfileSave] { profile.saves.filter { $0.folderIDs.contains(folderID) } }
    private var appearance: NativeReaderAppearance {
        NativeReaderAppearance(preference: readerStateModel.snapshot.presentation.appearance)
    }

    var body: some View {
        List {
            if folder == nil {
                Text("This folder is unavailable. Your current profile remains on this device.")
            } else {
                Section("Saved passages") {
                    if saves.isEmpty {
                        Text("No saved passages.")
                            .accessibilityIdentifier("saved-folder-empty")
                    }
                    ForEach(saves, id: \.reference.profileKey) { save in
                        NativeSavedPassageRow(save: save, folderID: folderID,
                                              folderName: folder?.name ?? "Folder",
                                              availableEditionIDs: availableEditionIDs, appearance: appearance,
                                              isOpening: openingKey == save.reference.profileKey,
                                              isDisabled: openingKey != nil,
                                              onOpen: { open(save.reference) },
                                              onChooseFolders: { selectedSave = NativeSavedSelection(reference: save.reference) },
                                              onRemove: { remove(save.reference) })
                    }
                }
            }
            if let errorMessage { Section { Text(errorMessage).accessibilityIdentifier("saved-folder-error") } }
        }
        .nativeProfileListAppearance(appearance)
        .navigationTitle(folder?.name ?? "Folder")
        .nativeReaderInlineTitle()
        .toolbar {
            if let folder, folderID != NativeProfileFolder.saved.id {
                ToolbarItem(placement: .primaryAction) {
                    Menu("Folder actions", systemImage: "ellipsis") {
                        Button("Rename folder", systemImage: "pencil") { editorRequest = NativeFolderEditorRequest(folder: folder) }
                            .accessibilityIdentifier("rename-saved-folder")
                        Button("Delete folder", systemImage: "trash", role: .destructive) { confirmsDelete = true }
                            .accessibilityIdentifier("delete-saved-folder")
                    }
                    .accessibilityIdentifier("saved-folder-actions")
                }
            }
        }
        .sheet(item: $editorRequest) { request in
            NativeFolderNameEditor(request: request, appearance: appearance) { name in
                try readerStateModel.renameSavedFolder(id: folderID, name: name, defaultTranslationID: defaultTranslationID)
            }
            .nativeReaderSheetPresentation()
        }
        .sheet(item: $selectedSave) { selection in
            NativeSaveFoldersView(references: [selection.reference], readerStateModel: readerStateModel,
                                  defaultTranslationID: defaultTranslationID)
                .nativeReaderSheetPresentation()
        }
        .alert("Delete folder?", isPresented: $confirmsDelete) {
            Button("Delete folder", role: .destructive, action: deleteFolder)
                .accessibilityIdentifier("confirm-delete-saved-folder")
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Passages saved only in this folder move to Saved verses. Passages in other folders lose only this folder membership. Highlights and reading places are kept.")
        }
    }

    private func open(_ reference: NativeReaderResume) {
        openingKey = reference.profileKey
        errorMessage = nil
        Task {
            errorMessage = await onOpenReference(reference)
            openingKey = nil
        }
    }

    private func remove(_ reference: NativeReaderResume) {
        do {
            try readerStateModel.setSaveMembership(references: [reference], folderID: folderID, included: false,
                                                   defaultTranslationID: defaultTranslationID)
            errorMessage = nil
        } catch { errorMessage = error.localizedDescription }
    }

    private func deleteFolder() {
        do {
            try readerStateModel.deleteSavedFolder(id: folderID, defaultTranslationID: defaultTranslationID)
            dismiss()
        } catch { errorMessage = error.localizedDescription }
    }
}

private struct NativeSavedPassageRow: View {
    let save: NativeProfileSave
    let folderID: String
    let folderName: String
    let availableEditionIDs: Set<String>
    let appearance: NativeReaderAppearance
    let isOpening: Bool
    let isDisabled: Bool
    let onOpen: () -> Void
    let onChooseFolders: () -> Void
    let onRemove: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: NativeSavedFolderStyle.labelGap) {
            Button(action: onOpen) {
                HStack(spacing: NativeSavedFolderStyle.rowGap) {
                    NativeSavedPassageLabel(reference: save.reference, availableEditionIDs: availableEditionIDs, appearance: appearance)
                    Spacer()
                    if isOpening { ProgressView().accessibilityLabel("Opening saved passage") }
                    else { Image(systemName: "chevron.right").font(.caption).foregroundStyle(appearance.secondary) }
                }
                .frame(minHeight: NativeCompactStyle.touchTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(isDisabled)
            .accessibilityLabel("Open saved passage \(save.reference.profileReferenceLabel), \(save.reference.translationID)")
            .accessibilityValue(availableEditionIDs.contains(save.reference.translationID)
                                ? "Exact edition available" : "Exact edition unavailable; saved passage kept")
            .accessibilityIdentifier("saved-passage-open-\(folderID)|\(save.reference.profileKey)")
            HStack {
                Button("Folders", systemImage: "folder", action: onChooseFolders)
                    .accessibilityLabel("Choose folders for \(save.reference.profileReferenceLabel)")
                    .accessibilityIdentifier("saved-passage-folders-\(save.reference.profileKey)")
                Spacer()
                Button("Remove", systemImage: "minus.circle", role: .destructive, action: onRemove)
                    .accessibilityLabel("Remove \(save.reference.profileReferenceLabel) from \(folderName) only")
                    .accessibilityIdentifier("saved-passage-remove-\(folderID)|\(save.reference.profileKey)")
            }
            .buttonStyle(.borderless)
            .frame(minHeight: NativeCompactStyle.touchTarget)
            .disabled(isDisabled)
        }
    }
}
