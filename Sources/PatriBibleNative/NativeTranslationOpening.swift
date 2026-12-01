import CorpusVerifier
import SwiftUI

enum NativeTranslationOpenOutcome: Equatable, Sendable {
    case opened
    case rejected(String)
    case interrupted
}

/// The Reader root owns this presentation and its task. Recreating sheet
/// content cannot cancel a request; explicit dismissal still invalidates it.
@MainActor
final class NativeTranslationOpeningState: ObservableObject {
    // Ownership is stable without forwarding catalog/progress publications to
    // Reader Root or its unrelated sheets. Translations observes this directly.
    let catalog = NativeTranslationCatalogState()

    struct Request: Hashable, Sendable {
        let translationID: String
        let generation: UInt64
        let presentationID: UInt64
    }

    @Published private(set) var presentationID: UInt64?
    @Published private(set) var request: Request?
    @Published private(set) var status: String?
    @Published private(set) var statusTranslationID: String?
    private var generation: UInt64 = 0
    private var presentationGeneration: UInt64 = 0
    private var ownedTask: Task<Void, Never>?
    private var taskRequest: Request?

    init(presentationIsActive: Bool = true) {
        if presentationIsActive { present() }
    }

    var presentationIsActive: Bool { presentationID != nil }
    var isOpening: Bool { request != nil }

    func present() {
        cancel()
        presentationGeneration &+= 1
        presentationID = presentationGeneration
    }

    func begin(_ translationID: String) {
        guard request == nil, let presentationID else { return }
        generation &+= 1
        status = nil
        statusTranslationID = nil
        request = Request(translationID: translationID, generation: generation, presentationID: presentationID)
    }

    func isPresentationCurrent(_ expected: UInt64) -> Bool { presentationID == expected }
    func isCurrent(_ expected: Request) -> Bool {
        isPresentationCurrent(expected.presentationID) && request == expected
    }

    func beginPresentation() {
        if !presentationIsActive { present() }
    }

    func endPresentation(_ expected: UInt64? = nil) {
        if let expected, !isPresentationCurrent(expected) { return }
        presentationID = nil
        cancel()
    }

    /// Starts one root-owned task, independent of any sheet content lifetime.
    /// The returned handle allows callers to await this exact operation.
    @discardableResult
    func start(
        _ translationID: String, presentationID: UInt64,
        operation: @escaping @MainActor (Request) async -> NativeTranslationOpenOutcome
    ) -> Task<Void, Never>? {
        guard isPresentationCurrent(presentationID), !isOpening else { return nil }
        begin(translationID)
        guard let expected = request else { return nil }
        taskRequest = expected
        let task = Task { @MainActor in
            let outcome = await operation(expected)
            guard self.taskRequest == expected else { return }
            self.ownedTask = nil
            self.taskRequest = nil
            if self.finish(expected, outcome: outcome) { self.endPresentation(expected.presentationID) }
        }
        ownedTask = task
        return task
    }

    /// Returns true only for an acknowledged success from this presentation.
    func finish(_ expected: Request, outcome: NativeTranslationOpenOutcome) -> Bool {
        guard isCurrent(expected), !Task.isCancelled else { return false }
        request = nil
        switch outcome {
        case .opened:
            status = nil
            statusTranslationID = nil
            return true
        case let .rejected(message):
            status = message
        case .interrupted:
            status = "Opening was interrupted. The selected edition was not opened. Try again when ready."
        }
        statusTranslationID = expected.translationID
        return false
    }

    func cancel() {
        ownedTask?.cancel()
        ownedTask = nil
        taskRequest = nil
        generation &+= 1
        request = nil
        status = nil
        statusTranslationID = nil
    }
}

/// Preparing a candidate never mutates the old reading session. The root's
/// synchronous commit installs a new session only after every guard passes.
@MainActor
func openNativeTranslationSafely(
    translationID: String,
    target: PassageTarget,
    openCandidate: () async -> NativeReaderState,
    isCurrent: () -> Bool,
    commitState: (NativeReaderState) -> Void
) async -> NativeTranslationOpenOutcome {
    guard !Task.isCancelled, isCurrent() else { return .interrupted }
    let candidate = await openCandidate()
    guard !Task.isCancelled, isCurrent() else { return .interrupted }
    guard case let .ready(passage) = candidate else {
        return .rejected("This passage is unavailable in the selected edition. Your current edition and reading position were kept. Choose a passage available in both editions, then try again.")
    }
    guard passage.translation.id == translationID, passage.target == target else {
        return .rejected("The selected edition and passage could not be verified. Your current edition and reading position were kept.")
    }
    guard !Task.isCancelled, isCurrent() else { return .interrupted }
    commitState(candidate)
    return .opened
}
