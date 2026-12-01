import Foundation

public struct PassageTarget: Equatable, Sendable {
    public let bookID: String
    public let chapter: Int
    public let verse: Int?
    public let endVerse: Int?

    public init(bookID: String, chapter: Int, verse: Int? = nil, endVerse: Int? = nil) {
        self.bookID = bookID
        self.chapter = chapter
        self.verse = verse
        self.endVerse = endVerse
    }
}

public enum PassageRoute {
    public static func path(for target: PassageTarget) -> String {
        let chapterPath = "/\(target.bookID)/\(target.chapter)"
        guard let verse = target.verse else { return chapterPath }
        guard let endVerse = target.endVerse else { return "\(chapterPath)/\(verse)" }
        return "\(chapterPath)/\(verse)-\(endVerse)"
    }

    public static func target(from url: URL) -> PassageTarget? {
        guard
            url.scheme == "https",
            url.host == "patribible.com",
            url.port == nil,
            url.user == nil,
            url.password == nil,
            url.query == nil,
            url.fragment == nil
        else {
            return nil
        }
        guard let target = target(fromPath: url.path) else { return nil }
        return url.absoluteString == "https://patribible.com\(path(for: target))" ? target : nil
    }

    public static func target(fromPath path: String) -> PassageTarget? {
        let parts = path.split(separator: "/", omittingEmptySubsequences: true).map(String.init)
        guard parts.count == 2 || parts.count == 3 else { return nil }
        let bookID = parts[0]
        guard
            bookID.range(of: "^[A-Z0-9]{3}$", options: .regularExpression) != nil,
            let chapter = positiveCanonicalInteger(parts[1])
        else {
            return nil
        }
        if parts.count == 2 {
            let target = PassageTarget(bookID: bookID, chapter: chapter)
            return path == self.path(for: target) ? target : nil
        }

        let verseParts = parts[2].split(separator: "-", omittingEmptySubsequences: false).map(String.init)
        guard
            verseParts.count == 1 || verseParts.count == 2,
            let verse = positiveCanonicalInteger(verseParts[0])
        else {
            return nil
        }
        if verseParts.count == 1 {
            let target = PassageTarget(bookID: bookID, chapter: chapter, verse: verse)
            return path == self.path(for: target) ? target : nil
        }
        guard let endVerse = positiveCanonicalInteger(verseParts[1]), endVerse >= verse else { return nil }
        let target = PassageTarget(bookID: bookID, chapter: chapter, verse: verse, endVerse: endVerse)
        return path == self.path(for: target) ? target : nil
    }

    private static func positiveCanonicalInteger(_ value: String) -> Int? {
        guard let number = Int(value), number > 0, String(number) == value else { return nil }
        return number
    }
}

public struct ScriptureTranslation: Equatable, Sendable {
    public let id: String
    public let name: String
    public let edition: String
    public let rightsNotice: String
    public let requiredNotice: String
    public let officialSource: String
    public let sourceDate: String

    public init(
        id: String,
        name: String,
        edition: String,
        rightsNotice: String,
        requiredNotice: String,
        officialSource: String,
        sourceDate: String
    ) {
        self.id = id
        self.name = name
        self.edition = edition
        self.rightsNotice = rightsNotice
        self.requiredNotice = requiredNotice
        self.officialSource = officialSource
        self.sourceDate = sourceDate
    }
}

public struct ScriptureVerse: Equatable, Sendable {
    public let number: Int
    public let text: String
    public let presentation: ScriptureVersePresentation?

    public init(
        number: Int,
        text: String,
        presentation: ScriptureVersePresentation? = nil
    ) {
        self.number = number
        self.text = text
        self.presentation = presentation
    }
}

public struct ScriptureHeading: Equatable, Sendable, Codable {
    public let level: Int
    public let kind: String
    public let text: String
}

public struct ScripturePresentationBlock: Equatable, Sendable, Codable {
    public let style: String
    public let level: Int?
    public let paragraphStart: Bool
    public let text: String
}

public struct ScriptureFootnote: Equatable, Sendable, Codable {
    public let caller: String
    public let reference: String
    public let text: String
}

public struct ScriptureVersePresentation: Equatable, Sendable, Codable {
    public let blocks: [ScripturePresentationBlock]
    public let headings: [ScriptureHeading]
    public let footnotes: [ScriptureFootnote]
}

public struct ScriptureChapterNavigation: Equatable, Sendable {
    public let number: Int
    public let verses: [Int]
}

public struct ScriptureBookNavigation: Equatable, Sendable {
    public let id: String
    public let name: String
    public let chapters: [ScriptureChapterNavigation]
}

public struct ScriptureTestamentNavigation: Equatable, Sendable {
    public let id: String
    public let name: String
    public let books: [ScriptureBookNavigation]
}

public struct ScriptureNavigation: Equatable, Sendable {
    public let testaments: [ScriptureTestamentNavigation]
    public let currentBook: ScriptureBookNavigation
    public let previousChapter: PassageTarget?
    public let nextChapter: PassageTarget?
}

public enum CorpusIntegrityState: String, Equatable, Sendable {
    case verified
}

public struct CorpusIntegrity: Equatable, Sendable {
    public let state: CorpusIntegrityState
    public let corpusVersion: String
    /// Original approved corpus provenance; canonical reading bytes are authenticated by readingContent.
    public let corpusDigest: String
    public let manifest: CorpusManifestIdentity
    public let readingContent: CanonicalReadingContentIdentity?

