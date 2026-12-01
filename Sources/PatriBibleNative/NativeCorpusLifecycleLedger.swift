import CorpusVerifier
import CryptoKit
import Foundation
import Security

public enum NativeCorpusLifecycleStorage {
    public static func protectedDirectory(forTranslationRoot root: URL) -> URL {
        root.deletingLastPathComponent().appending(
            path: "\(root.lastPathComponent)-LifecycleAuthority",
            directoryHint: .isDirectory
        )
    }

    public static func installationMarker(forLifecycleDirectory directory: URL) -> URL {
        directory.deletingLastPathComponent().appending(
            path: "\(directory.lastPathComponent)-Installation.v1",
            directoryHint: .notDirectory
        )
    }
}

public struct NativeCorpusLifecycleEvidence: Equatable, Sendable {
    public let sequence: Int
    public let previousHash: String
    public let kind: String
    public let recordHash: String
    public let authentication: String
    public let event: String
}

public protocol NativeLifecycleTailAnchorPersisting: Sendable {
    func load(account: String) throws -> Data?
    func save(_ data: Data, account: String) throws
}

public struct NativeKeychainLifecycleTailAnchorStore: NativeLifecycleTailAnchorPersisting {
    public init() {}

    public func load(account: String) throws -> Data? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "com.patribible.corpus-lifecycle-tail.v1",
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = result as? Data else {
            throw NativeTranslationLibraryError.activationFailed
        }
        return data
    }

    public func save(_ data: Data, account: String) throws {
        let identity: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "com.patribible.corpus-lifecycle-tail.v1",
            kSecAttrAccount as String: account,
        ]
        let attributes: [String: Any] = [kSecValueData as String: data]
        let update = SecItemUpdate(identity as CFDictionary, attributes as CFDictionary)
        if update == errSecSuccess { return }
        guard update == errSecItemNotFound else {
            throw NativeTranslationLibraryError.lifecycleAuthorityUnavailable
        }
        var item = identity
        item[kSecValueData as String] = data
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        guard SecItemAdd(item as CFDictionary, nil) == errSecSuccess else {
            throw NativeTranslationLibraryError.lifecycleAuthorityUnavailable
        }
    }
}

public final class NativeEphemeralLifecycleTailAnchorStore: @unchecked Sendable,
    NativeLifecycleTailAnchorPersisting {
    private let lock = NSLock()
    private var values: [String: Data] = [:]

    public init() {}

    public func load(account: String) -> Data? {
        lock.withLock { values[account] }
    }

    public func save(_ data: Data, account: String) {
        lock.withLock { values[account] = data }
    }

    public func remove(account: String) {
        _ = lock.withLock { values.removeValue(forKey: account) }
    }
}

struct NativeCorpusLifecycleState: Sendable {
    var trustedKeyID: String
    var publicKeyPEM: String
    var compromisedKeyID: String?
    var withdrawnVersions: Set<String>
    var releaseStatuses: [String: String]
    var retiredKeyIDs: Set<String>
    var retiredPublicKeyDigests: Set<String>
    var reviewedRotationEvidenceDigests: [String]
    var activeReleases: [String: NativeCorpusLifecycleActivation]
    var establishedReleases: [String: NativeCorpusLifecycleActivation]
    var corpusVersionIdentities: [String: String]
}

struct NativeCorpusLifecycleActivation: Equatable, Sendable {
    let corpusVersion: String
    let manifestDigest: String
    let releaseBinding: String
    let releaseManifest: Data
}

struct NativeReviewedTrustKeyRotationPayload: Codable, Equatable, Sendable {
    let schemaVersion: String
    let compromisedKeyID: String
    let replacementKeyID: String
    let replacementPublicKeyPEM: String
    let scriptureReviewEvidenceDigest: String
    let releaseApprovalEvidenceDigest: String
    let evidenceDigest: String
}

final class NativeCorpusLifecycleLedger: @unchecked Sendable {
    private struct TailAnchor: Codable {
        let schemaVersion: String
        let installationID: String
        let genesisHash: String
        let sequence: Int
        let recordHash: String
    }

    private struct InstallationMarker: Codable {
        let schemaVersion: String
        let installationID: String
    }

    private struct Signature: Codable {
        let algorithm: String
        let format: String
        let keyId: String
        let value: Data
    }

    private struct RotationEnvelope: Codable {
        let schemaVersion: String
        let signedPayload: Data
        let signature: Signature
    }

