public struct CanonicalReadingResource: Sendable {
    public let catalogID: String
    public let translationID: String
    public let fileName: String
}

public extension NativeCorpusReader {
    static func canonicalReadingResource(catalogID: String) -> CanonicalReadingResource? {
        guard let entry = CanonicalReadingRegistry.resolve(catalogID),
              let artifact = CanonicalReadingRegistry.artifact(catalogID) else { return nil }
        return CanonicalReadingResource(catalogID: catalogID, translationID: entry.legacyIdentity.editionId,
            fileName: "\(artifact.compressedDigest).json.gz")
    }
}