    public init(state: CorpusIntegrityState, corpusVersion: String, corpusDigest: String,
                manifest: CorpusManifestIdentity, readingContent: CanonicalReadingContentIdentity? = nil) {
        self.state = state
        self.corpusVersion = corpusVersion
        self.corpusDigest = corpusDigest
        self.manifest = manifest
        self.readingContent = readingContent
    }
}

public struct CorpusManifestCompatibility: Equatable, Sendable {
    public let corpusSchema: String
    public let nativeConsumer: Int
    public let webConsumer: Int
}

public struct CorpusManifestIdentity: Equatable, Sendable {
    public let schemaVersion: String
    public let id: String
    public let digest: String
    public let sourceSnapshotDigest: String
    public let corpusVersion: String
    public let corpusDigest: String
    public let canonDigest: String
    public let packageDigest: String
    public let indexDigest: String
    public let compatibility: CorpusManifestCompatibility
    public let status: String
    public let candidateBinding: ProductionCandidateIdentity?
}

public struct ProductionCandidateIdentity: Equatable, Sendable, Codable {
    public let schemaVersion: String
    public let translationID: String
    public let candidateManifestDigest: String
    public let corpusManifestDigest: String
    public let corpusDigest: String
    public let canonDigest: String
    public let indexDigest: String
    public let packageDigest: String
    public let translationDetailsDigest: String
    public let status: String
    public let testOnlyProjection: Bool

    private enum CodingKeys: String, CodingKey {
        case schemaVersion
        case translationID = "translationId"
        case candidateManifestDigest
        case corpusManifestDigest
        case corpusDigest
        case canonDigest
        case indexDigest
        case packageDigest
        case translationDetailsDigest
        case status
        case testOnlyProjection
    }
}

public struct VerifiedPassage: Equatable, Sendable {
    public let target: PassageTarget
    public let bookName: String
    public let canonID: String
    public let reference: String
    public let accessibleLocation: String
    public let translation: ScriptureTranslation
    public let verses: [ScriptureVerse]
    public let integrity: CorpusIntegrity
    public let navigation: ScriptureNavigation
}

public struct CorpusRejection: Equatable, Sendable {
    public let code: String

    public init(code: String) {
        self.code = code
    }
}

public enum NativeCorpusOpenResult: Equatable, Sendable {
    case opened(VerifiedPassage)
    case rejected(CorpusRejection)
}

public struct ScriptureSearchHit: Equatable, Sendable {
    public let target: PassageTarget
    public let reference: String
    public let excerpt: String

    public var text: String { excerpt }

    public init(target: PassageTarget, reference: String, text: String) {
        self.target = target
        self.reference = reference
        excerpt = text
    }

    public init(target: PassageTarget, reference: String, excerpt: String) {
        self.target = target
        self.reference = reference
        self.excerpt = excerpt
    }
}

public enum ScriptureSearchTestament: String, Equatable, Sendable {
    case old
    case new
}

public enum ScriptureSearchScope: Equatable, Sendable {
    case all
    case testament(ScriptureSearchTestament)
    case book(String)
}

public enum NativeCorpusSearchResult: Equatable, Sendable {
    case found([ScriptureSearchHit])
    case rejected(CorpusRejection)
}

public enum NativeCorpusLoadResult {
    case loaded(VerifiedNativeCorpusReader)
    case rejected(CorpusRejection)
}

public struct VerifiedNativeCorpusReader: Sendable {
    let corpus: CorpusDocument
    let index: CorpusSearchIndex?
    let integrity: CorpusIntegrity
    public let artifactReleaseDigest: String?

    public var corpusIntegrity: CorpusIntegrity { integrity }

    public func open(target: PassageTarget) -> NativeCorpusOpenResult {
        guard NativeCorpusReader.isCanonicalPassageTarget(target) else {
            return .rejected(CorpusRejection(code: "PASSAGE_TARGET_INVALID"))
        }
        guard corpus.canon.bookIDs.contains(target.bookID) else {
            return .rejected(CorpusRejection(code: "PASSAGE_TARGET_EXCLUDED"))
        }
        guard
            let bookIndex = corpus.books.firstIndex(where: { $0.id == target.bookID }),
            let chapterIndex = corpus.books[bookIndex].chapters.firstIndex(where: { $0.number == target.chapter })
        else {
            return .rejected(CorpusRejection(code: "PASSAGE_TARGET_STALE"))
        }
        let book = corpus.books[bookIndex]
        let chapter = book.chapters[chapterIndex]
        let selectedVerses: [CorpusVerse]
        if let verse = target.verse {
            let endVerse = target.endVerse ?? verse
            selectedVerses = chapter.verses.filter { $0.number >= verse && $0.number <= endVerse }
            guard selectedVerses.first?.number == verse, selectedVerses.last?.number == endVerse else {
                return .rejected(CorpusRejection(code: "PASSAGE_TARGET_STALE"))
            }
        } else {
            selectedVerses = chapter.verses
        }

        let verseReference: String
        let accessibleRange: String
        if let verse = target.verse {
            if let endVerse = target.endVerse {
                verseReference = ":\(verse)–\(endVerse)"
                accessibleRange = ", verses \(verse) through \(endVerse)"
            } else {
                verseReference = ":\(verse)"
                accessibleRange = ", verse \(verse)"
            }
        } else {
            verseReference = ""
            accessibleRange = ""
        }

        return .opened(VerifiedPassage(
            target: target,
            bookName: book.name,
            canonID: corpus.canon.id,
            reference: "\(book.name) \(target.chapter)\(verseReference)",
            accessibleLocation: "\(book.name), chapter \(target.chapter)\(accessibleRange)",
            translation: ScriptureTranslation(
                id: corpus.translation.id,
                name: corpus.translation.name,
                edition: corpus.translation.edition,
                rightsNotice: corpus.translation.rightsNotice,
                requiredNotice: corpus.translation.requiredNotice,
                officialSource: corpus.translation.officialSource,
                sourceDate: corpus.translation.sourceDate
            ),
            verses: selectedVerses.map {
                ScriptureVerse(number: $0.number, text: $0.text, presentation: $0.presentation)
            },
            integrity: integrity,
            navigation: NativeCorpusReader.navigation(
                corpus: corpus,
                bookIndex: bookIndex,
                chapterIndex: chapterIndex
            )
        ))
    }