    private struct Event: Codable {
        let kind: String
        let trustedKeyID: String?
        let publicKeyDigest: String?
        let reviewKeyID: String?
        let reviewKeyDigest: String?
        let statusManifest: Data?
        let translationID: String?
        let corpusVersion: String?
        let corpusIdentityDigest: String?
        let releaseBinding: String?
        let releaseManifest: Data?
        let approvedProductionRelease: NativeApprovedProductionRelease?
        let fromManifestDigest: String?
        let toManifestDigest: String?
        let compromisedKeyID: String?
        let rotationArtifact: Data?

        static func genesis(
            trustedKeyID: String,
            publicKeyDigest: String,
            reviewKeyID: String?,
            reviewKeyDigest: String?
        ) -> Event {
            Event(
                kind: "genesis",
                trustedKeyID: trustedKeyID,
                publicKeyDigest: publicKeyDigest,
                reviewKeyID: reviewKeyID,
                reviewKeyDigest: reviewKeyDigest,
                statusManifest: nil,
                translationID: nil,
                corpusVersion: nil,
                corpusIdentityDigest: nil,
                releaseBinding: nil,
                releaseManifest: nil,
                approvedProductionRelease: nil,
                fromManifestDigest: nil,
                toManifestDigest: nil,
                compromisedKeyID: nil,
                rotationArtifact: nil
            )
        }

        static func status(_ manifest: Data, rejected: Bool) -> Event {
            Event(
                kind: rejected ? "rejectedReplay" : "status",
                trustedKeyID: nil,
                publicKeyDigest: nil,
                reviewKeyID: nil,
                reviewKeyDigest: nil,
                statusManifest: manifest,
                translationID: nil,
                corpusVersion: nil,
                corpusIdentityDigest: nil,
                releaseBinding: nil,
                releaseManifest: nil,
                approvedProductionRelease: nil,
                fromManifestDigest: nil,
                toManifestDigest: nil,
                compromisedKeyID: nil,
                rotationArtifact: nil
            )
        }

        static func rollback(
            translationID: String,
            corpusVersion: String,
            corpusIdentityDigest: String,
            releaseBinding: String,
            releaseManifest: Data,
            approvedProductionRelease: NativeApprovedProductionRelease? = nil,
            fromManifestDigest: String,
            toManifestDigest: String
        ) -> Event {
            Event(
                kind: "rollback",
                trustedKeyID: nil,
                publicKeyDigest: nil,
                reviewKeyID: nil,
                reviewKeyDigest: nil,
                statusManifest: nil,
                translationID: translationID,
                corpusVersion: corpusVersion,
                corpusIdentityDigest: corpusIdentityDigest,
                releaseBinding: releaseBinding,
                releaseManifest: releaseManifest,
                approvedProductionRelease: approvedProductionRelease,
                fromManifestDigest: fromManifestDigest,
                toManifestDigest: toManifestDigest,
                compromisedKeyID: nil,
                rotationArtifact: nil
            )
        }

        static func activation(
            translationID: String,
            corpusVersion: String,
            corpusIdentityDigest: String,
            releaseBinding: String,
            releaseManifest: Data,
            approvedProductionRelease: NativeApprovedProductionRelease? = nil,
            fromManifestDigest: String?,
            toManifestDigest: String
        ) -> Event {
            Event(
                kind: "activation",
                trustedKeyID: nil,
                publicKeyDigest: nil,
                reviewKeyID: nil,
                reviewKeyDigest: nil,
                statusManifest: nil,
                translationID: translationID,
                corpusVersion: corpusVersion,
                corpusIdentityDigest: corpusIdentityDigest,
                releaseBinding: releaseBinding,
                releaseManifest: releaseManifest,
                approvedProductionRelease: approvedProductionRelease,
                fromManifestDigest: fromManifestDigest,
                toManifestDigest: toManifestDigest,
                compromisedKeyID: nil,
                rotationArtifact: nil
            )
        }

        static func removal(
            translationID: String,
            corpusVersion: String,
            releaseBinding: String,
            releaseManifest: Data,
            fromManifestDigest: String
        ) -> Event {
            Event(
                kind: "removal",
                trustedKeyID: nil,
                publicKeyDigest: nil,
                reviewKeyID: nil,
                reviewKeyDigest: nil,
                statusManifest: nil,
                translationID: translationID,
                corpusVersion: corpusVersion,
                corpusIdentityDigest: nil,
                releaseBinding: releaseBinding,
                releaseManifest: releaseManifest,
                approvedProductionRelease: nil,
                fromManifestDigest: fromManifestDigest,
                toManifestDigest: nil,
                compromisedKeyID: nil,
                rotationArtifact: nil
            )
        }

