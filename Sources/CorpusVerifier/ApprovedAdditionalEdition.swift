import Foundation

/// The exact WLK-48 publications already approved for the next native library update.
/// Permanent identities stay aligned with config/bible-library.json.
public enum ApprovedAdditionalEdition: String, CaseIterable, Sendable {
    case asv = "asv-1901"
    case fbv = "fbv-ebible-20260808"
    case douayRheims = "dra-1899"

    public static let publicationApprovalDigest = "ea23c7579c17086bd8524903f7e292ed40ded31aef7e5d39caad3436e5fd44cc"

    public var catalogID: String {
        switch self { case .asv: "1004"; case .fbv: "1005"; case .douayRheims: "1006" }
    }

    public var name: String {
        switch self {
        case .asv: "American Standard Version"
        case .fbv: "Free Bible Version"
        case .douayRheims: "Douay–Rheims"
        }
    }

    public var edition: String {
        switch self {
        case .asv: "1901; eBible source snapshot dated 2026-08-08"
        case .fbv: "eBible source snapshot dated 2026-08-08; numbered revision unconfirmed"
        case .douayRheims: "American Edition of 1899 (Challoner revision)"
        }
    }

    public var manifestDigest: String {
        switch self {
        case .asv: "ada11bfc447f83faf88ec07a7914149b61f5c251c38c138f88391050a84bedf9"
        case .fbv: "77b68c35e98e1330e409e8fd63f6746e12d4291740aed77c4268a1f41e620293"
        case .douayRheims: "806f04275fd3e6c6f8a15d8d165a95648cbfd60f07e6ca7632c5c40d857e21a3"
        }
    }

    public var corpusDigest: String {
        switch self {
        case .asv: "d62dd99ba4b1027e1e528b21959f30fb02f50debdc9ade4aa8172461029480fe"
        case .fbv: "93e9146ddc42c47e5ef68eff3686376ea6aab50d32c4518051b5e5bbf004554d"
        case .douayRheims: "306eb47c5ed42d7dda7268e6fdfa7001273c54003bbaa5b30d34d777fb64bfe3"
        }
    }

    public var artifactReleaseDigest: String {
        switch self {
        case .asv: "3affd18ca02355ce9ca6d65b207563e0d02fe7237e8622575c2ff3c41ef5cdcb"
        case .fbv: "6745483ca7cede500d614c3132957d9e9ba1a25019d581efb115ee2d637d088e"
        case .douayRheims: "982b711c3e9e190f86cc77f39a21dc1c225b89d904efb6f1214c9d22fecc1439"
        }
    }

    public static func matching(manifestDigest: String) -> Self? {
        allCases.first { $0.manifestDigest == manifestDigest }
    }
}