    public func search(
        query: String,
        scope: ScriptureSearchScope = .all
    ) -> NativeCorpusSearchResult {
        guard let parsedQuery = NativeCorpusReader.parseSearchQuery(query) else {
            return .rejected(CorpusRejection(code: "SEARCH_QUERY_INVALID"))
        }

        let scopedBookIDs: Set<String>
        switch scope {
        case .all:
            scopedBookIDs = Set(corpus.books.map(\.id))
        case let .testament(testament):
            let books = testament == .old ? corpus.books.prefix(ScriptureCanon.oldTestamentCount(for: corpus.canon.id)!) : corpus.books.dropFirst(ScriptureCanon.oldTestamentCount(for: corpus.canon.id)!)
            scopedBookIDs = Set(books.map(\.id))
        case let .book(bookID):
            guard
                bookID.range(of: "^[A-Z0-9]{3}$", options: .regularExpression) != nil,
                corpus.books.contains(where: { $0.id == bookID })
            else {
                return .rejected(CorpusRejection(code: "SEARCH_SCOPE_INVALID"))
            }
            scopedBookIDs = [bookID]
        }

        var matchingReferences: Set<String>?
        if let index {
            var references = Set(index.postings[parsedQuery.tokens[0]] ?? [])
            for token in parsedQuery.tokens.dropFirst() {
                references.formIntersection(index.postings[token] ?? [])
            }
            matchingReferences = references
        }
        var hits: [ScriptureSearchHit] = []
        for book in corpus.books where scopedBookIDs.contains(book.id) {
            for chapter in book.chapters {
                for verse in chapter.verses {
                    let reference = "\(book.id).\(chapter.number).\(verse.number)"
                    guard matchingReferences?.contains(reference) != false else { continue }
                    guard SearchLexicon.matches(
                        SearchLexicon.tokens(verse.text),
                        queryTokens: parsedQuery.tokens,
                        isPhrase: parsedQuery.isPhrase
                    ) else { continue }
                    hits.append(ScriptureSearchHit(
                        target: PassageTarget(bookID: book.id, chapter: chapter.number, verse: verse.number),
                        reference: "\(book.name) \(chapter.number):\(verse.number)",
                        excerpt: verse.text
                    ))
                }
            }
        }
        return .found(hits)
    }
}

