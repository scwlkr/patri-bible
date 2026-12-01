import SwiftUI
import UniformTypeIdentifiers

struct NativeLocalProfileView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var readerStateModel: NativeReaderStateController
    let defaultTranslationID: String
    let availableEditionIDs: Set<String>
    let translationLibrary: NativeTranslationLibrary?
    let optionalTranslationIDs: Set<String>
    let onReplace: () -> Void
    let onOpenReference: (NativeReaderResume) async -> String?

    @State private var isImporting = false
    @State private var isExporting = false
    @State private var confirmsReplace = false
    @State private var incoming: NativeLocalProfileDocument?
    @State private var preparedGeneration: UInt64 = 0
    @State private var mode = NativeProfileImportMode.merge
    @State private var exportDocument = NativeProfileFileDocument(data: Data())
    @State private var pendingBackup: NativeProfileExport?
    @State private var backup: NativeProfileExport?
    @State private var message: String?
    @State private var errorMessage: String?
    @State private var discoveredEditionIDs: Set<String> = []

    private var appearance: NativeReaderAppearance {
        NativeReaderAppearance(preference: readerStateModel.snapshot.presentation.appearance)
    }

    private var retainedProfile: NativeLocalProfile {
        readerStateModel.snapshot.profile ?? .defaults
    }

    private var currentEditionIDs: [String] {
        Array(Set(retainedProfile.referencedEditionIDs + [readerStateModel.snapshot.resume?.translationID].compactMap { $0 })).sorted()
    }

    private var referencedEditionIDs: [String] {
        Array(Set(currentEditionIDs + (incoming?.referencedEditionIDs ?? []))).sorted()
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    NativeProfileHeading(title: "Local profile", subtitle: "Your library on this device.", appearance: appearance)
                }
                NativeProfileSection("On this device", appearance: appearance) {
                    NativeProfileHighlightSummary(profile: retainedProfile, appearance: appearance)
                    NativeProfileCounts(profile: retainedProfile)
                    NativeProfileStorageStatus(code: readerStateModel.storageCode, available: readerStateModel.canLoad,
                                               identifier: "local-profile-storage")
                    Text("Removing the app or erasing local data removes this profile. Keep an exported copy somewhere safe. Files include personal references and settings, without Scripture text.")
                        .font(.footnote)
                        .foregroundStyle(appearance.secondary)
                        .accessibilityIdentifier("local-profile-limits")
                }
                NativeProfileSection("Highlights", appearance: appearance) {
                    NavigationLink {
                        NativeHighlightsView(readerStateModel: readerStateModel,
                                             availableEditionIDs: availableEditionIDs.union(discoveredEditionIDs),
                                             onOpenReference: onOpenReference)
                    } label: {
                        NativeProfileDestinationLabel(title: "Highlights by color", systemImage: "highlighter", appearance: appearance)
                    }
                    .accessibilityIdentifier("local-profile-highlights")
                }
                NativeProfileSection("Saved passages", appearance: appearance) {
                    NavigationLink {
                        NativeSavedFoldersView(readerStateModel: readerStateModel, defaultTranslationID: defaultTranslationID,
                                               availableEditionIDs: availableEditionIDs.union(discoveredEditionIDs),
                                               onOpenReference: onOpenReference)
                    } label: {
                        NativeProfileDestinationLabel(title: "Saved folders", systemImage: "folder",
                            detail: "\(retainedProfile.saves.count) saved passages · \(retainedProfile.folders.count) folders", appearance: appearance)
                    }
                    .accessibilityIdentifier("local-profile-saved-folders")
                }
                NativeProfileSection("Transfer", appearance: appearance) {
                    Button(action: exportProfile) {
                        NativeProfileDestinationLabel(title: "Export profile", systemImage: "square.and.arrow.up",
                            detail: "Keep a copy somewhere safe", appearance: appearance)
                    }
                        .accessibilityIdentifier("local-profile-export")
                    Button { isImporting = true } label: {
                        NativeProfileDestinationLabel(title: "Import profile", systemImage: "square.and.arrow.down",
                            detail: "Review a file before making changes", appearance: appearance)
                    }
                        .accessibilityIdentifier("local-profile-import")
                }
                if let incoming {
                    NativeProfileSection("Ready to import", appearance: appearance) {
                        NativeProfileCounts(profile: incoming.profile)
                        Button(backup == nil ? "Export backup to enable Replace" : "Export fresh backup",
                               action: exportBackup)
                        if backup != nil {
                            Text("Backup exported. Keep it safe before replacing.")
                                .font(.footnote)
                        }
                        Picker("Import behavior", selection: $mode) {
                            Text("Merge").tag(NativeProfileImportMode.merge)
                            if backup != nil { Text("Replace").tag(NativeProfileImportMode.replace) }
                        }
                        .accessibilityIdentifier("local-profile-import-mode")
                        Text(mode == .merge
                             ? "Merge keeps your current position, settings and highlight colors, combines saved folders, and preserves occupied reading places. Repeating an import adds no duplicates."
                             : "Replace removes your current profile, reading places, position and settings, then restores this file. Export a current backup first, then confirm Replace.")
                            .font(.footnote)
                            .foregroundStyle(appearance.secondary)
                        NativeProfileEditionNotice(editionIDs: incoming.referencedEditionIDs,
                                                   availableEditionIDs: availableEditionIDs.union(discoveredEditionIDs),
                                                   secondary: appearance.secondary)
                        Button(mode == .merge ? "Merge profile" : "Replace profile", action: requestImport)
                            .disabled(mode == .replace && backup == nil)
                            .accessibilityIdentifier("local-profile-apply-import")
                        Button("Cancel import", role: .cancel, action: cancelImport)
                    }
                }
                NativeProfileEditionNotice(
                    editionIDs: currentEditionIDs,
                    availableEditionIDs: availableEditionIDs.union(discoveredEditionIDs),
                    secondary: appearance.secondary
                )
                if let message { Section { Text(message).accessibilityIdentifier("local-profile-result") } }
                if let errorMessage { Section { Text(errorMessage).accessibilityIdentifier("local-profile-error") } }
            }
            .nativeLibraryListAppearance(appearance)
            .nativeReaderNavigationSurface(appearance: appearance)
            .navigationTitle("Local profile")
            .nativeReaderInlineTitle()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .task(id: referencedEditionIDs) { await inspectAvailableEditions() }
            .fileImporter(isPresented: $isImporting, allowedContentTypes: [.json], onCompletion: readImport)
            .fileExporter(isPresented: $isExporting, document: exportDocument, contentType: .json,
                          defaultFilename: pendingBackup == nil ? "patribible-profile" : "patribible-profile-backup",
                          onCompletion: finishExport)
            .alert("Replace local profile?", isPresented: $confirmsReplace) {
                Button("Replace", role: .destructive) { applyImport() }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Your current profile, reading places, position and settings will be replaced by the imported file. Your exported backup can restore them.")
            }
        }
    }

    private func inspectAvailableEditions() async {
        guard let translationLibrary else { return }
        for id in referencedEditionIDs where optionalTranslationIDs.contains(id) && !availableEditionIDs.contains(id) {
            if (try? await translationLibrary.installedTranslation(id: id)) != nil {
                discoveredEditionIDs.insert(id)
            }
        }
    }

    private func readImport(_ result: Result<URL, any Error>) {
        message = nil
        errorMessage = nil
        cancelImport()
        do {
            let url = try result.get()
            let accessed = url.startAccessingSecurityScopedResource()
            defer { if accessed { url.stopAccessingSecurityScopedResource() } }
            let handle = try FileHandle(forReadingFrom: url)
            defer { try? handle.close() }
            let data = try handle.read(upToCount: NativeLocalProfileDocument.maximumBytes + 1) ?? Data()
            incoming = try NativeLocalProfileDocument.parse(data)
            preparedGeneration = readerStateModel.profileGeneration
        } catch { reportTransferError(error) }
    }

    private func exportProfile() { prepareExport(isBackup: false) }
    private func exportBackup() { prepareExport(isBackup: true) }

    private func prepareExport(isBackup: Bool) {
        message = nil
        errorMessage = nil
        do {
            let export = try readerStateModel.prepareProfileExport(defaultTranslationID: defaultTranslationID)
            exportDocument = NativeProfileFileDocument(data: export.data)
            pendingBackup = isBackup ? export : nil
            isExporting = true
        } catch { errorMessage = error.localizedDescription }
    }

    private func finishExport(_ result: Result<URL, any Error>) {
        defer { pendingBackup = nil }
        switch result {
        case .success:
            if let pendingBackup { backup = pendingBackup }
            message = pendingBackup == nil ? "Profile exported." : "Backup exported."
        case let .failure(error): reportTransferError(error)
        }
    }

    private func requestImport() {
        if mode == .replace { confirmsReplace = true }
        else { applyImport() }
    }

    private func applyImport() {
        guard let incoming else { return }
        errorMessage = nil
        message = nil
        do {
            try readerStateModel.importProfile(incoming, mode: mode,
                                               defaultTranslationID: defaultTranslationID,
                                               expectedGeneration: preparedGeneration, backup: backup)
            message = "Profile imported and saved on this device."
            if mode == .replace { onReplace() }
            cancelImport()
        } catch { errorMessage = error.localizedDescription }
    }

    private func cancelImport() {
        incoming = nil
        mode = .merge
        backup = nil
    }

    private func reportTransferError(_ error: any Error) {
        let cocoaError = error as NSError
        if cocoaError.domain != NSCocoaErrorDomain || cocoaError.code != NSUserCancelledError {
            errorMessage = error.localizedDescription
        }
    }
}

struct NativeProfileCounts: View {
    let profile: NativeLocalProfile

    var body: some View {
        Text([count(profile.highlights.count, "highlight"), count(profile.saves.count, "saved passage"),
              count(profile.folders.count, "folder"), count(profile.readingPlaces.count, "reading place")].joined(separator: " · "))
            .font(.subheadline)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func count(_ value: Int, _ label: String) -> String {
        "\(value) \(label)\(value == 1 ? "" : "s")"
    }
}

private struct NativeProfileEditionNotice: View {
    let editionIDs: [String]
    let availableEditionIDs: Set<String>
    let secondary: Color

    var body: some View {
        let missing = editionIDs.filter { !availableEditionIDs.contains($0) }
        if !missing.isEmpty {
            Text("References are kept for unavailable editions: \(missing.joined(separator: ", ")). They need those exact editions to open; verses are never mapped to another edition.")
                .font(.footnote)
                .foregroundStyle(secondary)
                .accessibilityIdentifier("local-profile-missing-editions")
        }
    }
}

private struct NativeProfileFileDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data

    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}
