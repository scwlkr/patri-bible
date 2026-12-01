import CryptoKit
import CoreFoundation
import Foundation

public struct CorpusVerificationResult: Codable, Equatable, Sendable {
    public let accepted: Bool
    public let code: String
    public let identities: [String: String]?

    public init(accepted: Bool, code: String, identities: [String: String]? = nil) {
        self.accepted = accepted
        self.code = code
        self.identities = identities
    }
}

public struct SignedCorpusManifestStatus: Codable, Equatable, Sendable {
    public let keyID: String
    public let manifestID: String
    public let manifestDigest: String
    public let corpusVersion: String
    public let corpusDigest: String
    public let packageDigest: String
    public let indexDigest: String
    public let status: String
}

public struct CorpusManifestStatusVerificationResult: Codable, Equatable, Sendable {
    public let accepted: Bool
    public let code: String
    public let status: SignedCorpusManifestStatus?

    public init(accepted: Bool, code: String, status: SignedCorpusManifestStatus? = nil) {
        self.accepted = accepted
        self.code = code
        self.status = status
    }
}

public struct CorpusReleaseManifestTranslationStatus: Codable, Equatable, Sendable {
    public let translationID: String
    public let candidateManifestDigest: String
    public let corpusEvidenceRecordDigest: String
    public let clearancePacketDigest: String
    public let corpusVersion: String
    public let corpusDigest: String
    public let indexDigest: String
    public let packageDigest: String
    public let translationDetailsDigest: String
    /// Canonical digest of this translation member in the verified signed release.
    public var artifactReleaseDigest: String {
        let fields = ["translationId": translationID,
                      "candidateManifestDigest": candidateManifestDigest,
                      "corpusEvidenceRecordDigest": corpusEvidenceRecordDigest,
                      "clearancePacketDigest": clearancePacketDigest,
                      "corpusVersion": corpusVersion, "corpusDigest": corpusDigest,
                      "indexDigest": indexDigest, "packageDigest": packageDigest,
                      "translationDetailsDigest": translationDetailsDigest]
        let data = try! JSONSerialization.data(withJSONObject: fields, options: [.sortedKeys, .withoutEscapingSlashes])
        return CorpusVerifier.sha256(data)
    }

}

public struct SignedCorpusReleaseManifestStatus: Codable, Equatable, Sendable {
    public let keyID: String
    public let releaseID: String
    public let manifestDigest: String
    public let payloadDigest: String
    public let translations: [CorpusReleaseManifestTranslationStatus]
}

public struct CorpusReleaseManifestVerificationResult: Codable, Equatable, Sendable {
    public let accepted: Bool
    public let code: String
    public let release: SignedCorpusReleaseManifestStatus?

    public init(
        accepted: Bool,
        code: String,
        release: SignedCorpusReleaseManifestStatus? = nil
    ) {
        self.accepted = accepted
        self.code = code
        self.release = release
    }
}

private struct VerificationFailure: Error {
    let code: String
}

public enum CorpusVerifier {
    public static func verify(
        manifest: Data,
        package: Data,
        publicKeyPEM: String,
        expectedKeyID: String? = nil
    ) -> CorpusVerificationResult {
        do {
            return try verifyOrThrow(
                manifest: manifest,
                package: package,
                publicKeyPEM: publicKeyPEM,
                expectedKeyID: expectedKeyID
            )
        } catch let failure as VerificationFailure {
            return CorpusVerificationResult(accepted: false, code: failure.code)
        } catch {
            return CorpusVerificationResult(accepted: false, code: "MANIFEST_STRUCTURE_INVALID")
        }
    }