public enum NativeCorpusReader {
    public static func loadApprovedProduction(
        binding: Data,
        package: Data,
        releaseManifest: Data,
        releaseApproval: Data
    ) -> NativeCorpusLoadResult {
        let releaseVerification = ProductionCorpusRelease.verify(
            manifest: releaseManifest,
            approval: releaseApproval
        )
        guard releaseVerification.accepted, let release = releaseVerification.release else {
            return .rejected(CorpusRejection(code: releaseVerification.code))
        }
        guard CorpusVerifier.sha256(package) == approvedBindingDigest(binding, "projectionPackageDigest") else {
            return .rejected(CorpusRejection(code: "PACKAGE_DIGEST_MISMATCH"))
        }
        guard
            isCanonicalApprovedBinding(binding),
            let approved = try? JSONDecoder().decode(ApprovedNativeCorpusBinding.self, from: binding),
            approved.schemaVersion == "patribible.approved-native-corpus-binding.v1",
            approved.status == "approved",
            !approved.testOnlyProjection,
            approved.hasValidDigests,
            approved.releaseID == release.releaseID,
            approved.releaseManifestDigest == release.manifestDigest,
            approved.releasePayloadDigest == release.payloadDigest,
            let candidate = release.translations.first(where: {
                $0.translationID == approved.translationID
            }),
            approved.matches(candidate),
            let packageDocument = try? JSONDecoder().decode(CorpusPackage.self, from: package),
            packageDocument.schemaVersion == "patribible.corpus-package.v1",
            packageDocument.corpusVersion == approved.corpusVersion,
            CorpusVerifier.sha256(packageDocument.corpusBytes) == approved.projectionCorpusDigest,
            CorpusVerifier.sha256(packageDocument.indexBytes) == approved.projectionIndexDigest,
            let corpus = try? JSONDecoder().decode(CorpusDocument.self, from: packageDocument.corpusBytes),
            let index = try? JSONDecoder().decode(CorpusSearchIndex.self, from: packageDocument.indexBytes),
            corpus.schemaVersion == "patribible.corpus.v1",
            corpus.corpusVersion == approved.corpusVersion,
            corpus.sourceSnapshotDigest == approved.sourceSnapshotDigest,
            corpus.translation.id == approved.translationID,
            corpus.canon.bookIDs == ScriptureCanon.bookIDs(for: corpus.canon.id),
            corpus.books.map(\.id) == corpus.canon.bookIDs,
            index.schemaVersion == "patribible.search-index.v1",
            index.corpusVersion == approved.corpusVersion,
            index.corpusDigest == approved.projectionCorpusDigest,
            let canonData = try? JSONSerialization.data(
                withJSONObject: ["bookIds": corpus.canon.bookIDs, "id": corpus.canon.id],
                options: [.sortedKeys, .withoutEscapingSlashes]
            ),
            CorpusVerifier.sha256(canonData) == approved.projectionCanonDigest
        else {
            return .rejected(CorpusRejection(code: "APPROVED_CORPUS_BINDING_INVALID"))
        }

        return .loaded(VerifiedNativeCorpusReader(
            corpus: corpus,
            index: index,
            integrity: CorpusIntegrity(
                state: .verified,
                corpusVersion: corpus.corpusVersion,
                corpusDigest: approved.projectionCorpusDigest,
                manifest: CorpusManifestIdentity(
                    schemaVersion: approved.schemaVersion,
                    id: "\(release.releaseID)-\(approved.translationID)",
                    digest: CorpusVerifier.sha256(binding),
                    sourceSnapshotDigest: approved.sourceSnapshotDigest,
                    corpusVersion: approved.corpusVersion,
                    corpusDigest: approved.projectionCorpusDigest,
                    canonDigest: approved.projectionCanonDigest,
                    packageDigest: approved.projectionPackageDigest,
                    indexDigest: approved.projectionIndexDigest,
                    compatibility: CorpusManifestCompatibility(
                        corpusSchema: "patribible.corpus.v1",
                        nativeConsumer: 1,
                        webConsumer: 1
                    ),
                    status: approved.status,
                    candidateBinding: ProductionCandidateIdentity(
                        schemaVersion: "patribible.production-candidate-binding.v1",
                        translationID: approved.translationID,
                        candidateManifestDigest: approved.candidateManifestDigest,
                        corpusManifestDigest: approved.candidateCorpusManifestDigest,
                        corpusDigest: approved.candidateCorpusDigest,
                        canonDigest: approved.projectionCanonDigest,
                        indexDigest: approved.candidateIndexDigest,
                        packageDigest: approved.candidatePackageDigest,
                        translationDetailsDigest: approved.translationDetailsDigest,
                        status: approved.status,
                        testOnlyProjection: approved.testOnlyProjection
                    )
                )
            ),
            artifactReleaseDigest: candidate.artifactReleaseDigest
        ))
    }

    public static func verifyApprovedProductionBindingStatus(
        binding: Data,
        releaseManifest: Data,
        releaseApproval: Data
    ) -> CorpusManifestStatusVerificationResult {
        let verification = ProductionCorpusRelease.verify(manifest: releaseManifest, approval: releaseApproval)
        guard verification.accepted, let release = verification.release else {
            return CorpusManifestStatusVerificationResult(accepted: false, code: verification.code)
        }
        guard
            isCanonicalApprovedBinding(binding),
            let approved = try? JSONDecoder().decode(ApprovedNativeCorpusBinding.self, from: binding),
            approved.schemaVersion == "patribible.approved-native-corpus-binding.v1",
            approved.status == "approved",
            !approved.testOnlyProjection,
            approved.hasValidDigests,
            approved.releaseID == release.releaseID,
            approved.releaseManifestDigest == release.manifestDigest,
            approved.releasePayloadDigest == release.payloadDigest,
            let candidate = release.translations.first(where: { $0.translationID == approved.translationID }),
            approved.matches(candidate)
        else {
            return CorpusManifestStatusVerificationResult(accepted: false, code: "APPROVED_CORPUS_BINDING_INVALID")
        }
        return CorpusManifestStatusVerificationResult(accepted: true, code: "VERIFIED", status: SignedCorpusManifestStatus(
            keyID: release.keyID,
            manifestID: "\(release.releaseID)-\(approved.translationID)",
            manifestDigest: CorpusVerifier.sha256(binding),
            corpusVersion: approved.corpusVersion,
            corpusDigest: approved.projectionCorpusDigest,
            packageDigest: approved.projectionPackageDigest,
            indexDigest: approved.projectionIndexDigest,
            status: approved.status
        ))
    }

    private static func approvedBindingDigest(_ binding: Data, _ key: String) -> String? {
        guard
            let object = try? JSONSerialization.jsonObject(with: binding) as? [String: Any]
        else {
            return nil
        }
        return object[key] as? String
    }

