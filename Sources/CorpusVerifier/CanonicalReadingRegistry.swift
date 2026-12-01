import Foundation

enum CanonicalReadingRegistry {
    static let digest = "10b2499df0348aa0950dd60409f55c9fd44a1c08b268c81628e4ef2947d4621b"

    struct Artifact {
        let compressedDigest: String
        let compressedBytes: Int
        let expandedBytes: Int
    }

    struct Registry: Decodable { let editions: [Entry] }
    struct Entry: Decodable {
        let catalogId: String
        let contentDigest: String
        let legacyIdentity: LegacyIdentity
        let canon: CorpusCanon
        let source: Source
    }
    struct LegacyIdentity: Decodable {
        let editionId: String
        let name: String
        let edition: String
        let rightsNotice: String
        let corpusVersion: String
        let corpusDigest: String
        let sourceSnapshotDigest: String
        let artifactReleaseDigest: String
        let releaseManifestDigest: String
    }
    struct Source: Decodable {
        let officialSource: String
        let sourceDate: String
    }

    static func resolve(_ id: String) -> Entry? {
        guard let url = Bundle.module.url(forResource: "bible-library", withExtension: "json"),
              let raw = try? Data(contentsOf: url), CorpusVerifier.sha256(raw) == digest else { return nil }
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return (try? decoder.decode(Registry.self, from: raw))?.editions.first { $0.catalogId == id }
    }

    static func artifact(_ id: String) -> Artifact? {
        switch id {
        case "1001":
            Artifact(compressedDigest: "be936ff4408d8e43c7f5b287b231b929c11ad6b2d695936062e62e2e5e37c24b",
                     compressedBytes: 1_804_351, expandedBytes: 13_344_937)
        case "1002":
            Artifact(compressedDigest: "14af911e46b68b1d21ba1b0a9afcc7f4d1409d564da846ff7803dac8438fd511",
                     compressedBytes: 1_788_356, expandedBytes: 13_597_026)
        case "1003":
            Artifact(compressedDigest: "9d73d06c2a75022aca325cc410367f4774b3942fd3a61261a50abadf1e29892a",
                     compressedBytes: 1_988_074, expandedBytes: 14_195_614)
        default: nil
        }
    }
}