    private static func verifyOrThrow(
        manifest: Data,
        package packageData: Data,
        publicKeyPEM: String,
        expectedKeyID: String?
    ) throws -> CorpusVerificationResult {
        let envelope = try object(manifest, code: "MANIFEST_STRUCTURE_INVALID")
        guard
            hasExactKeys(envelope, ["schemaVersion", "signedPayload", "signature"]),
            string(envelope, "schemaVersion") == "patribible.signed-release-manifest.v1",
            let signedPayloadValue = string(envelope, "signedPayload"),
            let signatureObject = envelope["signature"] as? [String: Any],
            hasExactKeys(signatureObject, ["algorithm", "format", "keyId", "value"]),
            string(signatureObject, "algorithm") == "ES256",
            string(signatureObject, "format") == "ieee-p1363",
            let signatureKeyID = string(signatureObject, "keyId"),
            !signatureKeyID.isEmpty,
            let signatureValue = string(signatureObject, "value")
        else {
            throw VerificationFailure(code: "MANIFEST_STRUCTURE_INVALID")
        }
        guard try canonicalData(envelope) == manifest else {
            throw VerificationFailure(code: "MANIFEST_NONDETERMINISTIC_BYTES")
        }
        if let expectedKeyID, signatureKeyID != expectedKeyID {
            throw VerificationFailure(code: "TRUST_KEY_MISMATCH")
        }
        guard
            let signedPayload = Data(base64Encoded: signedPayloadValue),
            let signatureData = Data(base64Encoded: signatureValue),
            signatureData.count == 64
        else {
            throw VerificationFailure(code: "MANIFEST_STRUCTURE_INVALID")
        }
        do {
            let publicKey = try P256.Signing.PublicKey(pemRepresentation: publicKeyPEM)
            let signature = try P256.Signing.ECDSASignature(rawRepresentation: signatureData)
            guard publicKey.isValidSignature(signature, for: signedPayload) else {
                throw VerificationFailure(code: "BAD_SIGNATURE")
            }
        } catch let failure as VerificationFailure {
            throw failure
        } catch {
            throw VerificationFailure(code: "BAD_SIGNATURE")
        }

        let payload = try object(signedPayload, code: "MANIFEST_STRUCTURE_INVALID")
        guard try canonicalData(payload) == signedPayload else {
            throw VerificationFailure(code: "MANIFEST_NONDETERMINISTIC_BYTES")
        }
        let manifestKeys: Set<String> = [
            "schemaVersion", "manifestId", "sourceSnapshotDigest", "corpusVersion", "corpusDigest",
            "canonDigest", "packageDigest", "indexDigest", "compatibility", "status", "warnings",
        ]
        guard
            hasExactKeys(payload, manifestKeys)
                || hasExactKeys(payload, manifestKeys.union(["candidateBinding"])),
            string(payload, "schemaVersion") == "patribible.release-manifest.v1",
            let sourceSnapshotDigest = digest(payload, "sourceSnapshotDigest"),
            let corpusVersion = string(payload, "corpusVersion"), !corpusVersion.isEmpty,
            let corpusDigest = digest(payload, "corpusDigest"),
            let canonDigest = digest(payload, "canonDigest"),
            let packageDigest = digest(payload, "packageDigest"),
            let indexDigest = digest(payload, "indexDigest"),
            !(string(payload, "manifestId") ?? "").isEmpty,
            let status = string(payload, "status"),
            ["approved", "withdrawn", "quarantined"].contains(status),
            let warnings = payload["warnings"] as? [String]
        else {
            throw VerificationFailure(code: "MANIFEST_STRUCTURE_INVALID")
        }
        guard status == "approved" else {
            throw VerificationFailure(code: "STATUS_NOT_APPROVED")
        }
        guard let compatibility = payload["compatibility"] as? [String: Any],
            hasExactKeys(compatibility, ["corpusSchema", "nativeConsumer", "webConsumer"]),
            string(compatibility, "corpusSchema") == "patribible.corpus.v1",
            integer(compatibility, "nativeConsumer") == 1,
            integer(compatibility, "webConsumer") == 1
        else {
            throw VerificationFailure(code: "COMPATIBILITY_MISMATCH")
        }
        guard warnings.isEmpty else { throw VerificationFailure(code: "WARNINGS_PRESENT") }
        if let binding = payload["candidateBinding"] as? [String: Any] {
            guard
                hasExactKeys(binding, [
                    "schemaVersion", "translationId", "candidateManifestDigest", "corpusManifestDigest",
                    "corpusDigest", "canonDigest", "indexDigest", "packageDigest",
                    "translationDetailsDigest", "status", "testOnlyProjection",
                ]),
                string(binding, "schemaVersion") == "patribible.production-candidate-binding.v1",
                !(string(binding, "translationId") ?? "").isEmpty,
                [
                    "candidateManifestDigest", "corpusManifestDigest", "corpusDigest", "canonDigest",
                    "indexDigest", "packageDigest", "translationDetailsDigest",
                ].allSatisfy({ digest(binding, $0) != nil }),
                string(binding, "status") == "quarantined",
                (binding["testOnlyProjection"] as? Bool) == true
            else {
                throw VerificationFailure(code: "MANIFEST_STRUCTURE_INVALID")
            }
        } else if payload.keys.contains("candidateBinding") {
            throw VerificationFailure(code: "MANIFEST_STRUCTURE_INVALID")
        }
        guard sha256(packageData) == packageDigest else {
            throw VerificationFailure(code: "PACKAGE_DIGEST_MISMATCH")
        }

        let package = try object(packageData, code: "PACKAGE_STRUCTURE_INVALID")
        guard
            hasExactKeys(package, ["schemaVersion", "corpusVersion", "corpusBytes", "indexBytes"]),
            string(package, "schemaVersion") == "patribible.corpus-package.v1",
            string(package, "corpusVersion") == corpusVersion,
            let corpusBytesValue = string(package, "corpusBytes"),
            let indexBytesValue = string(package, "indexBytes")
        else {
            throw VerificationFailure(code: "PACKAGE_STRUCTURE_INVALID")
        }
        guard try canonicalData(package) == packageData else {
            throw VerificationFailure(code: "NONDETERMINISTIC_BYTES")
        }
        guard
            let corpusBytes = Data(base64Encoded: corpusBytesValue),
            let indexBytes = Data(base64Encoded: indexBytesValue)
        else {
            throw VerificationFailure(code: "PACKAGE_STRUCTURE_INVALID")
        }
        guard sha256(corpusBytes) == corpusDigest else {
            throw VerificationFailure(code: "CORPUS_DIGEST_MISMATCH")
        }
        guard sha256(indexBytes) == indexDigest else {
            throw VerificationFailure(code: "INDEX_DIGEST_MISMATCH")
        }

        let corpusObject = try object(corpusBytes, code: "CORPUS_STRUCTURE_INVALID")
        let indexObject = try object(indexBytes, code: "INDEX_REFERENCE_INVALID")
        guard try canonicalData(corpusObject) == corpusBytes, try canonicalData(indexObject) == indexBytes else {
            throw VerificationFailure(code: "NONDETERMINISTIC_BYTES")
        }
        guard
            string(corpusObject, "corpusVersion") == corpusVersion,
            string(corpusObject, "sourceSnapshotDigest") == sourceSnapshotDigest
        else {
            throw VerificationFailure(code: "CORPUS_REFERENCE_INVALID")
        }
        let corpusValidation = try validateCorpus(corpusObject)
        guard
            let canonObject = corpusObject["canon"] as? [String: Any],
            sha256(try canonicalData(canonObject)) == canonDigest
        else {
            throw VerificationFailure(code: "CANON_INVALID")
        }
        try validateIndex(
            indexObject,
            corpusVersion: corpusVersion,
            corpusDigest: corpusDigest,
            validation: corpusValidation
        )

        return CorpusVerificationResult(
            accepted: true,
            code: "ACCEPTED",
            identities: [
                "sourceSnapshotDigest": sourceSnapshotDigest,
                "corpusDigest": corpusDigest,
                "canonDigest": canonDigest,
                "indexDigest": indexDigest,
                "packageDigest": packageDigest,
                "manifestPayloadDigest": sha256(signedPayload),
                "manifestDigest": sha256(manifest),
            ]
        )
    }