        static func compromise(_ keyID: String) -> Event {
            Event(
                kind: "compromise",
                trustedKeyID: nil,
                publicKeyDigest: nil,
                reviewKeyID: nil,
                reviewKeyDigest: nil,
                statusManifest: nil,
                translationID: nil,
                corpusVersion: nil,
                corpusIdentityDigest: nil,
                releaseBinding: nil,
                releaseManifest: nil,
                approvedProductionRelease: nil,
                fromManifestDigest: nil,
                toManifestDigest: nil,
                compromisedKeyID: keyID,
                rotationArtifact: nil
            )
        }

        static func rotation(_ artifact: Data) -> Event {
            Event(
                kind: "rotation",
                trustedKeyID: nil,
                publicKeyDigest: nil,
                reviewKeyID: nil,
                reviewKeyDigest: nil,
                statusManifest: nil,
                translationID: nil,
                corpusVersion: nil,
                corpusIdentityDigest: nil,
                releaseBinding: nil,
                releaseManifest: nil,
                approvedProductionRelease: nil,
                fromManifestDigest: nil,
                toManifestDigest: nil,
                compromisedKeyID: nil,
                rotationArtifact: artifact
            )
        }
    }

    private struct UnsignedRecord: Codable {
        let sequence: Int
        let previousHash: String
        let event: Event
    }

    private struct AuthenticatedRecord: Codable {
        let sequence: Int
        let previousHash: String
        let event: Event
        let authentication: Data
    }

    private struct Record: Codable {
        let sequence: Int
        let previousHash: String
        let event: Event
        let authentication: Data
        let recordHash: String
    }

    private let ledgerURL: URL
    private let installationMarkerURL: URL
    private let installationID: String
    private let anchorAccount: String
    private let anchorStore: any NativeLifecycleTailAnchorPersisting
    private let authenticationKey: SymmetricKey
    private let initialKeyID: String
    private let initialPublicKeyPEM: String
    private let reviewKeyID: String?
    private let reviewPublicKeyPEM: String?
    private var records: [Record]
    private(set) var state: NativeCorpusLifecycleState
    private(set) var authorityFailed = false

