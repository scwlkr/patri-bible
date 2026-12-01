import SwiftUI

/// Display metadata is verified once per real picker presentation. This never
/// supplies Reader or Search content; those retain their fresh library checks.
@MainActor
final class NativeTranslationCatalogState: ObservableObject {
    enum Availability: Equatable { case checking, installed, downloadable, repairable, unavailable }

    private struct LookupPlan {
        let ids: [String]
        let lookup: @MainActor (String) async throws -> InstalledNativeTranslation
        let canInstall: @MainActor () async -> Bool
        let isRemoved: @MainActor (String) -> Bool
    }

    @Published private(set) var installed: [String: InstalledNativeTranslation] = [:]
    @Published private(set) var classifiedIDs: Set<String> = []
    @Published private(set) var unavailableIDs: Set<String> = []
    @Published private(set) var policyUnavailableIDs: Set<String> = []
    @Published private(set) var repairableIDs: Set<String> = []
    @Published private(set) var activeDownloadID: String?
    @Published private(set) var downloadProgress: Double?
    @Published private(set) var downloadMessages: [String: String] = [:]
    @Published private(set) var downloadStatus: String?
    @Published private(set) var detailsSelection: TranslationDetailsSelection?
    @Published private(set) var removalSelection: InstalledNativeTranslation?
    private var presentationID: UInt64?
    private var generation: UInt64 = 0
    private var ownedTask: Task<Void, Never>?
    private var plan: LookupPlan?
    private var editionGenerations: [String: UInt64] = [:]
    private var downloadTask: Task<Void, Never>?
    private var downloadGeneration: UInt64 = 0
    private var downloadIsCancelling = false

    func availability(for id: String) -> Availability {
        if installed[id] != nil { return .installed }
        if repairableIDs.contains(id) { return .repairable }
        if unavailableIDs.contains(id) { return .unavailable }
        return classifiedIDs.contains(id) ? .downloadable : .checking
    }

    @discardableResult
    func present(
        _ presentationID: UInt64, bundled: [InstalledNativeTranslation], optionalIDs: [String],
        lookup: @escaping @MainActor (String) async throws -> InstalledNativeTranslation,
        canInstall: @escaping @MainActor () async -> Bool,
        isRemoved: @escaping @MainActor (String) -> Bool
    ) -> Task<Void, Never>? {
        guard self.presentationID != presentationID else { return nil }
        ownedTask?.cancel()
        generation &+= 1
        let expectedGeneration = generation
        self.presentationID = presentationID
        detailsSelection = nil
        removalSelection = nil
        installed = Dictionary(uniqueKeysWithValues: bundled.map { ($0.translation.id, $0) })
        classifiedIDs = Set(installed.keys)
        unavailableIDs = []
        policyUnavailableIDs = []
        repairableIDs = []
        editionGenerations = [:]
        var seen = classifiedIDs
        let ids = optionalIDs.filter { seen.insert($0).inserted }
        plan = LookupPlan(ids: ids, lookup: lookup, canInstall: canInstall, isRemoved: isRemoved)
        return startRemaining(presentationID, generation: expectedGeneration)
    }

    /// Stop unclassified work before a user-owned Open enters the library actor.
    func pause(_ expected: UInt64) {
        guard presentationID == expected else { return }
        generation &+= 1
        ownedTask?.cancel()
        ownedTask = nil
    }

    @discardableResult
    func resume(_ expected: UInt64) -> Task<Void, Never>? {
        guard presentationID == expected, ownedTask == nil else { return nil }
        generation &+= 1
        return startRemaining(expected, generation: generation)
    }

    private func startRemaining(_ presentationID: UInt64, generation expectedGeneration: UInt64) -> Task<Void, Never>? {
        guard let plan else { return nil }
        let ids = plan.ids.filter { !classifiedIDs.contains($0) }
        guard !ids.isEmpty else { ownedTask = nil; return nil }
        let task = Task { @MainActor in
            for id in ids {
                guard !Task.isCancelled, self.isCurrent(presentationID, generation: expectedGeneration) else { return }
                if self.classifiedIDs.contains(id) { continue }
                let editionGeneration = self.editionGenerations[id, default: 0]
                do {
                    let item = try await plan.lookup(id)
                    guard !Task.isCancelled, self.isCurrent(presentationID, generation: expectedGeneration) else { return }
                    if self.editionGenerations[id, default: 0] != editionGeneration { continue }
                    if plan.isRemoved(id) { self.installed.removeValue(forKey: id) }
                    else if item.translation.id == id { self.installed[id] = item }
                    else { self.unavailableIDs.insert(id) }
                } catch is CancellationError {
                    return
                } catch {
                    guard !Task.isCancelled, self.isCurrent(presentationID, generation: expectedGeneration) else { return }
                    if self.editionGenerations[id, default: 0] != editionGeneration { continue }
                    if (error as? NativeTranslationLibraryError) == .corpusWithdrawn
                        || (error as? NativeTranslationLibraryError) == .verificationFailed(code: "STATUS_NOT_APPROVED") {
                        self.unavailableIDs.insert(id)
                        self.policyUnavailableIDs.insert(id)
                    } else if plan.isRemoved(id) || (error as? NativeTranslationLibraryError) == .notInstalled {
                        self.installed.removeValue(forKey: id)
                    } else {
                        let allowed = await plan.canInstall()
                        guard !Task.isCancelled, self.isCurrent(presentationID, generation: expectedGeneration) else { return }
                        if self.editionGenerations[id, default: 0] != editionGeneration { continue }
                        if allowed { self.repairableIDs.insert(id) }
                        else { self.unavailableIDs.insert(id) }
                    }
                }
                self.classifiedIDs.insert(id)
            }
            guard self.isCurrent(presentationID, generation: expectedGeneration) else { return }
            self.ownedTask = nil
        }
        ownedTask = task
        return task
    }