    private static func isCanonicalApprovedBinding(_ data: Data) -> Bool {
        guard
            let value = try? JSONSerialization.jsonObject(with: data),
            let object = value as? [String: Any],
            Set(object.keys) == Set([
                "schemaVersion", "releaseId", "releaseManifestDigest",
                "releasePayloadDigest", "translationId", "candidateManifestDigest",
                "corpusEvidenceRecordDigest", "clearancePacketDigest",
                "candidateCorpusManifestDigest", "candidateCorpusDigest",
                "candidateIndexDigest", "candidatePackageDigest",
                "translationDetailsDigest", "sourceSnapshotDigest", "corpusVersion",
                "projectionCorpusDigest", "projectionCanonDigest",
                "projectionIndexDigest", "projectionPackageDigest", "status",
                "testOnlyProjection",
            ]),
            let canonical = try? JSONSerialization.data(
                withJSONObject: value,
                options: [.sortedKeys, .withoutEscapingSlashes]
            )
        else {
            return false
        }
        return canonical == data
    }

    public static func loadApprovedNet(
        manifest: Data, package: Data,
        publicKeyPEM: String = ProductionCorpusRelease.publicKeyPEM,
        expectedKeyID: String = ProductionCorpusRelease.keyID
    ) -> NativeCorpusLoadResult {
        guard CorpusVerifier.sha256(manifest) == ApprovedNetEdition.manifestDigest else {
            return .rejected(CorpusRejection(code: "NET_RELEASE_IDENTITY_INVALID"))
        }
        let result = load(manifest: manifest, package: package,
            publicKeyPEM: publicKeyPEM, expectedKeyID: expectedKeyID)
        guard case let .loaded(reader) = result else { return result }
        guard reader.corpus.translation.id == ApprovedNetEdition.translationID,
              reader.integrity.corpusDigest == ApprovedNetEdition.corpusDigest else {
            return .rejected(CorpusRejection(code: "NET_RELEASE_IDENTITY_INVALID"))
        }
        return .loaded(VerifiedNativeCorpusReader(corpus: reader.corpus, index: reader.index,
            integrity: reader.integrity,
            artifactReleaseDigest: ApprovedNetEdition.artifactReleaseDigest))
    }

    public static func loadApprovedAdditionalEdition(
        edition: ApprovedAdditionalEdition,
        manifest: Data, package: Data,
        publicKeyPEM: String = ProductionCorpusRelease.publicKeyPEM,
        expectedKeyID: String = ProductionCorpusRelease.keyID
    ) -> NativeCorpusLoadResult {
        guard CorpusVerifier.sha256(manifest) == edition.manifestDigest else {
            return .rejected(CorpusRejection(code: "EDITION_RELEASE_IDENTITY_INVALID"))
        }
        let result = load(manifest: manifest, package: package,
                          publicKeyPEM: publicKeyPEM, expectedKeyID: expectedKeyID)
        guard case let .loaded(reader) = result else { return result }
        guard reader.corpus.translation.id == edition.rawValue,
              reader.integrity.corpusDigest == edition.corpusDigest else {
            return .rejected(CorpusRejection(code: "EDITION_RELEASE_IDENTITY_INVALID"))
        }
        return .loaded(VerifiedNativeCorpusReader(corpus: reader.corpus, index: reader.index,
            integrity: reader.integrity, artifactReleaseDigest: edition.artifactReleaseDigest))
    }

    public static func load(
        manifest: Data,
        package: Data,
        publicKeyPEM: String,
        expectedKeyID: String? = nil
    ) -> NativeCorpusLoadResult {
        let verification = CorpusVerifier.verify(
            manifest: manifest,
            package: package,
            publicKeyPEM: publicKeyPEM,
            expectedKeyID: expectedKeyID
        )
        guard verification.accepted else {
            return .rejected(CorpusRejection(code: verification.code))
        }
        guard
            let identities = verification.identities,
            let corpusDigest = identities["corpusDigest"],
            let manifestDigest = identities["manifestDigest"],
            let manifestEnvelope = try? JSONDecoder().decode(ReaderManifestEnvelope.self, from: manifest),
            let manifestPayload = try? JSONDecoder().decode(
                ReaderManifestPayload.self,
                from: manifestEnvelope.signedPayload
            ),
            let packageDocument = try? JSONDecoder().decode(CorpusPackage.self, from: package),
            let corpus = try? JSONDecoder().decode(CorpusDocument.self, from: packageDocument.corpusBytes),
            let index = try? JSONDecoder().decode(CorpusSearchIndex.self, from: packageDocument.indexBytes)
        else {
            return .rejected(CorpusRejection(code: "CORPUS_STRUCTURE_INVALID"))
        }
        return .loaded(VerifiedNativeCorpusReader(
            corpus: corpus,
            index: index,
            integrity: CorpusIntegrity(
                state: .verified,
                corpusVersion: corpus.corpusVersion,
                corpusDigest: corpusDigest,
                manifest: CorpusManifestIdentity(
                    schemaVersion: manifestPayload.schemaVersion,
                    id: manifestPayload.manifestID,
                    digest: manifestDigest,
                    sourceSnapshotDigest: manifestPayload.sourceSnapshotDigest,
                    corpusVersion: manifestPayload.corpusVersion,
                    corpusDigest: manifestPayload.corpusDigest,
                    canonDigest: manifestPayload.canonDigest,
                    packageDigest: manifestPayload.packageDigest,
                    indexDigest: manifestPayload.indexDigest,
                    compatibility: CorpusManifestCompatibility(
                        corpusSchema: manifestPayload.compatibility.corpusSchema,
                        nativeConsumer: manifestPayload.compatibility.nativeConsumer,
                        webConsumer: manifestPayload.compatibility.webConsumer
                    ),
                    status: manifestPayload.status,
                    candidateBinding: manifestPayload.candidateBinding
                )
            ),
            artifactReleaseDigest: nil
        ))
    }