    init(
        rootDirectory: URL,
        initialKeyID: String,
        initialPublicKeyPEM: String,
        reviewKeyID: String?,
        reviewPublicKeyPEM: String?,
        anchorStore: any NativeLifecycleTailAnchorPersisting,
        anchorAccount: String
    ) throws {
        let fileManager = FileManager.default
        let rootExisted = fileManager.fileExists(atPath: rootDirectory.path)
        let keyURL = rootDirectory.appending(path: "lifecycle-ledger.key")
        ledgerURL = rootDirectory.appending(path: "lifecycle-ledger.jsonl")
        installationMarkerURL = NativeCorpusLifecycleStorage.installationMarker(
            forLifecycleDirectory: rootDirectory
        )
        self.anchorAccount = anchorAccount
        self.anchorStore = anchorStore
        self.initialKeyID = initialKeyID
        self.initialPublicKeyPEM = initialPublicKeyPEM
        guard (reviewKeyID == nil) == (reviewPublicKeyPEM == nil) else {
            throw NativeTranslationLibraryError.activationFailed
        }
        if let reviewKeyID, let reviewPublicKeyPEM {
            guard
                reviewKeyID != initialKeyID,
                try Self.publicKeyDigest(reviewPublicKeyPEM)
                    != Self.publicKeyDigest(initialPublicKeyPEM)
            else {
                throw NativeTranslationLibraryError.activationFailed
            }
        }
        self.reviewKeyID = reviewKeyID
        self.reviewPublicKeyPEM = reviewPublicKeyPEM
        records = []
        state = NativeCorpusLifecycleState(
            trustedKeyID: initialKeyID,
            publicKeyPEM: initialPublicKeyPEM,
            compromisedKeyID: nil,
            withdrawnVersions: [],
            releaseStatuses: [:],
            retiredKeyIDs: [],
            retiredPublicKeyDigests: [],
            reviewedRotationEvidenceDigests: [],
            activeReleases: [:],
            establishedReleases: [:],
            corpusVersionIdentities: [:]
        )

        let keyExists = fileManager.fileExists(atPath: keyURL.path)
        let ledgerExists = fileManager.fileExists(atPath: ledgerURL.path)
        let tailAnchorData = try anchorStore.load(account: anchorAccount)
        let markerExists = fileManager.fileExists(atPath: installationMarkerURL.path)
        let rootIsEmpty: Bool
        if rootExisted {
            rootIsEmpty = try fileManager.contentsOfDirectory(
                at: rootDirectory,
                includingPropertiesForKeys: nil
            ).isEmpty
        } else {
            rootIsEmpty = true
        }
        guard keyExists == ledgerExists, rootIsEmpty || keyExists else {
            throw NativeTranslationLibraryError.activationFailed
        }
        if keyExists {
            guard let tailAnchorData else {
                throw NativeTranslationLibraryError.activationFailed
            }
            let tailAnchor = try Self.decodeCanonical(TailAnchor.self, from: tailAnchorData)
            guard
                tailAnchor.schemaVersion == "patribible.native-corpus-lifecycle-tail.v2",
                Self.isInstallationID(tailAnchor.installationID)
            else {
                throw NativeTranslationLibraryError.activationFailed
            }
            if markerExists {
                let marker = try Self.decodeCanonical(
                    InstallationMarker.self,
                    from: Data(contentsOf: installationMarkerURL)
                )
                guard
                    marker.schemaVersion == "patribible.native-corpus-lifecycle-installation.v1",
                    marker.installationID == tailAnchor.installationID
                else {
                    throw NativeTranslationLibraryError.activationFailed
                }
            }
            installationID = tailAnchor.installationID
            let keyData = try Data(contentsOf: keyURL)
            guard
                keyData.count == 32
            else {
                throw NativeTranslationLibraryError.activationFailed
            }
            authenticationKey = SymmetricKey(data: keyData)
            records = try Self.readRecords(at: ledgerURL)
            try verifyAndDerive(records)
            guard
                tailAnchor.genesisHash == records.first?.recordHash,
                tailAnchor.sequence == records.last?.sequence,
                tailAnchor.recordHash == records.last?.recordHash
            else {
                throw NativeTranslationLibraryError.activationFailed
            }
            if !markerExists {
                try writeInstallationMarker()
            }
        } else {
            let isNewInstallationBoundary = !rootExisted && !markerExists
            guard
                !markerExists,
                tailAnchorData == nil || isNewInstallationBoundary
            else {
                throw NativeTranslationLibraryError.activationFailed
            }
            installationID = UUID().uuidString.lowercased()
            try fileManager.createDirectory(at: rootDirectory, withIntermediateDirectories: true)
            let key: SymmetricKey
            key = SymmetricKey(size: .bits256)
            authenticationKey = key
            let keyData = key.withUnsafeBytes { Data($0) }
            try keyData.write(to: keyURL, options: Self.protectedWriteOptions)
            try fileManager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: keyURL.path)
            guard fileManager.createFile(atPath: ledgerURL.path, contents: nil) else {
                throw NativeTranslationLibraryError.activationFailed
            }
            try append(.genesis(
                trustedKeyID: initialKeyID,
                publicKeyDigest: try Self.publicKeyDigest(initialPublicKeyPEM),
                reviewKeyID: reviewKeyID,
                reviewKeyDigest: try reviewPublicKeyPEM.map(Self.publicKeyDigest)
            ))
            try writeInstallationMarker()
        }
    }

    func isWithdrawn(corpusVersion: String) throws -> Bool {
        try requireAuthority()
        return state.withdrawnVersions.contains(corpusVersion)
    }

    func releaseStatus(binding: String) throws -> String? {
        try requireAuthority()
        return state.releaseStatuses[binding]
    }

    func isStatusReplay(_ status: SignedCorpusManifestStatus) throws -> Bool {
        try requireAuthority()
        if state.withdrawnVersions.contains(status.corpusVersion) { return true }
        if status.status == "withdrawn" { return false }
        let prior = state.releaseStatuses[Self.releaseBinding(status)]
        return prior.map { Self.statusRank(status.status) <= Self.statusRank($0) } ?? false
    }

    func recordStatus(_ manifest: Data, rejected: Bool) throws {
        try append(.status(manifest, rejected: rejected))
    }

    func recordRollback(
        translationID: String,
        corpusVersion: String,
        corpusIdentityDigest: String,
        releaseBinding: String,
        releaseManifest: Data,
        approvedProductionRelease: NativeApprovedProductionRelease? = nil,
        fromManifestDigest: String,
        toManifestDigest: String
    ) throws {
        try append(.rollback(
            translationID: translationID,
            corpusVersion: corpusVersion,
            corpusIdentityDigest: corpusIdentityDigest,
            releaseBinding: releaseBinding,
            releaseManifest: releaseManifest,
            approvedProductionRelease: approvedProductionRelease,
            fromManifestDigest: fromManifestDigest,
            toManifestDigest: toManifestDigest
        ))
    }

    func recordActivation(
        translationID: String,
        corpusVersion: String,
        corpusIdentityDigest: String,
        releaseBinding: String,
        releaseManifest: Data,
        approvedProductionRelease: NativeApprovedProductionRelease? = nil,
        fromManifestDigest: String?,
        toManifestDigest: String
    ) throws {
        try append(.activation(
            translationID: translationID,
            corpusVersion: corpusVersion,
            corpusIdentityDigest: corpusIdentityDigest,
            releaseBinding: releaseBinding,
            releaseManifest: releaseManifest,
            approvedProductionRelease: approvedProductionRelease,
            fromManifestDigest: fromManifestDigest,
            toManifestDigest: toManifestDigest
        ))
    }

    func recordRemoval(
        translationID: String,
        corpusVersion: String,
        releaseBinding: String,
        releaseManifest: Data,
        fromManifestDigest: String
    ) throws {
        try append(.removal(
            translationID: translationID,
            corpusVersion: corpusVersion,
            releaseBinding: releaseBinding,
            releaseManifest: releaseManifest,
            fromManifestDigest: fromManifestDigest
        ))
    }

    func activeRelease(translationID: String) throws -> NativeCorpusLifecycleActivation? {
        try requireAuthority()
        return state.activeReleases[translationID]
    }

    func requireCorpusVersionIdentity(
        corpusVersion: String,
        corpusIdentityDigest: String
    ) throws {
        try requireAuthority()
        guard
            corpusVersion.range(
                of: "^[A-Za-z0-9][A-Za-z0-9._-]{0,127}$",
                options: .regularExpression
            ) != nil,
            Self.isDigest(corpusIdentityDigest)
        else {
            throw NativeTranslationLibraryError.activationFailed
        }
        if let established = state.corpusVersionIdentities[corpusVersion],
           established != corpusIdentityDigest {
            throw NativeTranslationLibraryError.corpusVersionIdentityMismatch
        }
    }

    func recordCompromise(_ keyID: String) throws {
        try append(.compromise(keyID))
    }

    func recordRotation(_ artifact: Data) throws {
        try append(.rotation(artifact))
    }

    func requireAuthority() throws {
        guard !authorityFailed else {
            throw NativeTranslationLibraryError.lifecycleAuthorityUnavailable
        }
    }

    func evidence() -> [NativeCorpusLifecycleEvidence] {
        records.map {
            NativeCorpusLifecycleEvidence(
                sequence: $0.sequence,
                previousHash: $0.previousHash,
                kind: $0.event.kind,
                recordHash: $0.recordHash,
                authentication: $0.authentication.base64EncodedString(),
                event: String(decoding: try! Self.encode($0.event), as: UTF8.self)
            )
        }
    }

    private func append(_ event: Event) throws {
        try requireAuthority()
        let sequence = records.count
        let previousHash = records.last?.recordHash ?? String(repeating: "0", count: 64)
        let unsigned = UnsignedRecord(
            sequence: sequence,
            previousHash: previousHash,
            event: event
        )
        let authentication = Data(HMAC<SHA256>.authenticationCode(
            for: try Self.encode(unsigned),
            using: authenticationKey
        ))
        let authenticated = AuthenticatedRecord(
            sequence: sequence,
            previousHash: previousHash,
            event: event,
            authentication: authentication
        )
        let candidate = Record(
            sequence: sequence,
            previousHash: previousHash,
            event: event,
            authentication: authentication,
            recordHash: Self.sha256(try Self.encode(authenticated))
        )
        let candidateRecords = records + [candidate]
        let nextState = try derive(candidateRecords)
        do {
            let handle = try FileHandle(forWritingTo: ledgerURL)
            defer { try? handle.close() }
            try handle.seekToEnd()
            var line = try Self.encode(candidate)
            line.append(0x0A)
            try handle.write(contentsOf: line)
            try handle.synchronize()
            try anchorStore.save(
                Self.encode(TailAnchor(
                    schemaVersion: "patribible.native-corpus-lifecycle-tail.v2",
                    installationID: installationID,
                    genesisHash: candidateRecords[0].recordHash,
                    sequence: candidate.sequence,
                    recordHash: candidate.recordHash
                )),
                account: anchorAccount
            )
        } catch {
            authorityFailed = true
            throw NativeTranslationLibraryError.lifecycleAuthorityUnavailable
        }
        records = candidateRecords
        state = nextState
    }

    private func verifyAndDerive(_ candidate: [Record]) throws {
        state = try derive(candidate)
    }

    private func derive(_ candidate: [Record]) throws -> NativeCorpusLifecycleState {
        guard !candidate.isEmpty else {
            throw NativeTranslationLibraryError.activationFailed
        }
        var previousHash = String(repeating: "0", count: 64)
        var derived = NativeCorpusLifecycleState(
            trustedKeyID: initialKeyID,
            publicKeyPEM: initialPublicKeyPEM,
            compromisedKeyID: nil,
            withdrawnVersions: [],
            releaseStatuses: [:],
            retiredKeyIDs: [],
            retiredPublicKeyDigests: [],
            reviewedRotationEvidenceDigests: [],
            activeReleases: [:],
            establishedReleases: [:],
            corpusVersionIdentities: [:]
        )
        for (index, record) in candidate.enumerated() {
            guard record.sequence == index, record.previousHash == previousHash else {
                throw NativeTranslationLibraryError.activationFailed
            }
            let unsigned = UnsignedRecord(
                sequence: record.sequence,
                previousHash: record.previousHash,
                event: record.event
            )
            guard HMAC<SHA256>.isValidAuthenticationCode(
                record.authentication,
                authenticating: try Self.encode(unsigned),
                using: authenticationKey
            ) else {
                throw NativeTranslationLibraryError.activationFailed
            }
            let authenticated = AuthenticatedRecord(
                sequence: record.sequence,
                previousHash: record.previousHash,
                event: record.event,
                authentication: record.authentication
            )
            guard record.recordHash == Self.sha256(try Self.encode(authenticated)) else {
                throw NativeTranslationLibraryError.activationFailed
            }
            try apply(record.event, to: &derived, isFirst: index == 0)
            previousHash = record.recordHash
        }
        return derived
    }

    private func apply(
        _ event: Event,
        to state: inout NativeCorpusLifecycleState,
        isFirst: Bool
    ) throws {
        switch event.kind {
        case "genesis":
            guard
                isFirst,
                event.trustedKeyID == initialKeyID,
                event.publicKeyDigest == (try? Self.publicKeyDigest(initialPublicKeyPEM)),
                event.reviewKeyID == reviewKeyID,
                event.reviewKeyDigest == (try? reviewPublicKeyPEM.map(Self.publicKeyDigest))
            else {
                throw NativeTranslationLibraryError.activationFailed
            }
        case "status", "rejectedReplay":
            guard let manifest = event.statusManifest else {
                throw NativeTranslationLibraryError.activationFailed
            }
            let result = CorpusVerifier.verifySignedManifestStatus(
                manifest: manifest,
                publicKeyPEM: state.publicKeyPEM,
                expectedKeyID: state.trustedKeyID
            )
            guard result.accepted, let status = result.status else {
                throw NativeTranslationLibraryError.activationFailed
            }
            let binding = Self.releaseBinding(status)
            let isReplay: Bool
            if state.withdrawnVersions.contains(status.corpusVersion) {
                isReplay = true
            } else if status.status == "withdrawn" {
                isReplay = false
            } else {
                isReplay = state.releaseStatuses[binding].map {
                    Self.statusRank(status.status) <= Self.statusRank($0)
                } ?? false
            }
            if event.kind == "rejectedReplay" {
                guard isReplay else { throw NativeTranslationLibraryError.activationFailed }
            } else {
                guard !isReplay else { throw NativeTranslationLibraryError.activationFailed }
                if status.status == "withdrawn" {
                    state.withdrawnVersions.insert(status.corpusVersion)
                } else {
                    state.releaseStatuses[binding] = status.status
                }
            }
        case "activation", "rollback":
            guard
                let translationID = event.translationID,
                let corpusVersion = event.corpusVersion,
                let corpusIdentityDigest = event.corpusIdentityDigest,
                let releaseBinding = event.releaseBinding,
                let releaseManifest = event.releaseManifest,
                let toDigest = event.toManifestDigest,
                (try? NativeTranslationID(translationID)) != nil,
                corpusVersion.range(
                    of: "^[A-Za-z0-9][A-Za-z0-9._-]{0,127}$",
                    options: .regularExpression
                ) != nil,
                Self.isDigest(corpusIdentityDigest),
                Self.isDigest(toDigest),
                !state.withdrawnVersions.contains(corpusVersion),
                state.releaseStatuses[releaseBinding] != "quarantined"
            else {
                throw NativeTranslationLibraryError.activationFailed
            }
            let releaseVerification: CorpusManifestStatusVerificationResult
            let manifestDigest = Self.sha256(releaseManifest)
            if let edition = ApprovedAdditionalEdition.matching(manifestDigest: manifestDigest),
               edition.rawValue != translationID {
                throw NativeTranslationLibraryError.activationFailed
            }
            if let production = event.approvedProductionRelease,
               manifestDigest != ApprovedNetEdition.manifestDigest,
               ApprovedAdditionalEdition.matching(manifestDigest: manifestDigest) == nil {
                guard state.trustedKeyID == ProductionCorpusRelease.keyID,
                    state.publicKeyPEM == ProductionCorpusRelease.publicKeyPEM else {
                    throw NativeTranslationLibraryError.activationFailed
                }
                releaseVerification = NativeCorpusReader.verifyApprovedProductionBindingStatus(
                    binding: releaseManifest,
                    releaseManifest: production.manifest,
                    releaseApproval: production.approval
                )
            } else {
                releaseVerification = CorpusVerifier.verifySignedManifestStatus(
                    manifest: releaseManifest,
                    publicKeyPEM: state.publicKeyPEM,
                    expectedKeyID: state.trustedKeyID
                )
            }
            guard
                releaseVerification.accepted,
                let releaseStatus = releaseVerification.status,
                releaseStatus.status == "approved",
                releaseStatus.corpusVersion == corpusVersion,
                Self.releaseBinding(releaseStatus) == releaseBinding,
                Self.sha256(releaseManifest) == toDigest
            else {
                throw NativeTranslationLibraryError.activationFailed
            }
            let current = state.activeReleases[translationID]
            guard event.fromManifestDigest == current?.manifestDigest else {
                throw NativeTranslationLibraryError.activationFailed
            }
            if let establishedIdentity = state.corpusVersionIdentities[corpusVersion],
               establishedIdentity != corpusIdentityDigest {
                throw NativeTranslationLibraryError.corpusVersionIdentityMismatch
            }
            let next = NativeCorpusLifecycleActivation(
                corpusVersion: corpusVersion,
                manifestDigest: toDigest,
                releaseBinding: releaseBinding,
                releaseManifest: releaseManifest
            )
            if let established = state.establishedReleases[toDigest], established != next {
                throw NativeTranslationLibraryError.activationFailed
            }
            if event.kind == "rollback" {
                guard
                    let fromDigest = event.fromManifestDigest,
                    Self.isDigest(fromDigest),
                    fromDigest != toDigest,
                    state.establishedReleases[toDigest] == next
                else {
                    throw NativeTranslationLibraryError.activationFailed
                }
            }
            state.corpusVersionIdentities[corpusVersion] = corpusIdentityDigest
            state.establishedReleases[toDigest] = next
            state.activeReleases[translationID] = next
        case "removal":
            guard
                let translationID = event.translationID,
                let corpusVersion = event.corpusVersion,
                let releaseBinding = event.releaseBinding,
                let releaseManifest = event.releaseManifest,
                let fromDigest = event.fromManifestDigest,
                (try? NativeTranslationID(translationID)) != nil,
                Self.isDigest(fromDigest),
                let current = state.activeReleases[translationID],
                current.corpusVersion == corpusVersion,
                current.manifestDigest == fromDigest,
                current.releaseBinding == releaseBinding,
                Self.sha256(releaseManifest) == fromDigest
            else {
                throw NativeTranslationLibraryError.activationFailed
            }
            state.activeReleases.removeValue(forKey: translationID)
        case "compromise":
            guard
                let keyID = event.compromisedKeyID,
                keyID == state.trustedKeyID,
                state.compromisedKeyID == nil
            else {
                throw NativeTranslationLibraryError.activationFailed
            }
            state.compromisedKeyID = keyID
        case "rotation":
            guard let artifact = event.rotationArtifact else {
                throw NativeTranslationLibraryError.activationFailed
            }
            let rotation = try verifyRotationArtifact(artifact)
            let replacementKeyDigest = try Self.publicKeyDigest(rotation.replacementPublicKeyPEM)
            let currentKeyDigest = try Self.publicKeyDigest(state.publicKeyPEM)
            guard
                rotation.compromisedKeyID == state.compromisedKeyID,
                !state.retiredKeyIDs.contains(rotation.replacementKeyID),
                replacementKeyDigest != currentKeyDigest,
                !state.retiredPublicKeyDigests.contains(replacementKeyDigest),
                !state.reviewedRotationEvidenceDigests.contains(rotation.evidenceDigest)
            else {
                throw NativeTranslationLibraryError.activationFailed
            }
            state.retiredKeyIDs.insert(rotation.compromisedKeyID)
            state.retiredPublicKeyDigests.insert(currentKeyDigest)
            state.trustedKeyID = rotation.replacementKeyID
            state.publicKeyPEM = rotation.replacementPublicKeyPEM
            state.compromisedKeyID = nil
            state.reviewedRotationEvidenceDigests.append(rotation.evidenceDigest)
        default:
            throw NativeTranslationLibraryError.activationFailed
        }
    }

    private func verifyRotationArtifact(
        _ artifact: Data
    ) throws -> NativeReviewedTrustKeyRotationPayload {
        guard let reviewKeyID, let reviewPublicKeyPEM else {
            throw NativeTranslationLibraryError.trustRotationInvalid
        }
        let envelope = try JSONDecoder().decode(RotationEnvelope.self, from: artifact)
        guard
            try Self.encode(envelope) == artifact,
            envelope.schemaVersion == "patribible.signed-reviewed-trust-key-rotation.v1",
            envelope.signature.algorithm == "ES256",
            envelope.signature.format == "ieee-p1363",
            envelope.signature.keyId == reviewKeyID
        else {
            throw NativeTranslationLibraryError.trustRotationInvalid
        }
        let payload = try JSONDecoder().decode(
            NativeReviewedTrustKeyRotationPayload.self,
            from: envelope.signedPayload
        )
        guard
            payload.schemaVersion == "patribible.reviewed-trust-key-rotation.v1",
            try Self.encode(payload) == envelope.signedPayload,
            Self.isKeyID(payload.compromisedKeyID),
            Self.isKeyID(payload.replacementKeyID),
            payload.compromisedKeyID != payload.replacementKeyID,
            Self.isDigest(payload.scriptureReviewEvidenceDigest),
            Self.isDigest(payload.releaseApprovalEvidenceDigest),
            Self.isDigest(payload.evidenceDigest),
            payload.scriptureReviewEvidenceDigest != payload.releaseApprovalEvidenceDigest,
            payload.evidenceDigest != payload.scriptureReviewEvidenceDigest,
            payload.evidenceDigest != payload.releaseApprovalEvidenceDigest,
            (try? P256.Signing.PublicKey(
                pemRepresentation: payload.replacementPublicKeyPEM
            )) != nil
        else {
            throw NativeTranslationLibraryError.trustRotationInvalid
        }
        let reviewKey = try P256.Signing.PublicKey(pemRepresentation: reviewPublicKeyPEM)
        let signature = try P256.Signing.ECDSASignature(
            rawRepresentation: envelope.signature.value
        )
        guard reviewKey.isValidSignature(signature, for: envelope.signedPayload) else {
            throw NativeTranslationLibraryError.trustRotationInvalid
        }
        return payload
    }

    private static func readRecords(at url: URL) throws -> [Record] {
        let data = try Data(contentsOf: url)
        guard data.last == 0x0A else {
            throw NativeTranslationLibraryError.activationFailed
        }
        let lines = data.dropLast().split(separator: 0x0A, omittingEmptySubsequences: false)
        guard !lines.isEmpty, lines.allSatisfy({ !$0.isEmpty }) else {
            throw NativeTranslationLibraryError.activationFailed
        }
        return try lines.map {
            let bytes = Data($0)
            let record = try JSONDecoder().decode(Record.self, from: bytes)
            guard try encode(record) == bytes else {
                throw NativeTranslationLibraryError.activationFailed
            }
            return record
        }
    }

    private static func encode<T: Encodable>(_ value: T) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(value)
    }

    private static var protectedWriteOptions: Data.WritingOptions {
        #if os(iOS)
        [.atomic, .completeFileProtection]
        #else
        [.atomic]
        #endif
    }

    private static func decodeCanonical<T: Codable>(_ type: T.Type, from data: Data) throws -> T {
        let value = try JSONDecoder().decode(type, from: data)
        guard try encode(value) == data else {
            throw NativeTranslationLibraryError.activationFailed
        }
        return value
    }

    private func writeInstallationMarker() throws {
        let marker = InstallationMarker(
            schemaVersion: "patribible.native-corpus-lifecycle-installation.v1",
            installationID: installationID
        )
        try Self.encode(marker).write(
            to: installationMarkerURL,
            options: Self.protectedWriteOptions
        )
        try FileManager.default.setAttributes(
            [.posixPermissions: 0o600],
            ofItemAtPath: installationMarkerURL.path
        )
        var markerURL = installationMarkerURL
        var resourceValues = URLResourceValues()
        resourceValues.isExcludedFromBackup = true
        try markerURL.setResourceValues(resourceValues)
    }

    private static func statusRank(_ status: String) -> Int {
        switch status {
        case "approved": 0
        case "quarantined": 1
        case "withdrawn": 2
        default: -1
        }
    }

    static func releaseBinding(_ status: SignedCorpusManifestStatus) -> String {
        [
            status.manifestID,
            status.corpusDigest,
            status.packageDigest,
            status.indexDigest,
        ].joined(separator: ":")
    }

    private static func isDigest(_ value: String) -> Bool {
        value.range(of: "^[a-f0-9]{64}$", options: .regularExpression) != nil
    }

    private static func isKeyID(_ value: String) -> Bool {
        value.range(
            of: "^[A-Za-z0-9][A-Za-z0-9._-]{0,127}$",
            options: .regularExpression
        ) != nil
    }

    private static func isInstallationID(_ value: String) -> Bool {
        UUID(uuidString: value) != nil && value == value.lowercased()
    }

    private static func sha256(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    private static func publicKeyDigest(_ pem: String) throws -> String {
        sha256(try P256.Signing.PublicKey(pemRepresentation: pem).derRepresentation)
    }

}