    func endPresentation(_ expected: UInt64) {
        guard presentationID == expected else { return }
        generation &+= 1
        presentationID = nil
        ownedTask?.cancel()
        ownedTask = nil
        plan = nil
        detailsSelection = nil
        removalSelection = nil
    }

    func acknowledgeInstallation(_ item: InstalledNativeTranslation, presentationID: UInt64) {
        guard self.presentationID == presentationID else { return }
        let id = item.translation.id
        editionGenerations[id, default: 0] &+= 1
        installed[id] = item
        classifiedIDs.insert(id)
        unavailableIDs.remove(id)
        policyUnavailableIDs.remove(id)
        repairableIDs.remove(id)
    }

    func acknowledgeRemovals(_ ids: Set<String>) {
        for id in ids {
            editionGenerations[id, default: 0] &+= 1
            // Root, removal completion and the view observer may acknowledge
            // the same deletion. Invalidate lookups each time, but publish only
            // a real display-state change.
            if installed[id] != nil { installed.removeValue(forKey: id) }
            if unavailableIDs.contains(id) { unavailableIDs.remove(id) }
            if policyUnavailableIDs.contains(id) { policyUnavailableIDs.remove(id) }
            if repairableIDs.contains(id) { repairableIDs.remove(id) }
            if !classifiedIDs.contains(id) { classifiedIDs.insert(id) }
        }
    }

    func selectDetails(_ item: InstalledNativeTranslation, presentationID: UInt64) {
        guard self.presentationID == presentationID else { return }
        detailsSelection = TranslationDetailsSelection(installed: item)
    }

    func closeDetails(_ expected: UInt64) {
        guard presentationID == expected else { return }
        detailsSelection = nil
    }

    func selectRemoval(_ item: InstalledNativeTranslation, presentationID: UInt64) {
        guard self.presentationID == presentationID else { return }
        removalSelection = item
    }

    func closeRemoval(_ expected: UInt64) {
        guard presentationID == expected, removalSelection != nil else { return }
        removalSelection = nil
    }

    /// Transfers retain their existing background continuation across a real
    /// picker close/reopen. Only explicit reset invalidates late callbacks.
    @discardableResult
    func startDownload(
        _ option: NativeTranslationOption, presentationID: UInt64,
        library: NativeTranslationLibrary,
        onInstalled: @escaping @MainActor (InstalledNativeTranslation) -> Void
    ) -> Task<Void, Never>? {
        let id = option.endpoint.translationID.rawValue
        guard self.presentationID == presentationID, activeDownloadID == nil,
              option.distribution == .available,
              [Availability.downloadable, .repairable].contains(availability(for: id)) else { return nil }
        downloadGeneration &+= 1
        let expectedGeneration = downloadGeneration
        activeDownloadID = id
        downloadProgress = nil
        downloadIsCancelling = false
        downloadStatus = nil
        downloadMessages[id] = nil
        let task = Task { @MainActor in
            defer {
                if self.downloadGeneration == expectedGeneration {
                    self.activeDownloadID = nil
                    self.downloadProgress = nil
                    self.downloadTask = nil
                    self.downloadIsCancelling = false
                }
            }
            do {
                let item = try await library.install(option) { progress in
                    Task { @MainActor in
                        guard self.downloadGeneration == expectedGeneration,
                              self.activeDownloadID == id, !self.downloadIsCancelling else { return }
                        if let expected = progress.expectedBytes, expected > 0 {
                            self.downloadProgress = min(1, Double(progress.receivedBytes) / Double(expected))
                        } else { self.downloadProgress = nil }
                    }
                }
                guard self.downloadGeneration == expectedGeneration else { return }
                // A cancellation arriving after durable activation cannot turn
                // the library's acknowledged installation into a false failure.
                if let current = self.presentationID { self.acknowledgeInstallation(item, presentationID: current) }
                onInstalled(item)
                guard self.downloadGeneration == expectedGeneration else { return }
                self.downloadStatus = "Verified for offline reading."
            } catch {
                guard self.downloadGeneration == expectedGeneration else { return }
                if error is CancellationError {
                    self.downloadMessages[id] = "Download cancelled. Your current translation is still available."
                } else if (error as? NativeTranslationLibraryError) == .lowStorage {
                    self.downloadMessages[id] = "Not enough storage to keep this translation offline. Free some space and try again. Your current translation is still available."
                } else if (error as? NativeTranslationLibraryError) == .interrupted {
                    self.downloadMessages[id] = "Download interrupted. Try again. Your current translation is still available."
                } else {
                    self.downloadMessages[id] = "Couldn’t download and verify this translation. Try again. Your current translation is still available."
                }
            }
        }
        downloadTask = task
        return task
    }

    func cancelDownload(_ id: String, presentationID: UInt64) {
        guard self.presentationID == presentationID, activeDownloadID == id else { return }
        downloadIsCancelling = true
        downloadTask?.cancel()
    }

    func invalidateDownloadForReset() {
        downloadGeneration &+= 1
        downloadTask?.cancel()
        downloadTask = nil
        activeDownloadID = nil
        downloadProgress = nil
        downloadIsCancelling = false
        downloadMessages = [:]
        downloadStatus = nil
    }

    private func isCurrent(_ expected: UInt64, generation: UInt64) -> Bool {
        presentationID == expected && self.generation == generation
    }
}
