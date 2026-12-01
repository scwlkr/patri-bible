/// Exact reading-object fingerprints, distinct from the archived legacy corpus provenance.
public struct CanonicalReadingContentIdentity: Equatable, Sendable {
    public let catalogID: String
    public let schemaVersion: String
    public let contentDigest: String
    public let compressedDigest: String
    public let compressedBytes: Int
    public let expandedBytes: Int
}
