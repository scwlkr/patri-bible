import CorpusVerifier

public enum NativeReadingSessionError: Error, Equatable, Sendable {
    case readerRejected(code: String)
    case superseded
}

public actor NativeReadingSession {
    private let library: NativeTranslationLibrary
    private let openInstalled: @Sendable (String, PassageTarget) async -> NativeReaderState
    private var activeState: NativeReaderState
    private var operationGeneration: UInt64 = 0

    public init(
        library: NativeTranslationLibrary,
        initialState: NativeReaderState
    ) {
        self.init(library: library, initialState: initialState, openInstalled: { id, target in
            await library.open(translationID: id, target: target)
        })
    }

    init(
        library: NativeTranslationLibrary,
        initialState: NativeReaderState,
        openInstalled: @escaping @Sendable (String, PassageTarget) async -> NativeReaderState
    ) {
        self.library = library
        activeState = initialState
        self.openInstalled = openInstalled
    }

    public func currentState() -> NativeReaderState {
        activeState
    }

    public func navigate(
        translationID: String,
        target: PassageTarget
    ) async -> NativeReaderState {
        let generation = beginOperation()
        let candidate = await library.open(translationID: translationID, target: target)
        guard generation == operationGeneration else { return activeState }
        activeState = candidate
        return activeState
    }

    public func switchToInstalledTranslation(
        translationID: String,
        target: PassageTarget
    ) async -> NativeReaderState {
        guard !Task.isCancelled else { return activeState }
        let generation = beginOperation()
        let candidate = await openInstalled(translationID, target)
        guard !Task.isCancelled, generation == operationGeneration else { return activeState }
        return retainIfReady(candidate)
    }

    public func removeAndRecover(
        translationID: String,
        bundledTranslationID: String
    ) async throws -> NativeReaderState {
        let generation = beginOperation()
        try await library.remove(translationID: translationID)
        guard generation == operationGeneration else { throw NativeReadingSessionError.superseded }
        let candidate = await library.open(
            translationID: bundledTranslationID,
            target: PassageTarget(bookID: "GEN", chapter: 1)
        )
        guard generation == operationGeneration else { throw NativeReadingSessionError.superseded }
        activeState = candidate
        return candidate
    }

    public func installAndSwitch(
        _ endpoint: NativeTranslationEndpoint,
        target: PassageTarget,
        progress: @escaping @Sendable (NativeTranslationDownloadProgress) -> Void = { _ in }
    ) async throws -> NativeReaderState {
        let generation = beginOperation()
        _ = try await library.install(endpoint, progress: progress)
        guard generation == operationGeneration else {
            throw NativeReadingSessionError.superseded
        }
        let candidate = await library.open(
            translationID: endpoint.translationID.rawValue,
            target: target
        )
        guard generation == operationGeneration else {
            throw NativeReadingSessionError.superseded
        }
        guard case .ready = candidate else {
            if case let .unavailable(code) = candidate {
                throw NativeReadingSessionError.readerRejected(code: code)
            }
            throw NativeReadingSessionError.readerRejected(code: "TRANSLATION_NOT_INSTALLED")
        }
        activeState = candidate
        return candidate
    }

    private func beginOperation() -> UInt64 {
        operationGeneration &+= 1
        return operationGeneration
    }

    private func retainIfReady(_ candidate: NativeReaderState) -> NativeReaderState {
        if case .ready = candidate {
            activeState = candidate
        }
        return activeState
    }
}