    public static func open(
        manifest: Data,
        package: Data,
        publicKeyPEM: String,
        expectedKeyID: String? = nil,
        target: PassageTarget
    ) -> NativeCorpusOpenResult {
        let verification = CorpusVerifier.verify(
            manifest: manifest,
            package: package,
            publicKeyPEM: publicKeyPEM,
            expectedKeyID: expectedKeyID
        )
        guard verification.accepted else {
            return .rejected(CorpusRejection(code: verification.code))
        }
        guard isCanonicalPassageTarget(target) else {
            return .rejected(CorpusRejection(code: "PASSAGE_TARGET_INVALID"))
        }
        guard
            let identities = verification.identities,
            let corpusDigest = identities["corpusDigest"],
            let manifestDigest = identities["manifestDigest"],
            let manifestEnvelope = try? JSONDecoder().decode(ReaderManifestEnvelope.self, from: manifest),
            let manifestPayload = try? JSONDecoder().decode(
                ReaderManifestPayload.self,
                from: manifestEnvelope.signedPayload
            ),
            let packageDocument = try? JSONDecoder().decode(CorpusPackage.self, from: package),
            let corpus = try? JSONDecoder().decode(CorpusDocument.self, from: packageDocument.corpusBytes)
        else {
            return .rejected(CorpusRejection(code: "CORPUS_STRUCTURE_INVALID"))
        }
        guard corpus.canon.bookIDs.contains(target.bookID) else {
            return .rejected(CorpusRejection(code: "PASSAGE_TARGET_EXCLUDED"))
        }
        guard
            let bookIndex = corpus.books.firstIndex(where: { $0.id == target.bookID }),
            let chapterIndex = corpus.books[bookIndex].chapters.firstIndex(where: { $0.number == target.chapter })
        else {
            return .rejected(CorpusRejection(code: "PASSAGE_TARGET_STALE"))
        }
        let book = corpus.books[bookIndex]
        let chapter = book.chapters[chapterIndex]
        let selectedVerses: [CorpusVerse]
        if let verse = target.verse {
            let endVerse = target.endVerse ?? verse
            selectedVerses = chapter.verses.filter { $0.number >= verse && $0.number <= endVerse }
            guard selectedVerses.first?.number == verse, selectedVerses.last?.number == endVerse else {
                return .rejected(CorpusRejection(code: "PASSAGE_TARGET_STALE"))
            }
        } else {
            selectedVerses = chapter.verses
        }

        let verseReference: String
        let accessibleRange: String
        if let verse = target.verse {
            if let endVerse = target.endVerse {
                verseReference = ":\(verse)–\(endVerse)"
                accessibleRange = ", verses \(verse) through \(endVerse)"
            } else {
                verseReference = ":\(verse)"
                accessibleRange = ", verse \(verse)"
            }
        } else {
            verseReference = ""
            accessibleRange = ""
        }

        return .opened(VerifiedPassage(
            target: target,
            bookName: book.name,
            canonID: corpus.canon.id,
            reference: "\(book.name) \(target.chapter)\(verseReference)",
            accessibleLocation: "\(book.name), chapter \(target.chapter)\(accessibleRange)",
            translation: ScriptureTranslation(
                id: corpus.translation.id,
                name: corpus.translation.name,
                edition: corpus.translation.edition,
                rightsNotice: corpus.translation.rightsNotice,
                requiredNotice: corpus.translation.requiredNotice,
                officialSource: corpus.translation.officialSource,
                sourceDate: corpus.translation.sourceDate
            ),
            verses: selectedVerses.map {
                ScriptureVerse(
                    number: $0.number,
                    text: $0.text,
                    presentation: $0.presentation
                )
            },
            integrity: CorpusIntegrity(
                state: .verified,
                corpusVersion: corpus.corpusVersion,
                corpusDigest: corpusDigest,
                manifest: CorpusManifestIdentity(
                    schemaVersion: manifestPayload.schemaVersion,
                    id: manifestPayload.manifestID,
                    digest: manifestDigest,
                    sourceSnapshotDigest: manifestPayload.sourceSnapshotDigest,
                    corpusVersion: manifestPayload.corpusVersion,
                    corpusDigest: manifestPayload.corpusDigest,
                    canonDigest: manifestPayload.canonDigest,
                    packageDigest: manifestPayload.packageDigest,
                    indexDigest: manifestPayload.indexDigest,
                    compatibility: CorpusManifestCompatibility(
                        corpusSchema: manifestPayload.compatibility.corpusSchema,
                        nativeConsumer: manifestPayload.compatibility.nativeConsumer,
                        webConsumer: manifestPayload.compatibility.webConsumer
                    ),
                    status: manifestPayload.status,
                    candidateBinding: manifestPayload.candidateBinding
                )
            ),
            navigation: navigation(corpus: corpus, bookIndex: bookIndex, chapterIndex: chapterIndex)
        ))
    }