    public static func verifySignedManifestStatus(
        manifest: Data,
        publicKeyPEM: String,
        expectedKeyID: String
    ) -> CorpusManifestStatusVerificationResult {
        do {
            let envelope = try object(manifest, code: "MANIFEST_STRUCTURE_INVALID")
            guard
                hasExactKeys(envelope, ["schemaVersion", "signedPayload", "signature"]),
                string(envelope, "schemaVersion") == "patribible.signed-release-manifest.v1",
                let signedPayloadValue = string(envelope, "signedPayload"),
                let signatureObject = envelope["signature"] as? [String: Any],
                hasExactKeys(signatureObject, ["algorithm", "format", "keyId", "value"]),
                string(signatureObject, "algorithm") == "ES256",
                string(signatureObject, "format") == "ieee-p1363",
                let signatureKeyID = string(signatureObject, "keyId"),
                !signatureKeyID.isEmpty,
                let signatureValue = string(signatureObject, "value")
            else {
                throw VerificationFailure(code: "MANIFEST_STRUCTURE_INVALID")
            }
            guard try canonicalData(envelope) == manifest else {
                throw VerificationFailure(code: "MANIFEST_NONDETERMINISTIC_BYTES")
            }
            guard signatureKeyID == expectedKeyID else {
                throw VerificationFailure(code: "TRUST_KEY_MISMATCH")
            }
            guard
                let signedPayload = Data(base64Encoded: signedPayloadValue),
                let signatureData = Data(base64Encoded: signatureValue),
                signatureData.count == 64
            else {
                throw VerificationFailure(code: "MANIFEST_STRUCTURE_INVALID")
            }
            do {
                let publicKey = try P256.Signing.PublicKey(pemRepresentation: publicKeyPEM)
                let signature = try P256.Signing.ECDSASignature(rawRepresentation: signatureData)
                guard publicKey.isValidSignature(signature, for: signedPayload) else {
                    throw VerificationFailure(code: "BAD_SIGNATURE")
                }
            } catch let failure as VerificationFailure {
                throw failure
            } catch {
                throw VerificationFailure(code: "BAD_SIGNATURE")
            }

            let payload = try object(signedPayload, code: "MANIFEST_STRUCTURE_INVALID")
            guard try canonicalData(payload) == signedPayload else {
                throw VerificationFailure(code: "MANIFEST_NONDETERMINISTIC_BYTES")
            }
            let manifestKeys: Set<String> = [
                "schemaVersion", "manifestId", "sourceSnapshotDigest", "corpusVersion", "corpusDigest",
                "canonDigest", "packageDigest", "indexDigest", "compatibility", "status", "warnings",
            ]
            guard
                hasExactKeys(payload, manifestKeys)
                    || hasExactKeys(payload, manifestKeys.union(["candidateBinding"])),
                string(payload, "schemaVersion") == "patribible.release-manifest.v1",
                let manifestID = string(payload, "manifestId"), !manifestID.isEmpty,
                digest(payload, "sourceSnapshotDigest") != nil,
                let corpusVersion = string(payload, "corpusVersion"), !corpusVersion.isEmpty,
                let corpusDigest = digest(payload, "corpusDigest"),
                digest(payload, "canonDigest") != nil,
                let packageDigest = digest(payload, "packageDigest"),
                let indexDigest = digest(payload, "indexDigest"),
                let status = string(payload, "status"),
                ["approved", "withdrawn", "quarantined"].contains(status),
                let warnings = payload["warnings"] as? [String]
            else {
                throw VerificationFailure(code: "MANIFEST_STRUCTURE_INVALID")
            }
            guard let compatibility = payload["compatibility"] as? [String: Any],
                hasExactKeys(compatibility, ["corpusSchema", "nativeConsumer", "webConsumer"]),
                string(compatibility, "corpusSchema") == "patribible.corpus.v1",
                integer(compatibility, "nativeConsumer") == 1,
                integer(compatibility, "webConsumer") == 1
            else {
                throw VerificationFailure(code: "COMPATIBILITY_MISMATCH")
            }
            guard warnings.isEmpty else { throw VerificationFailure(code: "WARNINGS_PRESENT") }
            if let binding = payload["candidateBinding"] as? [String: Any] {
                guard
                    hasExactKeys(binding, [
                        "schemaVersion", "translationId", "candidateManifestDigest", "corpusManifestDigest",
                        "corpusDigest", "canonDigest", "indexDigest", "packageDigest",
                        "translationDetailsDigest", "status", "testOnlyProjection",
                    ]),
                    string(binding, "schemaVersion") == "patribible.production-candidate-binding.v1",
                    !(string(binding, "translationId") ?? "").isEmpty,
                    [
                        "candidateManifestDigest", "corpusManifestDigest", "corpusDigest", "canonDigest",
                        "indexDigest", "packageDigest", "translationDetailsDigest",
                    ].allSatisfy({ digest(binding, $0) != nil }),
                    string(binding, "status") == "quarantined",
                    (binding["testOnlyProjection"] as? Bool) == true
                else {
                    throw VerificationFailure(code: "MANIFEST_STRUCTURE_INVALID")
                }
            } else if payload.keys.contains("candidateBinding") {
                throw VerificationFailure(code: "MANIFEST_STRUCTURE_INVALID")
            }
            return CorpusManifestStatusVerificationResult(
                accepted: true,
                code: "ACCEPTED",
                status: SignedCorpusManifestStatus(
                    keyID: signatureKeyID,
                    manifestID: manifestID,
                    manifestDigest: sha256(manifest),
                    corpusVersion: corpusVersion,
                    corpusDigest: corpusDigest,
                    packageDigest: packageDigest,
                    indexDigest: indexDigest,
                    status: status
                )
            )
        } catch let failure as VerificationFailure {
            return CorpusManifestStatusVerificationResult(accepted: false, code: failure.code)
        } catch {
            return CorpusManifestStatusVerificationResult(
                accepted: false,
                code: "MANIFEST_STRUCTURE_INVALID"
            )
        }
    }

