import CorpusVerifier
import SwiftUI

private enum NativeYouSettingsSheet: String, Identifiable {
    case presentation, profile
    var id: String { rawValue }
}

struct NativeYouView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var readerStateModel: NativeReaderStateController
    let passage: VerifiedPassage?
    let defaultTranslationID: String
    let availableEditionIDs: Set<String>
    let translationLibrary: NativeTranslationLibrary?
    let optionalTranslationIDs: Set<String>
    let onReplace: () -> Void
    let onOpenReference: (NativeReaderResume) async -> String?
    @State private var settingsSheet: NativeYouSettingsSheet?
    @State private var discoveredEditionIDs: Set<String> = []

    private var profile: NativeLocalProfile { readerStateModel.snapshot.profile ?? .defaults }
    private var appearance: NativeReaderAppearance {
        NativeReaderAppearance(preference: readerStateModel.snapshot.presentation.appearance)
    }
    private var referencedEditionIDs: [String] {
        var ids = profile.referencedEditionIDs
        if let resume = readerStateModel.snapshot.resume { ids.append(resume.translationID) }
        return Array(Set(ids)).sorted()
    }
    private var knownAvailableEditionIDs: Set<String> {
        availableEditionIDs.union(discoveredEditionIDs).union(passage.map { [$0.translation.id] } ?? [])
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    NativeProfileHeading(title: "Your Library", subtitle: "Your Bible. Your place.", appearance: appearance)
                }
                NativeProfileSection(appearance: appearance) {
                    NativeProfileIdentity(title: "Local profile", detail: "Your activity stays on this device.", appearance: appearance)
                }
                NativeProfileSection("Highlights", appearance: appearance) {
                    NativeProfileHighlightSummary(profile: profile, appearance: appearance)
                    NavigationLink {
                        NativeHighlightsView(readerStateModel: readerStateModel,
                                             availableEditionIDs: knownAvailableEditionIDs,
                                             onOpenReference: onOpenReference)
                    } label: {
                        NativeProfileDestinationLabel(title: "Highlights", systemImage: "highlighter",
                            detail: profile.highlights.isEmpty ? "No highlights yet."
                                : "\(profile.highlights.count) highlights · grouped by color",
                            appearance: appearance)
                    }
                    .accessibilityIdentifier("you-highlights")
                }
                NativeProfileSection("Saved passages", appearance: appearance) {
                    NavigationLink {
                        NativeSavedFoldersView(readerStateModel: readerStateModel,
                                               defaultTranslationID: defaultTranslationID,
                                               availableEditionIDs: knownAvailableEditionIDs,
                                               onOpenReference: onOpenReference)
                    } label: {
                        NativeProfileDestinationLabel(title: "Saved folders", systemImage: "folder",
                            detail: profile.saves.isEmpty ? "No saved passages yet."
                                : "\(profile.saves.count) saved passages · \(profile.folders.count) folders",
                            appearance: appearance)
                    }
                    .accessibilityIdentifier("you-saved-folders")
                }
                NativeProfileSection("Local data", appearance: appearance) {
                    Button { settingsSheet = .profile } label: {
                        NativeProfileDestinationLabel(title: "Local profile", systemImage: "person.crop.circle",
                                                  detail: "Back up or transfer your activity",
                                                  appearance: appearance)
                    }
                    .accessibilityIdentifier("you-local-profile")
                }
                NativeProfileSection("More", appearance: appearance) {
                    Button { settingsSheet = .presentation } label: {
                        NativeProfileDestinationLabel(title: "Display settings", systemImage: "textformat.size",
                            detail: "Text size, appearance and reading preferences", appearance: appearance)
                    }
                    .accessibilityIdentifier("you-display-settings")
                    NativeProfileStorageStatus(code: readerStateModel.storageCode, available: readerStateModel.canLoad,
                                               identifier: "you-storage")
                        .font(.footnote)
                        .foregroundStyle(appearance.secondary)
                }
            }
            .nativeLibraryListAppearance(appearance)
            .nativeReaderNavigationSurface(appearance: appearance)
            .navigationTitle("You")
            .nativeReaderInlineTitle()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }.accessibilityLabel("Close You")
                }
            }
            .sheet(item: $settingsSheet) { sheet in
                switch sheet {
                case .presentation:
                    NativePresentationSettingsView(passage: passage, readerStateModel: readerStateModel)
                        .nativeReaderSheetPresentation()
                case .profile:
                    NativeLocalProfileView(readerStateModel: readerStateModel,
                                           defaultTranslationID: defaultTranslationID,
                                           availableEditionIDs: knownAvailableEditionIDs,
                                           translationLibrary: translationLibrary,
                                           optionalTranslationIDs: optionalTranslationIDs,
                                           onReplace: onReplace, onOpenReference: onOpenReference)
                        .nativeReaderSheetPresentation()
                }
            }
            .task(id: referencedEditionIDs) { await inspectAvailableEditions() }
        }
    }

    private func inspectAvailableEditions() async {
        guard let translationLibrary else { return }
        var available: Set<String> = []
        for id in referencedEditionIDs where optionalTranslationIDs.contains(id) && !availableEditionIDs.contains(id) {
            if (try? await translationLibrary.installedTranslation(id: id)) != nil { available.insert(id) }
            guard !Task.isCancelled else { return }
        }
        discoveredEditionIDs = available
    }
}