    public static func search(
        manifest: Data,
        package: Data,
        publicKeyPEM: String,
        expectedKeyID: String? = nil,
        query: String,
        scope: ScriptureSearchScope = .all
    ) -> NativeCorpusSearchResult {
        let verification = CorpusVerifier.verify(
            manifest: manifest,
            package: package,
            publicKeyPEM: publicKeyPEM,
            expectedKeyID: expectedKeyID
        )
        guard verification.accepted else {
            return .rejected(CorpusRejection(code: verification.code))
        }
        guard let parsedQuery = parseSearchQuery(query) else {
            return .rejected(CorpusRejection(code: "SEARCH_QUERY_INVALID"))
        }
        guard
            let packageDocument = try? JSONDecoder().decode(CorpusPackage.self, from: package),
            let corpus = try? JSONDecoder().decode(CorpusDocument.self, from: packageDocument.corpusBytes),
            let index = try? JSONDecoder().decode(CorpusSearchIndex.self, from: packageDocument.indexBytes)
        else {
            return .rejected(CorpusRejection(code: "CORPUS_STRUCTURE_INVALID"))
        }

        let scopedBookIDs: Set<String>
        switch scope {
        case .all:
            scopedBookIDs = Set(corpus.books.map(\.id))
        case let .testament(testament):
            let books = testament == .old ? corpus.books.prefix(ScriptureCanon.oldTestamentCount(for: corpus.canon.id)!) : corpus.books.dropFirst(ScriptureCanon.oldTestamentCount(for: corpus.canon.id)!)
            scopedBookIDs = Set(books.map(\.id))
        case let .book(bookID):
            guard
                bookID.range(of: "^[A-Z0-9]{3}$", options: .regularExpression) != nil,
                corpus.books.contains(where: { $0.id == bookID })
            else {
                return .rejected(CorpusRejection(code: "SEARCH_SCOPE_INVALID"))
            }
            scopedBookIDs = [bookID]
        }

        var matchingReferences = Set(index.postings[parsedQuery.tokens[0]] ?? [])
        for token in parsedQuery.tokens.dropFirst() {
            matchingReferences.formIntersection(index.postings[token] ?? [])
        }
        var hits: [ScriptureSearchHit] = []
        for book in corpus.books {
            guard scopedBookIDs.contains(book.id) else { continue }
            for chapter in book.chapters {
                for verse in chapter.verses {
                    let reference = "\(book.id).\(chapter.number).\(verse.number)"
                    guard matchingReferences.contains(reference) else { continue }
                    let verseTokens = SearchLexicon.tokens(verse.text)
                    let matches = SearchLexicon.matches(
                        verseTokens,
                        queryTokens: parsedQuery.tokens,
                        isPhrase: parsedQuery.isPhrase
                    )
                    guard matches else { continue }
                    hits.append(ScriptureSearchHit(
                        target: PassageTarget(
                            bookID: book.id,
                            chapter: chapter.number,
                            verse: verse.number
                        ),
                        reference: "\(book.name) \(chapter.number):\(verse.number)",
                        excerpt: verse.text
                    ))
                }
            }
        }
        return .found(hits)
    }

    public static func searchExactWord(
        manifest: Data,
        package: Data,
        publicKeyPEM: String,
        expectedKeyID: String? = nil,
        query: String
    ) -> NativeCorpusSearchResult {
        search(
            manifest: manifest,
            package: package,
            publicKeyPEM: publicKeyPEM,
            expectedKeyID: expectedKeyID,
            query: query
        )
    }

    fileprivate struct ParsedSearchQuery {
        let tokens: [String]
        let isPhrase: Bool
    }

    fileprivate static func parseSearchQuery(_ query: String) -> ParsedSearchQuery? {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let quoteCharacters = CharacterSet(charactersIn: "\"“”")
        let first = trimmed.first
        let last = trimmed.last
        let startsWithQuote = first == "\"" || first == "“" || first == "”"
        let endsWithQuote = last == "\"" || last == "“" || last == "”"
        let isPhrase: Bool
        let searchable: String
        if startsWithQuote || endsWithQuote {
            guard
                (first == "\"" && last == "\"") || (first == "“" && last == "”"),
                trimmed.count >= 2
            else {
                return nil
            }
            searchable = String(trimmed.dropFirst().dropLast())
            guard searchable.rangeOfCharacter(from: quoteCharacters) == nil else { return nil }
            isPhrase = true
        } else {
            guard trimmed.rangeOfCharacter(from: quoteCharacters) == nil else { return nil }
            searchable = trimmed
            isPhrase = false
        }

        let tokens = SearchLexicon.tokens(searchable)
        return tokens.isEmpty ? nil : ParsedSearchQuery(tokens: tokens, isPhrase: isPhrase)
    }

    fileprivate static func isCanonicalPassageTarget(_ target: PassageTarget) -> Bool {
        guard
            target.bookID.range(of: "^[A-Z0-9]{3}$", options: .regularExpression) != nil,
            target.chapter > 0
        else {
            return false
        }
        if let verse = target.verse, verse < 1 { return false }
        if let endVerse = target.endVerse {
            guard let verse = target.verse, endVerse >= verse else { return false }
        }
        return true
    }