    private struct CorpusValidation {
        let references: Set<String>
        let expectedPostings: [String: Set<String>]
    }

    private static func validVersePresentation(_ value: Any?) -> Bool {
        guard let value else { return true }
        guard
            let presentation = value as? [String: Any],
            hasExactKeys(presentation, ["blocks", "headings", "footnotes"]),
            let blocks = presentation["blocks"] as? [[String: Any]],
            blocks.allSatisfy({ block in
                guard
                    hasExactKeys(block, ["style", "level", "paragraphStart", "text"]),
                    let style = string(block, "style"),
                    ["prose", "poetry", "list"].contains(style),
                    block["paragraphStart"] is Bool,
                    !(string(block, "text") ?? "").isEmpty
                else { return false }
                if style == "prose" { return block["level"] is NSNull }
                return (1...3).contains(integer(block, "level") ?? 0)
            }),
            let headings = presentation["headings"] as? [[String: Any]],
            headings.allSatisfy({ heading in
                hasExactKeys(heading, ["level", "kind", "text"])
                    && (1...3).contains(integer(heading, "level") ?? 0)
                    && ["heading", "reference"].contains(string(heading, "kind") ?? "")
                    && !(string(heading, "text") ?? "").isEmpty
            }),
            let footnotes = presentation["footnotes"] as? [[String: Any]],
            footnotes.allSatisfy({ footnote in
                hasExactKeys(footnote, ["caller", "reference", "text"])
                    && ["caller", "reference", "text"].allSatisfy({
                        !(string(footnote, $0) ?? "").isEmpty
                    })
            })
        else {
            return false
        }
        return true
    }

