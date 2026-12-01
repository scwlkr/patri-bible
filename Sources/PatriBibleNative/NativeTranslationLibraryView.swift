import CorpusVerifier
import SwiftUI

@MainActor
struct NativeTranslationLibraryView: View {
    let library: NativeTranslationLibrary
    let bundledTranslationID: String
    let options: [NativeTranslationOption]
    let currentTranslationID: String
    let presentationID: UInt64
    let onOpen: @MainActor (String) -> Void
    let onClose: @MainActor () -> Void
    let onRemove: @MainActor (String, NativeTranslationMutationState.Lease) async -> NativeTranslationRemovalOutcome
    @ObservedObject var mutations: NativeTranslationMutationState
    @ObservedObject var opening: NativeTranslationOpeningState
    @ObservedObject var catalog: NativeTranslationCatalogState


    var body: some View {
        NavigationStack {
            List {
                if let activity = mutations.active {
                    Section {
                        ProgressView(activity.kind == .removing
                            ? "Removing optional download and completing Reader recovery"
                            : "Verifying \(installed[activity.translationID]?.translation.name ?? activity.translationID)")
                            .accessibilityIdentifier("translation-opening-\(activity.translationID)")
                    }
                }
                if let message = opening.status, let id = opening.statusTranslationID {
                    Section("Status") {
                        Text(message)
                            .foregroundStyle(.secondary)
                            .accessibilityIdentifier("translation-open-status-\(id)")
                    }
                }
                Section("Included offline") {
                    ForEach(includedTranslations, id: \.translation.id) { item in
                        installedRow(item)
                    }
                }

                if !optionalOptions.isEmpty {
                    Section {
                        // Classification changes the action in this stable row,
                        // preserving its position while metadata arrives.
                        ForEach(optionalOptions, id: \.endpoint.translationID.rawValue) { option in
                            if option.distribution == .available,
                               let item = installed[option.endpoint.translationID.rawValue] {
                                installedRow(item)
                            } else {
                                optionalRow(option)
                            }
                        }
                    } header: {
                        Text("Optional downloads")
                    }
                }

                if let message = mutations.removalStatus ?? catalog.downloadStatus {
                    Section("Status") {
                        Text(message)
                            .foregroundStyle(.secondary)
                            .accessibilityIdentifier("translation-library-status")
                    }
                }
            }
            .disabled(opening.isOpening || mutations.isBusy)
            .listStyle(.plain)
            .navigationTitle("Translations")
            .nativeReaderInlineTitle()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", action: onClose)
                        .accessibilityIdentifier("close-translation-library")
                }
            }
            .onChange(of: mutations.removedEditionIDs) { _, removed in
                catalog.acknowledgeRemovals(removed)
            }
            .sheet(item: Binding(get: {
                opening.isPresentationCurrent(presentationID) ? catalog.detailsSelection : nil
            }, set: { selection in
                if case .none = selection { catalog.closeDetails(presentationID) }
            })) { selection in
                TranslationDetailsView(installed: selection.installed)
                    .nativeReaderSheetPresentation()
            }
        }
        .alert("Remove current download?", isPresented: Binding(
            get: { opening.isPresentationCurrent(presentationID) && catalog.removalSelection != nil },
            set: { if !$0 { catalog.closeRemoval(presentationID) } }
        )) {
            Button("Remove download", role: .destructive) {
                if !opening.isOpening, !mutations.isBusy, let item = catalog.removalSelection {
                    catalog.closeRemoval(presentationID)
                    remove(item)
                }
            }
            Button("Cancel", role: .cancel) { catalog.closeRemoval(presentationID) }
        } message: {
            Text("This removes the current offline download and returns to the included translation at Genesis 1. Your profile references and settings stay on this device.")
        }
        .patriBibleBrandChrome()
    }

    @ViewBuilder
    private func optionalRow(_ option: NativeTranslationOption) -> some View {
        let id = option.endpoint.translationID.rawValue
        VStack(alignment: .leading, spacing: NativeCompactStyle.gap) {
            NativeTranslationRow(
                translationID: id, name: option.name, edition: option.edition, onOpen: nil
            ) {
                if option.distribution == .notDistributed {
                    Image(systemName: "clock")
                        .foregroundStyle(.secondary)
                        .accessibilityLabel("Not available yet")
                        .accessibilityIdentifier("unavailable-\(id)")
                } else if activeDownloadID == id {
                    Button("Cancel download", systemImage: "xmark.circle") {
                        catalog.cancelDownload(id, presentationID: presentationID)
                    }
                    .labelStyle(.iconOnly)
                    .frame(minWidth: NativeCompactStyle.touchTarget, minHeight: NativeCompactStyle.touchTarget)
                    .accessibilityIdentifier("cancel-\(id)")
                } else if catalog.availability(for: id) == .checking {
                    ProgressView()
                        .accessibilityLabel("Checking offline availability for \(option.name)")
                        .accessibilityIdentifier("checking-\(id)")
                } else if catalog.availability(for: id) == .unavailable {
                    Image(systemName: "exclamationmark.circle")
                        .foregroundStyle(.secondary)
                        .accessibilityLabel(catalog.policyUnavailableIDs.contains(id)
                            ? "This release is not approved for installation"
                            : "Offline availability could not be verified")
                } else {
                    Button {
                        startDownload(option)
                    } label: {
                        Image(systemName: downloadMessages[id] == nil && catalog.availability(for: id) != .repairable
                            ? "arrow.down.circle" : "arrow.clockwise")
                            .frame(minWidth: NativeCompactStyle.touchTarget, minHeight: NativeCompactStyle.touchTarget)
                    }
                    .accessibilityLabel(catalog.availability(for: id) == .repairable
                        ? "Retry approved download of \(option.name)"
                        : downloadMessages[id] == nil
                        ? "Download \(option.name)"
                        : "Retry downloading \(option.name)")
                    .accessibilityHint("Downloads and verifies this translation for offline reading")
                    .accessibilityIdentifier("download-\(id)")
                    .disabled(activeDownloadID != nil)
                }
            }
            if option.distribution == .notDistributed {
                Text("Not available yet")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else if activeDownloadID == id {
                ProgressView(value: downloadProgress)
                    .accessibilityLabel("Download progress")
                    .accessibilityValue(progressDescription)
            } else if catalog.availability(for: id) == .checking {
                Text("Checking offline availability")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else if catalog.availability(for: id) == .unavailable {
                Text(catalog.policyUnavailableIDs.contains(id)
                    ? "This release is no longer approved for installation. Downloading it again cannot make it available."
                    : "Offline availability could not be verified, and installation is unavailable. Close and reopen Translations to check again.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else if catalog.availability(for: id) == .repairable {
                Text("The offline copy could not be verified. Retry the approved download to verify a replacement.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if let message = downloadMessages[id] {
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("download-status-\(id)")
            }
        }
        .padding(.vertical, NativeCompactStyle.gap)
    }

    private func installedRow(_ item: InstalledNativeTranslation) -> some View {
        NativeTranslationRow(
            translationID: item.translation.id,
            name: item.translation.name,
            edition: item.translation.edition,
            isCurrent: currentTranslationID == item.translation.id,
            availability: item.availability == .bundled ? "Included offline" : "Downloaded offline",
            onOpen: {
                if opening.isPresentationCurrent(presentationID), !mutations.isBusy {
                    onOpen(item.translation.id)
                }
            }
        ) {
            Menu {
                Button("Details", systemImage: "info.circle") {
                    catalog.selectDetails(item, presentationID: presentationID)
                }
                .accessibilityIdentifier("details-\(item.translation.id)")
                if item.availability == .downloaded {
                    Button("Remove download", systemImage: "trash", role: .destructive) {
                        if currentTranslationID == item.translation.id { catalog.selectRemoval(item, presentationID: presentationID) }
                        else { remove(item) }
                    }
                    .accessibilityHint("Removes only this optional offline translation")
                    .accessibilityIdentifier("remove-\(item.translation.id)")
                }
            } label: {
                Image(systemName: "ellipsis")
                    .frame(minWidth: NativeCompactStyle.touchTarget, minHeight: NativeCompactStyle.touchTarget)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Actions for \(item.translation.name)")
            .accessibilityIdentifier("translation-actions-\(item.translation.id)")
        }
        .padding(.vertical, NativeCompactStyle.gap)
    }

    private func startDownload(_ option: NativeTranslationOption) {
        guard opening.isPresentationCurrent(presentationID), !opening.isOpening,
              !mutations.isBusy, option.distribution == .available,
              [NativeTranslationCatalogState.Availability.downloadable, .repairable]
                .contains(catalog.availability(for: option.endpoint.translationID.rawValue)) else { return }
        catalog.startDownload(option, presentationID: presentationID, library: library) { installed in
            mutations.acknowledgeInstallation(installed.translation.id)
        }
    }

    private func remove(_ item: InstalledNativeTranslation) {
        guard opening.isPresentationCurrent(presentationID), !opening.isOpening,
              let lease = mutations.beginRemoval(item.translation.id) else { return }
        Task {
            defer { mutations.finish(lease) }
            let outcome = await onRemove(item.translation.id, lease)
            mutations.reportRemoval(lease, outcome: outcome)
            if mutations.removedEditionIDs.contains(item.translation.id) {
                catalog.acknowledgeRemovals([item.translation.id])
            }
            if opening.isPresentationCurrent(presentationID), outcome.finishesCurrentReaderRecovery {
                onClose()
            }
        }
    }

    private var installed: [String: InstalledNativeTranslation] { catalog.installed }
    private var activeDownloadID: String? { catalog.activeDownloadID }
    private var downloadProgress: Double? { catalog.downloadProgress }
    private var downloadMessages: [String: String] { catalog.downloadMessages }

    private var includedTranslations: [InstalledNativeTranslation] {
        library.allBundledTranslationDetails().sorted {
            if $0.translation.id == bundledTranslationID { return true }
            if $1.translation.id == bundledTranslationID { return false }
            return $0.translation.name < $1.translation.name
        }
    }

    private var optionalOptions: [NativeTranslationOption] {
        let includedIDs = Set(includedTranslations.map(\.translation.id))
        return options.filter { !includedIDs.contains($0.endpoint.translationID.rawValue) }
    }

    private var progressDescription: String {
        guard let downloadProgress else { return "Starting" }
        return "\(Int((downloadProgress * 100).rounded())) percent"
    }

}

struct TranslationDetailsSelection: Identifiable {
    let installed: InstalledNativeTranslation

    var id: String { installed.manifestDigest }
}
