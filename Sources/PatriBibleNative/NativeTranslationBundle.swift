import CorpusVerifier
import Foundation

public struct NativeTranslationBundle: Equatable, Sendable {
    public let manifest: Data
    public let package: Data
    let canonicalReadingReader: VerifiedNativeCorpusReader?
    let canonicalReleaseApproval: Data?

    public init(manifest: Data, package: Data) {
        self.manifest = manifest
        self.package = package
        canonicalReadingReader = nil
        canonicalReleaseApproval = nil
    }

    public init(canonicalReadingContent: Data, catalogID: String,
                approvedProductionRelease: NativeApprovedProductionRelease) throws {
        let result = NativeCorpusReader.loadCanonicalReadingContent(compressedContent: canonicalReadingContent,
            catalogID: catalogID, releaseManifest: approvedProductionRelease.manifest,
            releaseApproval: approvedProductionRelease.approval)
        guard case let .loaded(reader) = result else {
            if case let .rejected(rejection) = result {
                throw NativeTranslationLibraryError.verificationFailed(code: rejection.code)
            }
            throw NativeTranslationLibraryError.activationFailed
        }
        manifest = approvedProductionRelease.manifest
        package = canonicalReadingContent
        canonicalReadingReader = reader
        canonicalReleaseApproval = approvedProductionRelease.approval
    }

    public static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.manifest == rhs.manifest && lhs.package == rhs.package
            && lhs.canonicalReleaseApproval == rhs.canonicalReleaseApproval
            && lhs.canonicalReadingReader?.corpusIntegrity.readingContent
                == rhs.canonicalReadingReader?.corpusIntegrity.readingContent
    }
}