    private static func validateCorpus(_ corpusObject: [String: Any]) throws -> CorpusValidation {
        let baseKeys: Set<String> = [
            "schemaVersion", "corpusVersion", "sourceSnapshotDigest", "translation", "canon", "warnings", "books",
        ]
        guard
            hasExactKeys(corpusObject, baseKeys)
                || hasExactKeys(corpusObject, baseKeys.union(["allowedVerseGaps"])),
            string(corpusObject, "schemaVersion") == "patribible.corpus.v1",
            !(string(corpusObject, "corpusVersion") ?? "").isEmpty,
            digest(corpusObject, "sourceSnapshotDigest") != nil,
            let translation = corpusObject["translation"] as? [String: Any],
            hasExactKeys(translation, [
                "id", "name", "edition", "rightsNotice", "requiredNotice", "officialSource", "sourceDate",
            ]),
            [
                "id", "name", "edition", "rightsNotice", "requiredNotice", "officialSource", "sourceDate",
            ].allSatisfy({ !(string(translation, $0) ?? "").isEmpty }),
            let corpusWarnings = corpusObject["warnings"] as? [Any],
            let canonObject = corpusObject["canon"] as? [String: Any],
            hasExactKeys(canonObject, ["id", "bookIds"]),
            let canonID = string(canonObject, "id"),
            let canon = ScriptureCanon.bookIDs(for: canonID),
            let oldTestamentCount = ScriptureCanon.oldTestamentCount(for: canonID),
            let bookIDs = canonObject["bookIds"] as? [String],
            let books = corpusObject["books"] as? [[String: Any]]
        else {
            throw VerificationFailure(code: "CORPUS_STRUCTURE_INVALID")
        }
        guard corpusWarnings.isEmpty else { throw VerificationFailure(code: "WARNINGS_PRESENT") }
        guard bookIDs == canon, books.count == canon.count else {
            throw VerificationFailure(code: "CANON_INVALID")
        }

        let allowedVerseGaps = corpusObject["allowedVerseGaps"] as? [[String: Any]] ?? []
        var unusedVerseGaps = Set<String>()
        for gap in allowedVerseGaps {
            guard
                hasExactKeys(gap, ["bookId", "chapter", "afterVerse", "beforeVerse"]),
                let bookID = string(gap, "bookId"),
                let chapter = integer(gap, "chapter"), chapter > 0,
                let afterVerse = integer(gap, "afterVerse"), afterVerse > 0,
                let beforeVerse = integer(gap, "beforeVerse"), beforeVerse > afterVerse + 1,
                unusedVerseGaps.insert("\(bookID).\(chapter):\(afterVerse):\(beforeVerse)").inserted
            else {
                throw VerificationFailure(code: "CORPUS_STRUCTURE_INVALID")
            }
        }

        var references = Set<String>()
        var expectedPostings: [String: Set<String>] = [:]
        for (bookIndex, book) in books.enumerated() {
            guard hasExactKeys(book, ["id", "name", "order", "testament", "chapters"]),
                  string(book, "id") == canon[bookIndex] else {
                throw VerificationFailure(code: "CANON_INVALID")
            }
            let expectedTestament = bookIndex < oldTestamentCount ? "OT" : "NT"
            guard
                integer(book, "order") == bookIndex + 1,
                string(book, "testament") == expectedTestament,
                let chapters = book["chapters"] as? [[String: Any]],
                !chapters.isEmpty
            else {
                throw VerificationFailure(code: "CORPUS_STRUCTURE_INVALID")
            }
            for (chapterIndex, chapter) in chapters.enumerated() {
                guard
                    hasExactKeys(chapter, ["number", "verses"]),
                    integer(chapter, "number") == chapterIndex + 1,
                    let verses = chapter["verses"] as? [[String: Any]],
                    !verses.isEmpty
                else {
                    throw VerificationFailure(code: "CORPUS_STRUCTURE_INVALID")
                }
                var priorVerseNumber = 0
                for (verseIndex, verse) in verses.enumerated() {
                    let verseNumber = integer(verse, "number")
                    let presentation = verse["presentation"] as? [String: Any]
                    let footnotes = presentation?["footnotes"] as? [[String: Any]]
                    let blocks = presentation?["blocks"] as? [[String: Any]]
                    guard
                        hasExactKeys(verse, ["number", "text"])
                            || hasExactKeys(verse, ["number", "text", "presentation"]),
                        verseNumber != nil,
                        verseIndex == 0
                            ? verseNumber == 1
                            : verseNumber == priorVerseNumber + 1
                                || unusedVerseGaps.remove(
                                    "\(canon[bookIndex]).\(chapterIndex + 1):\(priorVerseNumber):\(verseNumber!)"
                                ) != nil,
                        let text = string(verse, "text"),
                        validVersePresentation(verse["presentation"]),
                        blocks?.compactMap({ string($0, "text") }).joined(separator: " ") == nil
                            || blocks?.compactMap({ string($0, "text") }).joined(separator: " ") == text,
                        !text.isEmpty || !(footnotes ?? []).isEmpty
                    else {
                        throw VerificationFailure(code: "CORPUS_STRUCTURE_INVALID")
                    }
                    priorVerseNumber = verseNumber!
                    let reference = "\(canon[bookIndex]).\(chapterIndex + 1).\(verseNumber!)"
                    guard references.insert(reference).inserted else {
                        throw VerificationFailure(code: "CORPUS_REFERENCE_INVALID")
                    }
                    for token in Set(SearchLexicon.tokens(text)) {
                        expectedPostings[token, default: []].insert(reference)
                    }
                }
            }
        }
        guard unusedVerseGaps.isEmpty else {
            throw VerificationFailure(code: "CORPUS_STRUCTURE_INVALID")
        }
        return CorpusValidation(references: references, expectedPostings: expectedPostings)
    }

    private static func validateIndex(
        _ indexObject: [String: Any],
        corpusVersion: String,
        corpusDigest: String,
        validation: CorpusValidation
    ) throws {
        guard
            hasExactKeys(indexObject, ["schemaVersion", "corpusVersion", "corpusDigest", "postings"]),
            string(indexObject, "schemaVersion") == "patribible.search-index.v1",
            string(indexObject, "corpusVersion") == corpusVersion,
            string(indexObject, "corpusDigest") == corpusDigest
        else {
            throw VerificationFailure(code: "INDEX_BINDING_INVALID")
        }
        guard let postings = indexObject["postings"] as? [String: Any] else {
            throw VerificationFailure(code: "INDEX_REFERENCE_INVALID")
        }
        guard Set(postings.keys) == Set(validation.expectedPostings.keys) else {
            throw VerificationFailure(code: "INDEX_REFERENCE_INVALID")
        }
        for (token, rawReferences) in postings {
            guard
                SearchLexicon.tokens(token) == [token],
                let postingReferences = rawReferences as? [String],
                !postingReferences.isEmpty,
                postingReferences.allSatisfy({ validation.references.contains($0) }),
                postingReferences == validation.expectedPostings[token]?.sorted()
            else {
                throw VerificationFailure(code: "INDEX_REFERENCE_INVALID")
            }
        }
    }

