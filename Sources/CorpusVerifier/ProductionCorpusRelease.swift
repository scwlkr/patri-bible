import Foundation

public enum ProductionCorpusRelease {
    public static let keyID = "patribible-corpus-release-p256-v1"
    public static let publicKeyPEM = """
    -----BEGIN PUBLIC KEY-----
    MFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAEQpGhl5Rq4XF+NoEYEQhCH50T6zAX
    Ffl1BrqgIM7zBftkkzRR7ycsE9AnVKqO41535qL2jV4akZ4izCvJPkUtoQ==
    -----END PUBLIC KEY-----
    """

    public static func verify(
        manifest: Data,
        approval: Data
    ) -> CorpusReleaseManifestVerificationResult {
        CorpusVerifier.verifyCorpusReleaseManifest(
            manifest: manifest,
            approval: approval,
            publicKeyPEM: publicKeyPEM,
            expectedKeyID: keyID
        )
    }
}
