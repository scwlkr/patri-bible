import Foundation

public extension NativeCorpusReader {
    static func loadCanonicalReadingContent(
        compressedContent: Data, catalogID: String,
        releaseManifest: Data, releaseApproval: Data
    ) -> NativeCorpusLoadResult {
        let verified = ProductionCorpusRelease.verify(manifest: releaseManifest, approval: releaseApproval)
        guard verified.accepted, let release = verified.release else {
            return .rejected(CorpusRejection(code: verified.code))
        }
        guard let registered = CanonicalReadingRegistry.resolve(catalogID),
              let artifact = CanonicalReadingRegistry.artifact(catalogID),
              registered.legacyIdentity.releaseManifestDigest == release.manifestDigest,
              let candidate = release.translations.first(where: {
                  $0.translationID == registered.legacyIdentity.editionId
              }),
              candidate.artifactReleaseDigest == registered.legacyIdentity.artifactReleaseDigest,
              candidate.corpusVersion == registered.legacyIdentity.corpusVersion else {
            return .rejected(CorpusRejection(code: "READING_CONTENT_IDENTITY_INVALID"))
        }
        guard compressedContent.count == artifact.compressedBytes,
              CorpusVerifier.sha256(compressedContent) == artifact.compressedDigest,
              let raw = CanonicalReadingGzip.expand(compressedContent, expectedBytes: artifact.expandedBytes),
              CorpusVerifier.sha256(raw) == registered.contentDigest,
              let reading = try? JSONDecoder().decode(CanonicalReadingDocument.self, from: raw),
              reading.schemaVersion == "patribible.reading-content.v1",
              reading.canon.id == registered.canon.id,
              reading.canon.bookIDs == registered.canon.bookIDs,
              reading.books.map(\.id) == registered.canon.bookIDs else {
            return .rejected(CorpusRejection(code: "READING_CONTENT_INVALID"))
        }
        let legacy = registered.legacyIdentity
        let canon = try! JSONSerialization.data(withJSONObject:
            ["id": reading.canon.id, "bookIds": reading.canon.bookIDs], options: [.sortedKeys, .withoutEscapingSlashes])
        let canonDigest = CorpusVerifier.sha256(canon)
        let corpus = CorpusDocument(schemaVersion: "patribible.corpus.v1", corpusVersion: legacy.corpusVersion,
            sourceSnapshotDigest: legacy.sourceSnapshotDigest,
            translation: CorpusTranslation(id: legacy.editionId, name: legacy.name, edition: legacy.edition,
                rightsNotice: legacy.rightsNotice, requiredNotice: legacy.rightsNotice,
                officialSource: registered.source.officialSource, sourceDate: registered.source.sourceDate),
            canon: reading.canon, books: reading.books)
        return .loaded(VerifiedNativeCorpusReader(corpus: corpus, index: nil,
            integrity: CorpusIntegrity(state: .verified, corpusVersion: legacy.corpusVersion,
                corpusDigest: legacy.corpusDigest,
                manifest: CorpusManifestIdentity(schemaVersion: "patribible.product-pinned-reading-content.v1",
                    id: "\(release.releaseID)-\(legacy.editionId)", digest: release.manifestDigest,
                    sourceSnapshotDigest: legacy.sourceSnapshotDigest, corpusVersion: legacy.corpusVersion,
                    corpusDigest: legacy.corpusDigest, canonDigest: canonDigest,
                    packageDigest: candidate.packageDigest, indexDigest: candidate.indexDigest,
                    compatibility: CorpusManifestCompatibility(corpusSchema: reading.schemaVersion,
                        nativeConsumer: 1, webConsumer: 1), status: "approved",
                    candidateBinding: ProductionCandidateIdentity(schemaVersion: "patribible.production-candidate-binding.v1",
                        translationID: legacy.editionId, candidateManifestDigest: candidate.candidateManifestDigest,
                        corpusManifestDigest: candidate.corpusDigest, corpusDigest: candidate.corpusDigest,
                        canonDigest: canonDigest, indexDigest: candidate.indexDigest,
                        packageDigest: candidate.packageDigest, translationDetailsDigest: candidate.translationDetailsDigest,
                        status: "approved", testOnlyProjection: false)),
                readingContent: CanonicalReadingContentIdentity(catalogID: catalogID,
                    schemaVersion: reading.schemaVersion, contentDigest: registered.contentDigest,
                    compressedDigest: artifact.compressedDigest, compressedBytes: artifact.compressedBytes,
                    expandedBytes: artifact.expandedBytes)), artifactReleaseDigest: candidate.artifactReleaseDigest))
    }
}

private struct CanonicalReadingDocument: Decodable {
    let schemaVersion: String
    let canon: CorpusCanon
    let books: [CorpusBook]
}