    private static func object(_ data: Data, code: String) throws -> [String: Any] {
        do {
            guard let value = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                throw VerificationFailure(code: code)
            }
            return value
        } catch let failure as VerificationFailure {
            throw failure
        } catch {
            throw VerificationFailure(code: code)
        }
    }

    private static func canonicalData(_ object: [String: Any]) throws -> Data {
        try canonicalJSONData(object)
    }

    private static func canonicalJSONData(_ value: Any) throws -> Data {
        #if canImport(ObjectiveC)
        // Verification also runs on async worker threads. Drain Foundation's
        // per-value serialization intermediates before processing the next value.
        return try autoreleasepool { try canonicalJSONValueData(value) }
        #else
        return try canonicalJSONValueData(value)
        #endif
    }

    private static func canonicalJSONValueData(_ value: Any) throws -> Data {
        if value is NSNull { return Data("null".utf8) }
        if let string = value as? String {
            return try JSONSerialization.data(
                withJSONObject: string,
                options: [.fragmentsAllowed, .withoutEscapingSlashes]
            )
        }
        if let number = value as? NSNumber {
            if CFGetTypeID(number) == CFBooleanGetTypeID() {
                return Data((number.boolValue ? "true" : "false").utf8)
            }
            let double = number.doubleValue
            guard double.isFinite else {
                throw VerificationFailure(code: "NONDETERMINISTIC_BYTES")
            }
            return try JSONSerialization.data(withJSONObject: number, options: [.fragmentsAllowed])
        }
        if let array = value as? [Any] {
            var data = Data("[".utf8)
            for (index, member) in array.enumerated() {
                if index > 0 { data.append(Data(",".utf8)) }
                data.append(try canonicalJSONData(member))
            }
            data.append(Data("]".utf8))
            return data
        }
        if let dictionary = value as? [String: Any] {
            let keys = dictionary.keys.sorted { left, right in
                let leftIndex = javascriptArrayIndex(left)
                let rightIndex = javascriptArrayIndex(right)
                if let leftIndex, let rightIndex { return leftIndex < rightIndex }
                if leftIndex != nil { return true }
                if rightIndex != nil { return false }
                return Array(left.utf16).lexicographicallyPrecedes(Array(right.utf16))
            }
            var data = Data("{".utf8)
            for (index, key) in keys.enumerated() {
                if index > 0 { data.append(Data(",".utf8)) }
                data.append(try canonicalJSONData(key))
                data.append(Data(":".utf8))
                data.append(try canonicalJSONData(dictionary[key]!))
            }
            data.append(Data("}".utf8))
            return data
        }
        throw VerificationFailure(code: "NONDETERMINISTIC_BYTES")
    }

    private static func javascriptArrayIndex(_ key: String) -> UInt32? {
        guard !key.isEmpty, key == "0" || key.first != "0", key.allSatisfy(\.isNumber) else {
            return nil
        }
        guard let value = UInt64(key), value <= UInt64(UInt32.max) - 1 else { return nil }
        return UInt32(value)
    }

    private static func string(_ object: [String: Any], _ key: String) -> String? {
        object[key] as? String
    }

    private static func integer(_ object: [String: Any], _ key: String) -> Int? {
        guard let number = object[key] as? NSNumber,
              CFGetTypeID(number) != CFBooleanGetTypeID() else {
            return nil
        }
        let value = number.doubleValue
        guard value.isFinite, value.rounded(.towardZero) == value,
              value >= Double(Int.min), value <= Double(Int.max) else {
            return nil
        }
        return Int(value)
    }

    private static func hasExactKeys(_ object: [String: Any], _ keys: Set<String>) -> Bool {
        Set(object.keys) == keys
    }

    private static func digest(_ object: [String: Any], _ key: String) -> String? {
        guard let value = string(object, key), value.utf8.count == 64,
              value.utf8.allSatisfy({ byte in
                  (0x30...0x39).contains(byte) || (0x61...0x66).contains(byte)
              }) else {
            return nil
        }
        return value
    }

    public static func verifyCorpusReleaseManifest(
        manifest: Data,
        approval: Data?,
        publicKeyPEM: String,
        expectedKeyID: String
    ) -> CorpusReleaseManifestVerificationResult {
        do {
            let envelope = try object(manifest, code: "MANIFEST_STRUCTURE_INVALID")
            guard
                hasExactKeys(envelope, ["schemaVersion", "signedPayload", "signature"]),
                string(envelope, "schemaVersion") == "patribible.signed-corpus-release-manifest.v1",
                let signedPayloadValue = string(envelope, "signedPayload"),
                let signatureObject = envelope["signature"] as? [String: Any],
                hasExactKeys(signatureObject, ["algorithm", "format", "keyId", "value"]),
                string(signatureObject, "algorithm") == "ES256",
                string(signatureObject, "format") == "ieee-p1363",
                let keyID = string(signatureObject, "keyId"),
                !keyID.isEmpty,
                let signatureValue = string(signatureObject, "value")
            else {
                throw VerificationFailure(code: "MANIFEST_STRUCTURE_INVALID")
            }
            guard try canonicalData(envelope) == manifest else {
                throw VerificationFailure(code: "MANIFEST_NONDETERMINISTIC_BYTES")
            }
            guard keyID == expectedKeyID else {
                throw VerificationFailure(code: "TRUST_KEY_MISMATCH")
            }
            guard
                let signedPayload = Data(base64Encoded: signedPayloadValue),
                signedPayload.base64EncodedString() == signedPayloadValue,
                let signatureData = Data(base64Encoded: signatureValue),
                signatureData.base64EncodedString() == signatureValue,
                signatureData.count == 64
            else {
                throw VerificationFailure(code: "MANIFEST_STRUCTURE_INVALID")
            }
            do {
                let publicKey = try P256.Signing.PublicKey(pemRepresentation: publicKeyPEM)
                let signature = try P256.Signing.ECDSASignature(rawRepresentation: signatureData)
                guard publicKey.isValidSignature(signature, for: signedPayload) else {
                    throw VerificationFailure(code: "BAD_SIGNATURE")
                }
            } catch let failure as VerificationFailure {
                throw failure
            } catch {
                throw VerificationFailure(code: "BAD_SIGNATURE")
            }

            let payload = try object(signedPayload, code: "MANIFEST_STRUCTURE_INVALID")
            guard try canonicalData(payload) == signedPayload else {
                throw VerificationFailure(code: "MANIFEST_NONDETERMINISTIC_BYTES")
            }
            guard
                hasExactKeys(payload, [
                    "schemaVersion", "releaseId", "canonId", "canonDigest", "compatibility",
                    "evidence", "translations", "status", "warnings",
                ]),
                string(payload, "schemaVersion") == "patribible.corpus-release-manifest.v1",
                let releaseID = string(payload, "releaseId"), !releaseID.isEmpty,
                string(payload, "canonId") == "protestant-66",
                digest(payload, "canonDigest") != nil,
                let compatibility = payload["compatibility"] as? [String: Any],
                hasExactKeys(compatibility, ["corpusSchema", "nativeConsumer", "webConsumer"]),
                let evidence = payload["evidence"] as? [String: Any],
                hasExactKeys(evidence, [
                    "candidateBuildEvidenceDigest", "clearanceEvidenceDigest",
                    "crossReaderEvidenceDigest",
                ]),
                [
                    "candidateBuildEvidenceDigest", "clearanceEvidenceDigest",
                    "crossReaderEvidenceDigest",
                ].allSatisfy({ digest(evidence, $0) != nil }),
                let translations = payload["translations"] as? [[String: Any]],
                let status = string(payload, "status"),
                let warnings = payload["warnings"] as? [String]
            else {
                throw VerificationFailure(code: "MANIFEST_STRUCTURE_INVALID")
            }
            guard status == "approved" else {
                throw VerificationFailure(code: "STATUS_NOT_APPROVED")
            }
            guard
                string(compatibility, "corpusSchema") == "patribible.production-corpus.v1",
                integer(compatibility, "nativeConsumer") == 1,
                integer(compatibility, "webConsumer") == 1
            else {
                throw VerificationFailure(code: "COMPATIBILITY_MISMATCH")
            }
            guard warnings.isEmpty else {
                throw VerificationFailure(code: "WARNINGS_PRESENT")
            }
            let requiredTranslationIDs = ["kjv-1769", "webp-2020", "bsb-third-printing"]
            guard translations.count == requiredTranslationIDs.count else {
                throw VerificationFailure(code: "TRANSLATION_SET_MISMATCH")
            }
            var translationStatuses: [CorpusReleaseManifestTranslationStatus] = []
            for (index, translation) in translations.enumerated() {
                guard
                    hasExactKeys(translation, [
                        "translationId", "candidateManifestDigest", "corpusEvidenceRecordDigest",
                        "clearancePacketDigest", "corpusVersion", "corpusDigest", "indexDigest",
                        "packageDigest", "translationDetailsDigest",
                    ]),
                    let translationID = string(translation, "translationId"),
                    translationID == requiredTranslationIDs[index],
                    let candidateManifestDigest = digest(translation, "candidateManifestDigest"),
                    let corpusEvidenceRecordDigest = digest(translation, "corpusEvidenceRecordDigest"),
                    let clearancePacketDigest = digest(translation, "clearancePacketDigest"),
                    let corpusVersion = string(translation, "corpusVersion"), !corpusVersion.isEmpty,
                    let corpusDigest = digest(translation, "corpusDigest"),
                    let indexDigest = digest(translation, "indexDigest"),
                    let packageDigest = digest(translation, "packageDigest"),
                    let translationDetailsDigest = digest(translation, "translationDetailsDigest")
                else {
                    throw VerificationFailure(code: "TRANSLATION_SET_MISMATCH")
                }
                translationStatuses.append(CorpusReleaseManifestTranslationStatus(
                    translationID: translationID,
                    candidateManifestDigest: candidateManifestDigest,
                    corpusEvidenceRecordDigest: corpusEvidenceRecordDigest,
                    clearancePacketDigest: clearancePacketDigest,
                    corpusVersion: corpusVersion,
                    corpusDigest: corpusDigest,
                    indexDigest: indexDigest,
                    packageDigest: packageDigest,
                    translationDetailsDigest: translationDetailsDigest
                ))
            }
            guard let approval else {
                throw VerificationFailure(code: "APPROVAL_REQUIRED")
            }
            let approvalEnvelope = try object(approval, code: "APPROVAL_STRUCTURE_INVALID")
            guard
                hasExactKeys(approvalEnvelope, ["schemaVersion", "signedPayload", "signature"]),
                string(approvalEnvelope, "schemaVersion")
                    == "patribible.signed-corpus-release-approval.v1",
                let approvalPayloadValue = string(approvalEnvelope, "signedPayload"),
                let approvalSignatureObject = approvalEnvelope["signature"] as? [String: Any],
                hasExactKeys(approvalSignatureObject, ["algorithm", "format", "keyId", "value"]),
                string(approvalSignatureObject, "algorithm") == "ES256",
                string(approvalSignatureObject, "format") == "ieee-p1363",
                string(approvalSignatureObject, "keyId") == expectedKeyID,
                let approvalSignatureValue = string(approvalSignatureObject, "value"),
                try canonicalData(approvalEnvelope) == approval,
                let approvalPayload = Data(base64Encoded: approvalPayloadValue),
                approvalPayload.base64EncodedString() == approvalPayloadValue,
                let approvalSignatureData = Data(base64Encoded: approvalSignatureValue),
                approvalSignatureData.base64EncodedString() == approvalSignatureValue,
                approvalSignatureData.count == 64
            else {
                throw VerificationFailure(code: "APPROVAL_STRUCTURE_INVALID")
            }
            do {
                let publicKey = try P256.Signing.PublicKey(pemRepresentation: publicKeyPEM)
                let signature = try P256.Signing.ECDSASignature(
                    rawRepresentation: approvalSignatureData
                )
                guard publicKey.isValidSignature(signature, for: approvalPayload) else {
                    throw VerificationFailure(code: "BAD_SIGNATURE")
                }
            } catch let failure as VerificationFailure {
                throw failure
            } catch {
                throw VerificationFailure(code: "BAD_SIGNATURE")
            }
            let approvalObject = try object(
                approvalPayload,
                code: "APPROVAL_STRUCTURE_INVALID"
            )
            guard
                hasExactKeys(approvalObject, [
                    "schemaVersion", "releaseId", "releaseManifestDigest",
                    "releaseManifestPayloadDigest", "reviewAttestationDigest",
                    "approvalAuthorizationAttestationDigest", "approvalConfirmationDigest",
                    "keyCustodyAttestationDigest", "preparedEvidenceDigest",
                    "reviewPacketDigest", "signedEvidenceTipDigest", "status",
                ]),
                string(approvalObject, "schemaVersion")
                    == "patribible.corpus-release-approval.v1",
                string(approvalObject, "status") == "approved",
                [
                    "releaseManifestDigest", "releaseManifestPayloadDigest",
                    "reviewAttestationDigest", "approvalAuthorizationAttestationDigest",
                    "approvalConfirmationDigest", "keyCustodyAttestationDigest",
                    "preparedEvidenceDigest", "reviewPacketDigest", "signedEvidenceTipDigest",
                ].allSatisfy({ digest(approvalObject, $0) != nil }),
                try canonicalData(approvalObject) == approvalPayload
            else {
                throw VerificationFailure(code: "APPROVAL_STRUCTURE_INVALID")
            }
            guard
                string(approvalObject, "releaseId") == releaseID,
                string(approvalObject, "releaseManifestDigest") == sha256(manifest),
                string(approvalObject, "releaseManifestPayloadDigest") == sha256(signedPayload)
            else {
                throw VerificationFailure(code: "APPROVAL_BINDING_MISMATCH")
            }
            return CorpusReleaseManifestVerificationResult(
                accepted: true,
                code: "ACCEPTED",
                release: SignedCorpusReleaseManifestStatus(
                    keyID: keyID,
                    releaseID: releaseID,
                    manifestDigest: sha256(manifest),
                    payloadDigest: sha256(signedPayload),
                    translations: translationStatuses
                )
            )
        } catch let failure as VerificationFailure {
            return CorpusReleaseManifestVerificationResult(accepted: false, code: failure.code)
        } catch {
            return CorpusReleaseManifestVerificationResult(
                accepted: false,
                code: "MANIFEST_STRUCTURE_INVALID"
            )
        }
    }

    static func sha256(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}

