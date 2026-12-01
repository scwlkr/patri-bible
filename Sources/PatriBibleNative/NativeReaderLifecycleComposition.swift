import CorpusVerifier
import Foundation

public struct NativeReaderLifecycleComposition: Sendable {
    public let library: NativeTranslationLibrary?
    public let initialState: NativeReaderState
    public let bundledTranslationID: String
    public let optionalTranslations: [NativeTranslationOption]

    public init(
        library: NativeTranslationLibrary,
        bundledTranslationID: String,
        optionalTranslations: [NativeTranslationOption] = [],
        initialState: NativeReaderState? = nil
    ) {
        self.library = library
        self.initialState = initialState ?? library.initialBundledReaderState
        self.bundledTranslationID = bundledTranslationID
        self.optionalTranslations = optionalTranslations
    }

    public init(unavailableCode: String) {
        library = nil
        initialState = .unavailable(code: unavailableCode)
        bundledTranslationID = "kjv-1769"
        optionalTranslations = []
    }

    public func openBundled(target: PassageTarget) async -> NativeReaderState {
        guard let library else {
            return .unavailable(code: "CORPUS_LIFECYCLE_UNAVAILABLE")
        }
        return await library.open(translationID: bundledTranslationID, target: target)
    }
}
