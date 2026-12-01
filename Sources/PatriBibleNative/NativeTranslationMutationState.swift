import CorpusVerifier
import SwiftUI

enum NativeTranslationRemovalOutcome: Equatable, Sendable {
    case removed
    case removedAndRecovered
    case removedRecoveryUnavailable
    case removedRecoveryInterrupted(cleanupIncomplete: Bool)
    case removedCleanupIncomplete(readerRecovered: Bool?)
    case failedBeforeAcknowledgement

    var message: String {
        switch self {
        case .removed: "Optional translation removed."
        case .removedAndRecovered: "Optional translation removed. Returned to the included edition at Genesis 1."
        case .removedRecoveryUnavailable: "Optional translation removed. The included Reader is unavailable; use its recovery controls."
        case let .removedRecoveryInterrupted(cleanupIncomplete):
            cleanupIncomplete
                ? "Optional translation deactivated. File cleanup was incomplete and Reader recovery was interrupted by a newer operation."
                : "Optional translation removed. Reader recovery was interrupted by a newer operation."
        case let .removedCleanupIncomplete(readerRecovered):
            switch readerRecovered {
            case .some(true): "Optional translation deactivated and the included Reader restored. Some leftover files could not be removed."
            case .some(false): "Optional translation deactivated. File cleanup was incomplete and the included Reader is unavailable."
            case .none: "Optional translation deactivated, but some leftover files could not be removed."
            }
        case .failedBeforeAcknowledgement: "The library could not confirm a completed removal. Check its status before trying again."
        }
    }

    var finishesCurrentReaderRecovery: Bool {
        switch self {
        case .removedAndRecovered, .removedRecoveryUnavailable: true
        case let .removedCleanupIncomplete(readerRecovered): readerRecovered != nil
        default: false
        }
    }
}

/// Owned by the Reader root, so dismissing a picker cannot release an operation
/// that has already removed an installed package and still owes Reader recovery.
@MainActor
final class NativeTranslationMutationState: ObservableObject {
    enum Kind: Equatable, Sendable { case opening, removing }
    struct Lease: Equatable, Sendable {
        let translationID: String
        let kind: Kind
        let generation: UInt64
    }

    @Published private(set) var active: Lease?
    @Published private(set) var removedEditionIDs: Set<String> = []
    @Published private(set) var removalStatus: String?
    private var generation: UInt64 = 0
    var isBusy: Bool { active != nil }
    var isRemoving: Bool { active?.kind == .removing }

    func beginRemoval(_ id: String) -> Lease? { begin(id, kind: .removing) }
    func isCurrent(_ lease: Lease) -> Bool { active == lease }

    func finish(_ lease: Lease) {
        guard isCurrent(lease) else { return }
        active = nil
    }

    func acknowledgeDeletion(_ lease: Lease, onAcknowledged: () -> Void = {}) {
        guard isCurrent(lease), lease.kind == .removing else { return }
        // Apply the Root-owned catalog change at the accepted durable boundary,
        // before SwiftUI observes the removed IDs. There is no suspension here.
        onAcknowledged()
        removedEditionIDs.insert(lease.translationID)
    }

    func reportRemoval(_ lease: Lease, outcome: NativeTranslationRemovalOutcome) {
        guard isCurrent(lease) else { return }
        removalStatus = outcome.message
    }

    func acknowledgeInstallation(_ id: String) { removedEditionIDs.remove(id); removalStatus = nil }

    func withOpening(
        _ id: String, operation: () async -> NativeTranslationOpenOutcome
    ) async -> NativeTranslationOpenOutcome {
        guard !Task.isCancelled else { return .interrupted }
        guard let lease = begin(id, kind: .opening) else {
            return .rejected("Another translation operation is finishing. Wait for it to complete, then try again.")
        }
        defer { finish(lease) }
        return await operation()
    }

    private func begin(_ id: String, kind: Kind) -> Lease? {
        guard active == nil else { return nil }
        generation &+= 1
        let lease = Lease(translationID: id, kind: kind, generation: generation)
        removalStatus = nil
        active = lease
        return lease
    }
}

/// After deletion is acknowledged, picker cancellation cannot abandon recovery.
/// A failed verified recovery publishes an unavailable Reader instead of the
/// removed edition. Stronger reset/navigation ownership is checked separately.
@MainActor
func removeNativeTranslationSafely(
    owner: NativeTranslationMutationState,
    lease: NativeTranslationMutationState.Lease,
    remove: () async throws -> Void,
    recover: (() async -> NativeReaderState)?,
    bundledTranslationID: String,
    isCurrent: () -> Bool,
    onDeletionAcknowledged: () -> Void = {},
    commitRecovery: (NativeReaderState) -> Void
) async -> NativeTranslationRemovalOutcome {
    guard !Task.isCancelled, owner.isCurrent(lease), lease.kind == .removing, isCurrent() else {
        return .failedBeforeAcknowledgement
    }
    var cleanupIncomplete = false
    do { try await remove() }
    catch NativeTranslationLibraryError.activationPublicationFailed {
        // The existing remove API emits this only after durable ledger removal,
        // when deleting the inactive pointer/package/resume files fails.
        cleanupIncomplete = true
    } catch { return .failedBeforeAcknowledgement }
    owner.acknowledgeDeletion(lease, onAcknowledged: onDeletionAcknowledged)
    guard let recover else {
        return cleanupIncomplete ? .removedCleanupIncomplete(readerRecovered: nil) : .removed
    }
    let candidate = await recover()
    guard owner.isCurrent(lease), isCurrent() else {
        return .removedRecoveryInterrupted(cleanupIncomplete: cleanupIncomplete)
    }
    let target = PassageTarget(bookID: "GEN", chapter: 1)
    guard case let .ready(passage) = candidate,
          passage.translation.id == bundledTranslationID, passage.target == target else {
        let unavailable: NativeReaderState
        if case .unavailable = candidate { unavailable = candidate }
        else { unavailable = .unavailable(code: "TRANSLATION_RECOVERY_MISMATCH") }
        commitRecovery(unavailable)
        return cleanupIncomplete ? .removedCleanupIncomplete(readerRecovered: false) : .removedRecoveryUnavailable
    }
    commitRecovery(candidate)
    return cleanupIncomplete ? .removedCleanupIncomplete(readerRecovered: true) : .removedAndRecovered
}