public enum CorpusEvidenceRecorder {
    public static func append(
        to url: URL,
        consumer: String,
        manifest: Data,
        result: CorpusVerificationResult,
        recordedAt: String = ISO8601DateFormatter().string(from: Date())
    ) throws {
        let existing: String
        if FileManager.default.fileExists(atPath: url.path) {
            existing = try String(contentsOf: url, encoding: .utf8)
            guard existing.isEmpty || existing.hasSuffix("\n") else {
                throw CocoaError(.fileReadCorruptFile)
            }
        } else {
            existing = ""
        }
        let lines = existing.split(separator: "\n", omittingEmptySubsequences: true).map(String.init)
        for line in lines {
            _ = try JSONSerialization.jsonObject(with: Data(line.utf8))
        }
        let previousEventDigest = lines.last.map { CorpusVerifier.sha256(Data($0.utf8)) }
        let row: [String: Any] = [
            "schemaVersion": "patribible.corpus-evidence.v1",
            "sequence": lines.count + 1,
            "recordedAt": recordedAt,
            "consumer": consumer,
            "manifestDigest": CorpusVerifier.sha256(manifest),
            "outcome": result.accepted ? "accepted" : "rejected",
            "code": result.code,
            "previousEventDigest": previousEventDigest ?? NSNull(),
        ]
        let rowData = try JSONSerialization.data(withJSONObject: row, options: [.sortedKeys, .withoutEscapingSlashes])
        if !FileManager.default.fileExists(atPath: url.path) {
            FileManager.default.createFile(atPath: url.path, contents: nil)
        }
        let handle = try FileHandle(forWritingTo: url)
        defer { try? handle.close() }
        try handle.seekToEnd()
        try handle.write(contentsOf: rowData)
        try handle.write(contentsOf: Data("\n".utf8))
    }
}