    fileprivate static func navigation(
        corpus: CorpusDocument,
        bookIndex: Int,
        chapterIndex: Int
    ) -> ScriptureNavigation {
        let books = corpus.books.map { book in
            ScriptureBookNavigation(
                id: book.id,
                name: book.name,
                chapters: book.chapters.map { chapter in
                    ScriptureChapterNavigation(
                        number: chapter.number,
                        verses: chapter.verses.map(\.number)
                    )
                }
            )
        }
        let chapterTargets = corpus.books.flatMap { book in
            book.chapters.map { PassageTarget(bookID: book.id, chapter: $0.number) }
        }
        let currentTarget = PassageTarget(
            bookID: corpus.books[bookIndex].id,
            chapter: corpus.books[bookIndex].chapters[chapterIndex].number
        )
        let currentIndex = chapterTargets.firstIndex(of: currentTarget)!
        return ScriptureNavigation(
            testaments: [
                ScriptureTestamentNavigation(id: "old", name: "Old Testament", books: Array(books.prefix(ScriptureCanon.oldTestamentCount(for: corpus.canon.id)!))),
                ScriptureTestamentNavigation(id: "new", name: "New Testament", books: Array(books.dropFirst(ScriptureCanon.oldTestamentCount(for: corpus.canon.id)!))),
            ],
            currentBook: books[bookIndex],
            previousChapter: currentIndex > 0 ? chapterTargets[currentIndex - 1] : nil,
            nextChapter: currentIndex + 1 < chapterTargets.count ? chapterTargets[currentIndex + 1] : nil
        )
    }
}

private struct ReaderManifestEnvelope: Decodable {
    let signedPayload: Data
}

private struct ReaderManifestPayload: Decodable {
    struct Compatibility: Decodable {
        let corpusSchema: String
        let nativeConsumer: Int
        let webConsumer: Int
    }

    let schemaVersion: String
    let manifestID: String
    let sourceSnapshotDigest: String
    let corpusVersion: String
    let corpusDigest: String
    let canonDigest: String
    let packageDigest: String
    let indexDigest: String
    let compatibility: Compatibility
    let status: String
    let candidateBinding: ProductionCandidateIdentity?

    private enum CodingKeys: String, CodingKey {
        case schemaVersion
        case manifestID = "manifestId"
        case sourceSnapshotDigest
        case corpusVersion
        case corpusDigest
        case canonDigest
        case packageDigest
        case indexDigest
        case compatibility
        case status
        case candidateBinding
    }
}

private struct ApprovedNativeCorpusBinding: Decodable {
    let schemaVersion: String
    let releaseID: String
    let releaseManifestDigest: String
    let releasePayloadDigest: String
    let translationID: String
    let candidateManifestDigest: String
    let corpusEvidenceRecordDigest: String
    let clearancePacketDigest: String
    let candidateCorpusManifestDigest: String
    let candidateCorpusDigest: String
    let candidateIndexDigest: String
    let candidatePackageDigest: String
    let translationDetailsDigest: String
    let sourceSnapshotDigest: String
    let corpusVersion: String
    let projectionCorpusDigest: String
    let projectionCanonDigest: String
    let projectionIndexDigest: String
    let projectionPackageDigest: String
    let status: String
    let testOnlyProjection: Bool

    private enum CodingKeys: String, CodingKey {
        case schemaVersion
        case releaseID = "releaseId"
        case releaseManifestDigest
        case releasePayloadDigest
        case translationID = "translationId"
        case candidateManifestDigest
        case corpusEvidenceRecordDigest
        case clearancePacketDigest
        case candidateCorpusManifestDigest
        case candidateCorpusDigest
        case candidateIndexDigest
        case candidatePackageDigest
        case translationDetailsDigest
        case sourceSnapshotDigest
        case corpusVersion
        case projectionCorpusDigest
        case projectionCanonDigest
        case projectionIndexDigest
        case projectionPackageDigest
        case status
        case testOnlyProjection
    }

    func matches(_ candidate: CorpusReleaseManifestTranslationStatus) -> Bool {
        translationID == candidate.translationID
            && candidateManifestDigest == candidate.candidateManifestDigest
            && corpusEvidenceRecordDigest == candidate.corpusEvidenceRecordDigest
            && clearancePacketDigest == candidate.clearancePacketDigest
            && corpusVersion == candidate.corpusVersion
            && candidateCorpusDigest == candidate.corpusDigest
            && candidateIndexDigest == candidate.indexDigest
            && candidatePackageDigest == candidate.packageDigest
            && translationDetailsDigest == candidate.translationDetailsDigest
    }

    var hasValidDigests: Bool {
        [
            releaseManifestDigest, releasePayloadDigest, candidateManifestDigest,
            corpusEvidenceRecordDigest, clearancePacketDigest,
            candidateCorpusManifestDigest, candidateCorpusDigest, candidateIndexDigest,
            candidatePackageDigest, translationDetailsDigest, sourceSnapshotDigest,
            projectionCorpusDigest, projectionCanonDigest, projectionIndexDigest,
            projectionPackageDigest,
        ].allSatisfy { digest in
            digest.range(of: "^[a-f0-9]{64}$", options: .regularExpression) != nil
        }
    }
}

private struct CorpusPackage: Decodable {
    let schemaVersion: String
    let corpusVersion: String
    let corpusBytes: Data
    let indexBytes: Data
}
