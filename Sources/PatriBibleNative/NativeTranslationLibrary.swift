import CorpusVerifier
import CryptoKit
import Foundation

public struct NativeApprovedProductionRelease: Codable, Equatable, Sendable {
    public let manifest: Data
    public let approval: Data

    public init(manifest: Data, approval: Data) {
        self.manifest = manifest
        self.approval = approval
    }
}

public struct NativeTranslationID: Equatable, Hashable, Sendable {
    public let rawValue: String

    public init(_ rawValue: String) throws {
        guard
            rawValue.range(of: "^[a-z0-9][a-z0-9-]{0,63}$", options: .regularExpression) != nil
        else {
            throw NativeTranslationLibraryError.invalidTranslationID
        }
        self.rawValue = rawValue
    }
}

private struct NativeCorpusVersion: Equatable, Sendable {
    let rawValue: String

    init(_ rawValue: String) throws {
        guard
            rawValue.range(
                of: "^[A-Za-z0-9][A-Za-z0-9._-]{0,127}$",
                options: .regularExpression
            ) != nil
        else {
            throw NativeTranslationLibraryError.activationFailed
        }
        self.rawValue = rawValue
    }
}

public struct NativeTranslationEndpoint: Equatable, Sendable {
    public let translationID: NativeTranslationID
    public let manifestURL: URL
    public let packageURL: URL
    public let expectedManifestDigest: String

    public init(
        translationID: String,
        manifestURL: URL,
        packageURL: URL,
        expectedManifestDigest: String
    ) throws {
        guard
            Self.isFirstPartyHTTPS(manifestURL),
            Self.isFirstPartyHTTPS(packageURL),
            manifestURL.deletingLastPathComponent() == packageURL.deletingLastPathComponent(),
            expectedManifestDigest.utf8.count == 64,
            expectedManifestDigest.utf8.allSatisfy({ byte in
                (0x30...0x39).contains(byte) || (0x61...0x66).contains(byte)
            })
        else {
            throw NativeTranslationLibraryError.invalidEndpoint
        }
        self.translationID = try NativeTranslationID(translationID)
        self.manifestURL = manifestURL
        self.packageURL = packageURL
        self.expectedManifestDigest = expectedManifestDigest
    }

    fileprivate func request(for url: URL) -> URLRequest {
        var request = URLRequest(
            url: url,
            cachePolicy: .reloadIgnoringLocalCacheData,
            timeoutInterval: 60
        )
        request.httpShouldHandleCookies = false
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        return request
    }

    fileprivate static func isFirstPartyHTTPS(_ url: URL) -> Bool {
        url.scheme == "https"
            && url.host == "patribible.com"
            && url.port == nil
            && url.user == nil
            && url.password == nil
            && url.query == nil
            && url.fragment == nil
    }
}

public struct NativeTranslationOption: Equatable, Sendable {
    public enum Distribution: Equatable, Sendable {
        case available
        case notDistributed
    }

    public let endpoint: NativeTranslationEndpoint
    public let name: String
    public let edition: String
    public let distribution: Distribution

    public init(
        endpoint: NativeTranslationEndpoint,
        name: String,
        edition: String,
        distribution: Distribution
    ) {
        self.endpoint = endpoint
        self.name = name
        self.edition = edition
        self.distribution = distribution
    }
}


public struct NativeTranslationDownloadProgress: Equatable, Sendable {
    public let receivedBytes: Int64
    public let expectedBytes: Int64?

    public init(receivedBytes: Int64, expectedBytes: Int64?) {
        self.receivedBytes = receivedBytes
        self.expectedBytes = expectedBytes
    }
}

public enum NativeTranslationDownloadError: Error, Equatable, Sendable {
    case interrupted(resumeData: Data)
    case deliveryFailed
}

public protocol NativeTranslationDownloading: Sendable {
    func download(
        _ request: URLRequest,
        resumeData: Data?,
        progress: @escaping @Sendable (NativeTranslationDownloadProgress) -> Void
    ) async throws -> Data
    func cancelAll() async
    func invalidateAfterLocalDataErasure() async
}

public extension NativeTranslationDownloading {
    func cancelAll() async {}
    func invalidateAfterLocalDataErasure() async {}
}

public struct NativeTranslationLocalDataEraser: Sendable {
    private let rootDirectory: URL
    private let downloader: any NativeTranslationDownloading

    public init(
        rootDirectory: URL,
        downloader: any NativeTranslationDownloading
    ) {
        self.rootDirectory = rootDirectory
        self.downloader = downloader
    }

    public func eraseAllLocalData() async throws {
        await downloader.cancelAll()
        do {
            try NativeTranslationLibrary.eraseStoredLocalData(at: rootDirectory)
            await downloader.invalidateAfterLocalDataErasure()
        } catch {
            await downloader.invalidateAfterLocalDataErasure()
            throw error
        }
    }
}

public final class BackgroundURLSessionTranslationDownloader:
    NSObject,
    NativeTranslationDownloading,
    URLSessionDownloadDelegate,
    @unchecked Sendable
{
    private struct Transfer {
        let continuation: CheckedContinuation<Data, any Error>
        let progress: @Sendable (NativeTranslationDownloadProgress) -> Void
        var downloadedData: Result<Data, any Error>?
    }

    private final class TaskBox: @unchecked Sendable {
        private let lock = NSLock()
        private var task: URLSessionDownloadTask?
        private var isCancelled = false

        func install(_ task: URLSessionDownloadTask) {
            let shouldCancel = lock.withLock {
                self.task = task
                return isCancelled
            }
            if shouldCancel { task.cancel() }
        }

        func cancel() {
            let task = lock.withLock {
                isCancelled = true
                return self.task
            }
            task?.cancel()
        }
    }

    private let identifier: String
    private let lock = NSLock()
    private var transfers: [Int: Transfer] = [:]
    private var invalidationWaiters: [CheckedContinuation<Void, Never>] = []
    private var invalidationStarted = false
    private var isInvalidated = false
    private lazy var session = URLSession(
        configuration: Self.configuration(identifier: identifier),
        delegate: self,
        delegateQueue: nil
    )

    public init(identifier: String) {
        self.identifier = identifier
        super.init()
    }

    static func configuration(identifier: String) -> URLSessionConfiguration {
        let configuration = URLSessionConfiguration.background(withIdentifier: identifier)
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.urlCache = nil
        configuration.urlCredentialStorage = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.waitsForConnectivity = true
        configuration.sessionSendsLaunchEvents = true
        configuration.isDiscretionary = false
        return configuration
    }

    static func allowsRedirect(from originalURL: URL, to redirectedURL: URL) -> Bool {
        NativeTranslationEndpoint.isFirstPartyHTTPS(originalURL)
            && NativeTranslationEndpoint.isFirstPartyHTTPS(redirectedURL)
    }

    public func download(
        _ request: URLRequest,
        resumeData: Data?,
        progress: @escaping @Sendable (NativeTranslationDownloadProgress) -> Void
    ) async throws -> Data {
        try Task.checkCancellation()
        let taskBox = TaskBox()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                let task = resumeData.map(session.downloadTask(withResumeData:))
                    ?? session.downloadTask(with: request)
                lock.withLock {
                    transfers[task.taskIdentifier] = Transfer(
                        continuation: continuation,
                        progress: progress,
                        downloadedData: nil
                    )
                }
                taskBox.install(task)
                task.resume()
            }
        } onCancel: {
            taskBox.cancel()
        }
    }

    public func cancelAll() async {
        for task in await session.allTasks {
            task.cancel()
        }
    }

    public func invalidateAfterLocalDataErasure() async {
        let session = self.session
        await withCheckedContinuation { continuation in
            enum Action {
                case resume
                case wait
                case invalidate
            }
            let action = lock.withLock {
                if isInvalidated { return Action.resume }
                invalidationWaiters.append(continuation)
                if invalidationStarted { return Action.wait }
                invalidationStarted = true
                return Action.invalidate
            }
            switch action {
            case .resume:
                continuation.resume()
            case .wait:
                break
            case .invalidate:
                session.finishTasksAndInvalidate()
            }
        }
    }

    public func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        let progress = lock.withLock {
            transfers[downloadTask.taskIdentifier]?.progress
        }
        progress?(NativeTranslationDownloadProgress(
            receivedBytes: totalBytesWritten,
            expectedBytes: totalBytesExpectedToWrite >= 0 ? totalBytesExpectedToWrite : nil
        ))
    }

    public func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        guard
            let originalURL = task.currentRequest?.url ?? task.originalRequest?.url,
            let redirectedURL = request.url,
            Self.allowsRedirect(from: originalURL, to: redirectedURL)
        else {
            completionHandler(nil)
            return
        }
        completionHandler(request)
    }

    public func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didFinishDownloadingTo location: URL
    ) {
        let result = Result { try Data(contentsOf: location) }
        lock.withLock {
            transfers[downloadTask.taskIdentifier]?.downloadedData = result
        }
    }

    public func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        didCompleteWithError error: (any Error)?
    ) {
        guard let transfer = lock.withLock({ transfers.removeValue(forKey: task.taskIdentifier) }) else {
            return
        }
        if let error {
            let cocoaError = error as NSError
            if cocoaError.domain == NSURLErrorDomain, cocoaError.code == NSURLErrorCancelled {
                transfer.continuation.resume(throwing: CancellationError())
            } else if let resumeData = cocoaError.userInfo[NSURLSessionDownloadTaskResumeData] as? Data,
                      !resumeData.isEmpty {
                transfer.continuation.resume(
                    throwing: NativeTranslationDownloadError.interrupted(resumeData: resumeData)
                )
            } else {
                transfer.continuation.resume(throwing: NativeTranslationDownloadError.deliveryFailed)
            }
            return
        }
        switch transfer.downloadedData {
        case let .success(data):
            transfer.continuation.resume(returning: data)
        case .failure, .none:
            transfer.continuation.resume(throwing: NativeTranslationDownloadError.deliveryFailed)
        }
    }

    public func urlSession(
        _ session: URLSession,
        didBecomeInvalidWithError error: (any Error)?
    ) {
        let waiters = lock.withLock {
            isInvalidated = true
            let waiters = invalidationWaiters
            invalidationWaiters.removeAll()
            return waiters
        }
        waiters.forEach { $0.resume() }
    }
}

public struct InstalledNativeTranslation: Equatable, Sendable {
    public enum Availability: Equatable, Sendable {
        case bundled
        case downloaded
    }

    public let translation: ScriptureTranslation
    public let corpusVersion: String
    public let sourceSnapshotDigest: String
    public let corpusDigest: String
    public let canonDigest: String
    public let canonID: String
    public let packageDigest: String
    public let indexDigest: String
    public let manifestID: String
    public let manifestDigest: String
    public let signingKeyID: String
    public let availability: Availability
}

public enum NativeCorpusTrustBlockedAction: String, CaseIterable, Codable, Equatable, Sendable {
    case signing
    case promotion
    case activation
}

public struct NativeCorpusTrustState: Equatable, Sendable {
    public enum Status: String, Equatable, Sendable {
        case trusted
        case compromised
        case unavailable
    }

    public let status: Status
    public let keyID: String
    public let blockedActions: [NativeCorpusTrustBlockedAction]
    public let reviewedRotationEvidenceDigests: [String]
}

public enum NativeCorpusRecoveryLimits {
    public static let bundledReplacement =
        "Bundled Scripture can change only in a newly reviewed App Store release."
    public static let offlineWithdrawal =
        "An offline iPhone cannot learn a signed withdrawal until it reconnects."
}

public enum NativeTranslationLibraryError: Error, Equatable, Sendable {
    case invalidEndpoint
    case invalidTranslationID
    case deliveryFailed
    case translationNotDistributed
    case interrupted
    case staleManifest
    case verificationFailed(code: String)
    case translationMismatch
    case lowStorage
    case activationFailed
    case notInstalled
    case bundledTranslationRequired
    case bundledReplacementRequiresAppRelease
    case rollbackUnavailable
    case corpusWithdrawn
    case trustKeyCompromised
    case trustRotationInvalid
    case statusEvidenceRewriteProhibited
    case lifecycleAuthorityUnavailable
    case corpusVersionIdentityMismatch
    case activationSuperseded
    case activationPublicationFailed
}

public actor NativeTranslationLibrary {
    public typealias AvailableCapacity = @Sendable (URL) throws -> Int64

    private struct ActivePointer: Codable {
        let corpusVersion: String
        let manifestDigest: String
    }

    private struct CorpusIdentity: Encodable {
        let corpusVersion: String
        let sourceSnapshotDigest: String
        let corpusDigest: String
        let canonDigest: String
        let translation: TranslationIdentity
    }

    private struct TranslationIdentity: Encodable {
        let id: String
        let name: String
        let edition: String
        let rightsNotice: String
        let requiredNotice: String
        let officialSource: String
        let sourceDate: String
    }

    private struct ResumeEnvelope: Codable {
        let version: Int
        let requestURL: String
        let resumeData: Data
        let bindingDigest: String
    }

    private let rootDirectory: URL
    public nonisolated let initialBundledReaderState: NativeReaderState
    private let bundledBundles: [String: NativeTranslationBundle]
    private let bundledTranslations: [String: InstalledNativeTranslation]
    private let bundledTranslation: InstalledNativeTranslation
    private let approvedProductionRelease: NativeApprovedProductionRelease?
    private let lifecycleLedger: NativeCorpusLifecycleLedger
    private let downloader: any NativeTranslationDownloading
    private let availableCapacity: AvailableCapacity
    private let fileManager = FileManager.default
    private var activationGenerations: [String: Int] = [:]
    private var localDataGeneration = 0
    private var isErasingLocalData = false


    public init(
        rootDirectory: URL,
        bundled: NativeTranslationBundle,
        bundledTranslationID: String,
        additionalBundled: [String: NativeTranslationBundle] = [:],
        approvedProductionRelease: NativeApprovedProductionRelease,
        lifecycleDirectory: URL? = nil,
        lifecycleAnchorStore: any NativeLifecycleTailAnchorPersisting =
            NativeKeychainLifecycleTailAnchorStore(),
        lifecycleAnchorAccount: String = "si.wlkr.patribible.reader.corpus-lifecycle.v1",
        downloader: any NativeTranslationDownloading,
        availableCapacity: @escaping AvailableCapacity = { url in
            let values = try url.resourceValues(
                forKeys: [.volumeAvailableCapacityForImportantUsageKey]
            )
            return values.volumeAvailableCapacityForImportantUsage ?? 0
        }
    ) throws {
        try self.init(
            rootDirectory: rootDirectory,
            bundled: bundled,
            bundledTranslationID: bundledTranslationID,
            additionalBundled: additionalBundled,
            publicKeyPEM: ProductionCorpusRelease.publicKeyPEM,
            trustedKeyID: ProductionCorpusRelease.keyID,
            reviewPublicKeyPEM: nil,
            reviewKeyID: nil,
            lifecycleDirectory: lifecycleDirectory,
            lifecycleAnchorStore: lifecycleAnchorStore,
            lifecycleAnchorAccount: lifecycleAnchorAccount,
            approvedProductionRelease: approvedProductionRelease,
            downloader: downloader,
            availableCapacity: availableCapacity
        )
    }


    private init(
        rootDirectory: URL,
        bundled: NativeTranslationBundle,
        bundledTranslationID: String,
        additionalBundled: [String: NativeTranslationBundle] = [:],
        publicKeyPEM: String,
        trustedKeyID: String,
        reviewPublicKeyPEM: String?,
        reviewKeyID: String?,
        lifecycleDirectory: URL?,
        lifecycleAnchorStore: any NativeLifecycleTailAnchorPersisting,
        lifecycleAnchorAccount: String,
        approvedProductionRelease: NativeApprovedProductionRelease?,
        downloader: any NativeTranslationDownloading,
        availableCapacity: @escaping AvailableCapacity
    ) throws {
        let initializationFileManager = FileManager.default
        let rootDirectory = try Self.canonicalStorageDirectory(
            rootDirectory,
            fileManager: initializationFileManager
        )
        let requestedLifecycleDirectory = lifecycleDirectory
            ?? NativeCorpusLifecycleStorage.protectedDirectory(forTranslationRoot: rootDirectory)
        let lifecycleDirectory = try Self.canonicalStorageDirectory(
            requestedLifecycleDirectory,
            fileManager: initializationFileManager
        )
        guard
            !Self.isSameOrDescendant(lifecycleDirectory, of: rootDirectory),
            !Self.isSameOrDescendant(rootDirectory, of: lifecycleDirectory)
        else {
            throw NativeTranslationLibraryError.activationFailed
        }
        let rootHasContent: Bool
        if initializationFileManager.fileExists(atPath: rootDirectory.path) {
            rootHasContent = !(try initializationFileManager.contentsOfDirectory(
                atPath: rootDirectory.path
            )).isEmpty
        } else {
            rootHasContent = false
        }
        let lifecycleKeyExists = initializationFileManager.fileExists(
            atPath: lifecycleDirectory.appending(path: "lifecycle-ledger.key").path
        )
        let lifecycleLedgerExists = initializationFileManager.fileExists(
            atPath: lifecycleDirectory.appending(path: "lifecycle-ledger.jsonl").path
        )
        if rootHasContent && (!lifecycleKeyExists || !lifecycleLedgerExists) {
            throw NativeTranslationLibraryError.activationFailed
        }
        let bundledID = try NativeTranslationID(bundledTranslationID)
        let bundledTranslation = try Self.inspect(
            bundle: bundled,
            expectedTranslationID: bundledID.rawValue,
            publicKeyPEM: publicKeyPEM,
            expectedKeyID: trustedKeyID,
            approvedProductionRelease: approvedProductionRelease,
            availability: .bundled
        )
        self.rootDirectory = rootDirectory
        guard additionalBundled[bundledTranslationID] == nil else {
            throw NativeTranslationLibraryError.translationMismatch
        }
        var bundledTranslations = [bundledTranslationID: bundledTranslation]
        for (id, bundle) in additionalBundled {
            _ = try NativeTranslationID(id)
            bundledTranslations[id] = try Self.inspect(
                bundle: bundle,
                expectedTranslationID: id,
                publicKeyPEM: publicKeyPEM,
                expectedKeyID: trustedKeyID,
                approvedProductionRelease: approvedProductionRelease,
                availability: .bundled
            )
        }
        self.bundledBundles = additionalBundled.merging([bundledTranslationID: bundled]) { _, bundled in bundled }
        self.bundledTranslations = bundledTranslations
        self.bundledTranslation = bundledTranslation
        self.approvedProductionRelease = approvedProductionRelease
        self.downloader = downloader
        self.availableCapacity = availableCapacity
        lifecycleLedger = try NativeCorpusLifecycleLedger(
            rootDirectory: lifecycleDirectory,
            initialKeyID: trustedKeyID,
            initialPublicKeyPEM: publicKeyPEM,
            reviewKeyID: reviewKeyID,
            reviewPublicKeyPEM: reviewPublicKeyPEM,
            anchorStore: lifecycleAnchorStore,
            anchorAccount: lifecycleAnchorAccount,
        )
        switch Self.open(
            bundle: bundled,
            publicKeyPEM: lifecycleLedger.state.publicKeyPEM,
            expectedKeyID: lifecycleLedger.state.trustedKeyID,
            approvedProductionRelease: approvedProductionRelease,
            target: PassageTarget(bookID: "GEN", chapter: 1, verse: 1)
        ) {
        case let .opened(passage):
            initialBundledReaderState = try lifecycleLedger.isWithdrawn(
                corpusVersion: passage.integrity.corpusVersion
            )
                ? .unavailable(code: "CORPUS_WITHDRAWN")
                : .ready(passage)
        case let .rejected(rejection):
            initialBundledReaderState = .unavailable(code: rejection.code)
        }
        try Self.reconcileActivePointers(
            rootDirectory: rootDirectory,
            lifecycleLedger: lifecycleLedger,
            fileManager: fileManager
        )
        var excludedRoot = rootDirectory
        var resourceValues = URLResourceValues()
        resourceValues.isExcludedFromBackup = true
        try excludedRoot.setResourceValues(resourceValues)
        var excludedLifecycle = lifecycleDirectory
        try excludedLifecycle.setResourceValues(resourceValues)
    }

    private var publicKeyPEM: String { lifecycleLedger.state.publicKeyPEM }
    private var trustedKeyID: String { lifecycleLedger.state.trustedKeyID }
    private var compromisedKeyID: String? { lifecycleLedger.state.compromisedKeyID }

    public func install(
        _ option: NativeTranslationOption,
        progress: @escaping @Sendable (NativeTranslationDownloadProgress) -> Void = { _ in }
    ) async throws -> InstalledNativeTranslation {
        guard option.distribution == .available else {
            throw NativeTranslationLibraryError.translationNotDistributed
        }
        return try await install(option.endpoint, progress: progress)
    }

    public func install(
        _ endpoint: NativeTranslationEndpoint,
        progress: @escaping @Sendable (NativeTranslationDownloadProgress) -> Void = { _ in }
    ) async throws -> InstalledNativeTranslation {
        try requireTrustedActivation()
        guard bundledBundles[endpoint.translationID.rawValue] == nil else {
            throw NativeTranslationLibraryError.bundledReplacementRequiresAppRelease
        }
        guard !isErasingLocalData else { throw CancellationError() }
        let expectedGeneration = localDataGeneration
        let activationGeneration = issueActivationGeneration(for: endpoint.translationID)
        try Task.checkCancellation()
        let manifest = try await fetch(
            endpoint.request(for: endpoint.manifestURL),
            resumeURL: nil,
            progress: progress,
            expectedGeneration: expectedGeneration
        )
        try requireTrustedActivation()
        try requireCurrentActivationGeneration(
            activationGeneration,
            for: endpoint.translationID
        )
        guard Self.sha256(manifest) == endpoint.expectedManifestDigest else {
            throw NativeTranslationLibraryError.staleManifest
        }

        let resumeURL = self.resumeURL(for: endpoint.translationID)
        let package = try await fetch(
            endpoint.request(for: endpoint.packageURL),
            resumeURL: resumeURL,
            progress: progress,
            expectedGeneration: expectedGeneration
        )
        try requireTrustedActivation()
        try requireCurrentActivationGeneration(
            activationGeneration,
            for: endpoint.translationID
        )
        try Task.checkCancellation()
        try requireCurrentGeneration(expectedGeneration)

        let bundle = NativeTranslationBundle(manifest: manifest, package: package)
        let inspected = try Self.inspect(
            bundle: bundle,
            expectedTranslationID: endpoint.translationID.rawValue,
            publicKeyPEM: publicKeyPEM,
            expectedKeyID: trustedKeyID,
            approvedProductionRelease: approvedProductionRelease,
            availability: .downloaded
        )
        let requiredBytes = Int64(manifest.count) + Int64(package.count)
        guard try availableCapacity(rootDirectory) >= requiredBytes else {
            throw NativeTranslationLibraryError.lowStorage
        }
        try requireTrustedActivation()
        try requireCurrentActivationGeneration(
            activationGeneration,
            for: endpoint.translationID
        )
        try activate(
            bundle,
            translation: inspected,
            activationGeneration: activationGeneration
        )
        try? fileManager.removeItem(at: resumeURL)
        return inspected
    }

    public func bundledTranslationDetails() -> InstalledNativeTranslation {
        bundledTranslation
    }

    public nonisolated func allBundledTranslationDetails() -> [InstalledNativeTranslation] {
        [bundledTranslation] + bundledTranslations.values
            .filter { $0.translation.id != bundledTranslation.translation.id }
            .sorted { $0.translation.id < $1.translation.id }
    }

    public func installedTranslation(id: String) throws -> InstalledNativeTranslation {
        try Task.checkCancellation()
        try requireTrustedActivation()
        let translationID = try NativeTranslationID(id)
        if let bundled = bundledBundles[id] {
            try Task.checkCancellation()
            let installed = try Self.inspect(
                bundle: bundled,
                expectedTranslationID: id,
                publicKeyPEM: publicKeyPEM,
                expectedKeyID: trustedKeyID,
                approvedProductionRelease: approvedProductionRelease,
                availability: .bundled
            )
            try Task.checkCancellation()
            try requireEligible(installed)
            try Task.checkCancellation()
            return installed
        }
        let bundle = try activeBundle(id: translationID)
        try Task.checkCancellation()
        let installed = try Self.inspect(
            bundle: bundle,
            expectedTranslationID: id,
            publicKeyPEM: publicKeyPEM,
            expectedKeyID: trustedKeyID,
            approvedProductionRelease: approvedProductionRelease,
            availability: .downloaded
        )
        try Task.checkCancellation()
        try requireEligible(installed)
        try Task.checkCancellation()
        return installed
    }

    public func trustState() -> NativeCorpusTrustState {
        if lifecycleLedger.authorityFailed {
            return NativeCorpusTrustState(
                status: .unavailable,
                keyID: trustedKeyID,
                blockedActions: NativeCorpusTrustBlockedAction.allCases,
                reviewedRotationEvidenceDigests: lifecycleLedger.state
                    .reviewedRotationEvidenceDigests
            )
        }
        if let compromisedKeyID {
            return NativeCorpusTrustState(
                status: .compromised,
                keyID: compromisedKeyID,
                blockedActions: NativeCorpusTrustBlockedAction.allCases,
                reviewedRotationEvidenceDigests: lifecycleLedger.state
                    .reviewedRotationEvidenceDigests
            )
        }
        return NativeCorpusTrustState(
            status: .trusted,
            keyID: trustedKeyID,
            blockedActions: [],
            reviewedRotationEvidenceDigests: lifecycleLedger.state
                .reviewedRotationEvidenceDigests
        )
    }

    public func authorizeCorpusLifecycleAction(
        _ action: NativeCorpusTrustBlockedAction
    ) throws {
        try lifecycleLedger.requireAuthority()
        guard compromisedKeyID == nil else {
            throw NativeTranslationLibraryError.trustKeyCompromised
        }
        _ = action
    }

    @discardableResult
    public func learnSignedStatus(_ manifest: Data) throws -> SignedCorpusManifestStatus {
        try requireTrustedActivation()
        let verification = CorpusVerifier.verifySignedManifestStatus(
            manifest: manifest,
            publicKeyPEM: publicKeyPEM,
            expectedKeyID: trustedKeyID
        )
        guard verification.accepted, let status = verification.status else {
            throw NativeTranslationLibraryError.verificationFailed(code: verification.code)
        }
        if try lifecycleLedger.isStatusReplay(status) {
            try lifecycleLedger.recordStatus(manifest, rejected: true)
            throw NativeTranslationLibraryError.statusEvidenceRewriteProhibited
        }
        try lifecycleLedger.recordStatus(manifest, rejected: false)
        return status
    }

    public func markTrustKeyCompromised(_ keyID: String) throws {
        guard keyID == trustedKeyID else {
            throw NativeTranslationLibraryError.trustRotationInvalid
        }
        try lifecycleLedger.recordCompromise(keyID)
    }

    public func applyReviewedTrustKeyRotation(_ artifact: Data) throws {
        guard compromisedKeyID != nil else {
            throw NativeTranslationLibraryError.trustRotationInvalid
        }
        do {
            try lifecycleLedger.recordRotation(artifact)
        } catch let error as NativeTranslationLibraryError {
            if error == .lifecycleAuthorityUnavailable { throw error }
            throw NativeTranslationLibraryError.trustRotationInvalid
        } catch {
            throw NativeTranslationLibraryError.trustRotationInvalid
        }
    }

    public func lifecycleEvidence() -> [NativeCorpusLifecycleEvidence] {
        lifecycleLedger.evidence()
    }

    public func open(
        translationID: String,
        target: PassageTarget
    ) -> NativeReaderState {
        do {
            try lifecycleLedger.requireAuthority()
            let requestedID = try NativeTranslationID(translationID)
            try requireKnownVersionReadable(for: requestedID)
            let bundle = try bundle(for: requestedID)
            switch Self.open(
                bundle: bundle,
                publicKeyPEM: publicKeyPEM,
                expectedKeyID: trustedKeyID,
                approvedProductionRelease: approvedProductionRelease,
                target: target
            ) {
            case let .opened(passage):
                guard passage.translation.id == requestedID.rawValue else {
                    return .unavailable(code: "TRANSLATION_MISMATCH")
                }
                guard try !lifecycleLedger.isWithdrawn(
                    corpusVersion: passage.integrity.corpusVersion
                ) else {
                    return .unavailable(code: "CORPUS_WITHDRAWN")
                }
                return .ready(passage)
            case let .rejected(rejection):
                return .unavailable(code: rejection.code)
            }
        } catch NativeTranslationLibraryError.lifecycleAuthorityUnavailable {
            return .unavailable(code: "CORPUS_LIFECYCLE_UNAVAILABLE")
        } catch NativeTranslationLibraryError.corpusWithdrawn {
            return .unavailable(code: "CORPUS_WITHDRAWN")
        } catch {
            return .unavailable(code: "TRANSLATION_NOT_INSTALLED")
        }
    }

    public func search(
        translationID: String,
        query: String,
        scope: ScriptureSearchScope = .all
    ) throws -> [ScriptureSearchHit] {
        try Task.checkCancellation()
        try lifecycleLedger.requireAuthority()
        let requestedID = try NativeTranslationID(translationID)
        try requireKnownVersionReadable(for: requestedID)
        let bundle = try bundle(for: requestedID)
        // This synchronous actor call uses one freshly verified immutable bundle.
        // A later request must read and verify its then-current active bundle again.
        let reader: VerifiedNativeCorpusReader
        switch Self.load(
            bundle: bundle,
            publicKeyPEM: publicKeyPEM,
            expectedKeyID: trustedKeyID,
            approvedProductionRelease: approvedProductionRelease
        ) {
        case let .loaded(verifiedReader):
            reader = verifiedReader
        case let .rejected(rejection):
            throw NativeTranslationLibraryError.verificationFailed(code: rejection.code)
        }
        let installed = try Self.inspect(
            opened: reader.open(target: PassageTarget(bookID: "GEN", chapter: 1, verse: 1)),
            bundle: bundle,
            expectedTranslationID: requestedID.rawValue,
            expectedKeyID: trustedKeyID,
            availability: bundledBundles[requestedID.rawValue] != nil ? .bundled : .downloaded
        )
        try requireReadable(installed)
        try Task.checkCancellation()
        switch reader.search(query: query, scope: scope) {
        case let .found(hits):
            return hits
        case let .rejected(rejection):
            throw NativeTranslationLibraryError.verificationFailed(code: rejection.code)
        }
    }

    public func searchExactWord(
        translationID: String,
        query: String
    ) throws -> [ScriptureSearchHit] {
        try search(translationID: translationID, query: query)
    }

    public func remove(translationID: String) throws {
        guard !isErasingLocalData else { throw CancellationError() }
        let translationID = try NativeTranslationID(translationID)
        guard bundledBundles[translationID.rawValue] == nil else {
            throw NativeTranslationLibraryError.bundledTranslationRequired
        }
        _ = issueActivationGeneration(for: translationID)
        guard let active = try lifecycleLedger.activeRelease(
            translationID: translationID.rawValue
        ) else {
            throw NativeTranslationLibraryError.notInstalled
        }
        let releaseManifest = try activeBundle(id: translationID).manifest
        try lifecycleLedger.recordRemoval(
            translationID: translationID.rawValue,
            corpusVersion: active.corpusVersion,
            releaseBinding: active.releaseBinding,
            releaseManifest: releaseManifest,
            fromManifestDigest: active.manifestDigest
        )
        do {
            let pointerURL = activePointerURL(for: translationID)
            if fileManager.fileExists(atPath: pointerURL.path) {
                try fileManager.removeItem(at: pointerURL)
            }
            let translationRoot = versionsDirectory
                .appending(path: translationID.rawValue, directoryHint: .isDirectory)
            if fileManager.fileExists(atPath: translationRoot.path) {
                try fileManager.removeItem(at: translationRoot)
            }
            let resumeURL = resumeURL(for: translationID)
            if fileManager.fileExists(atPath: resumeURL.path) {
                try fileManager.removeItem(at: resumeURL)
            }
        } catch {
            throw NativeTranslationLibraryError.activationPublicationFailed
        }
    }

    @discardableResult
    public func rollbackDownloadedTranslation(
        translationID: String,
        toManifestDigest: String
    ) throws -> InstalledNativeTranslation {
        try requireTrustedActivation()
        guard !isErasingLocalData else { throw CancellationError() }
        let translationID = try NativeTranslationID(translationID)
        _ = issueActivationGeneration(for: translationID)
        guard bundledBundles[translationID.rawValue] == nil else {
            throw NativeTranslationLibraryError.bundledReplacementRequiresAppRelease
        }
        guard toManifestDigest.range(
            of: "^[a-f0-9]{64}$",
            options: .regularExpression
        ) != nil else {
            throw NativeTranslationLibraryError.rollbackUnavailable
        }
        guard
            let current = try lifecycleLedger.activeRelease(
                translationID: translationID.rawValue
            ),
            current.manifestDigest != toManifestDigest
        else {
            throw NativeTranslationLibraryError.rollbackUnavailable
        }
        guard let directory = try retainedDirectory(
            for: translationID,
            manifestDigest: toManifestDigest
        ) else {
            throw NativeTranslationLibraryError.rollbackUnavailable
        }
        let bundle = try loadBundle(at: directory)
        let installed = try Self.inspect(
            bundle: bundle,
            expectedTranslationID: translationID.rawValue,
            publicKeyPEM: publicKeyPEM,
            expectedKeyID: trustedKeyID,
            approvedProductionRelease: approvedProductionRelease,
            availability: .downloaded
        )
        try requireEligible(installed)
        let corpusIdentityDigest = try Self.corpusIdentityDigest(installed)
        try lifecycleLedger.requireCorpusVersionIdentity(
            corpusVersion: installed.corpusVersion,
            corpusIdentityDigest: corpusIdentityDigest
        )
        let pointer = ActivePointer(
            corpusVersion: installed.corpusVersion,
            manifestDigest: installed.manifestDigest
        )
        try lifecycleLedger.recordRollback(
            translationID: translationID.rawValue,
            corpusVersion: installed.corpusVersion,
            corpusIdentityDigest: corpusIdentityDigest,
            releaseBinding: Self.releaseBinding(installed),
            releaseManifest: bundle.manifest,
            approvedProductionRelease: approvedProductionRelease,
            fromManifestDigest: current.manifestDigest,
            toManifestDigest: installed.manifestDigest
        )
        do {
            try publish(pointer, for: translationID)
        } catch {
            throw NativeTranslationLibraryError.activationPublicationFailed
        }
        return installed
    }

    public func eraseAllLocalData() async throws {
        guard !isErasingLocalData else {
            throw NativeTranslationLibraryError.activationFailed
        }
        isErasingLocalData = true
        defer { isErasingLocalData = false }
        localDataGeneration &+= 1
        await downloader.cancelAll()
        do {
            for (translationID, active) in lifecycleLedger.state.activeReleases.sorted(
                by: { $0.key < $1.key }
            ) {
                try lifecycleLedger.recordRemoval(
                    translationID: translationID,
                    corpusVersion: active.corpusVersion,
                    releaseBinding: active.releaseBinding,
                    releaseManifest: active.releaseManifest,
                    fromManifestDigest: active.manifestDigest
                )
            }
            try Self.eraseStoredLocalData(at: rootDirectory)
        } catch {
            throw NativeTranslationLibraryError.activationFailed
        }
    }

    nonisolated static func eraseStoredLocalData(at rootDirectory: URL) throws {
        let standardizedRoot = rootDirectory.standardizedFileURL
        let rootDirectory = try canonicalStorageDirectory(
            rootDirectory,
            fileManager: .default
        )
        guard rootDirectory.path == standardizedRoot.path else {
            throw NativeTranslationLibraryError.activationFailed
        }
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(
            atPath: rootDirectory.path,
            isDirectory: &isDirectory
        ) else {
            return
        }
        guard isDirectory.boolValue else {
            throw NativeTranslationLibraryError.activationFailed
        }
        for item in try FileManager.default.contentsOfDirectory(
            at: rootDirectory,
            includingPropertiesForKeys: nil
        ) {
            try FileManager.default.removeItem(at: item)
        }
    }

    private nonisolated static func canonicalStorageDirectory(
        _ requestedURL: URL,
        fileManager: FileManager
    ) throws -> URL {
        guard requestedURL.isFileURL else {
            throw NativeTranslationLibraryError.activationFailed
        }
        var existingAncestor = requestedURL.standardizedFileURL
        var missingComponents: [String] = []
        var isDirectory = ObjCBool(false)
        while !fileManager.fileExists(
            atPath: existingAncestor.path,
            isDirectory: &isDirectory
        ) {
            if (try? fileManager.destinationOfSymbolicLink(
                atPath: existingAncestor.path
            )) != nil {
                throw NativeTranslationLibraryError.activationFailed
            }
            let component = existingAncestor.lastPathComponent
            let parent = existingAncestor.deletingLastPathComponent()
            guard !component.isEmpty, parent.path != existingAncestor.path else {
                throw NativeTranslationLibraryError.activationFailed
            }
            missingComponents.append(component)
            existingAncestor = parent
        }
        guard isDirectory.boolValue else {
            throw NativeTranslationLibraryError.activationFailed
        }
        var canonical = existingAncestor.resolvingSymlinksInPath().standardizedFileURL
        for component in missingComponents.reversed() {
            canonical.append(path: component, directoryHint: .isDirectory)
        }
        return canonical.standardizedFileURL
    }

    private nonisolated static func isSameOrDescendant(
        _ candidate: URL,
        of directory: URL
    ) -> Bool {
        let candidateComponents = candidate.standardizedFileURL.pathComponents
        let directoryComponents = directory.standardizedFileURL.pathComponents
        guard candidateComponents.count >= directoryComponents.count else { return false }
        return candidateComponents.prefix(directoryComponents.count)
            .elementsEqual(directoryComponents)
    }

    private func fetch(
        _ request: URLRequest,
        resumeURL: URL?,
        progress: @escaping @Sendable (NativeTranslationDownloadProgress) -> Void,
        useSavedResumeData: Bool = true,
        expectedGeneration: Int
    ) async throws -> Data {
        let resumeData = useSavedResumeData ? resumeURL.flatMap {
            loadResumeData(for: request, at: $0)
        } : nil
        do {
            let downloaded = try await downloader.download(
                request,
                resumeData: resumeData,
                progress: progress
            )
            try Task.checkCancellation()
            try requireCurrentGeneration(expectedGeneration)
            return downloaded
        } catch is CancellationError {
            throw CancellationError()
        } catch let error as NativeTranslationDownloadError {
            switch error {
            case let .interrupted(data):
                try requireCurrentGeneration(expectedGeneration)
                if let resumeURL, !data.isEmpty {
                    try saveResumeData(data, for: request, at: resumeURL)
                }
                throw NativeTranslationLibraryError.interrupted
            case .deliveryFailed:
                if resumeData != nil, let resumeURL {
                    try? fileManager.removeItem(at: resumeURL)
                    return try await fetch(
                        request,
                        resumeURL: resumeURL,
                        progress: progress,
                        useSavedResumeData: false,
                        expectedGeneration: expectedGeneration
                    )
                }
                throw NativeTranslationLibraryError.deliveryFailed
            }
        } catch {
            throw NativeTranslationLibraryError.deliveryFailed
        }
    }

    private func requireCurrentGeneration(_ expectedGeneration: Int) throws {
        guard localDataGeneration == expectedGeneration else {
            throw CancellationError()
        }
    }

    private func loadResumeData(for request: URLRequest, at url: URL) -> Data? {
        guard
            let requestURL = request.url,
            NativeTranslationEndpoint.isFirstPartyHTTPS(requestURL),
            let encoded = try? Data(contentsOf: url),
            let envelope = try? JSONDecoder().decode(ResumeEnvelope.self, from: encoded),
            envelope.version == 1,
            envelope.requestURL == requestURL.absoluteString,
            envelope.bindingDigest == Self.resumeBindingDigest(
                requestURL: envelope.requestURL,
                resumeData: envelope.resumeData
            )
        else {
            try? fileManager.removeItem(at: url)
            return nil
        }
        return envelope.resumeData
    }

    private func saveResumeData(_ data: Data, for request: URLRequest, at url: URL) throws {
        guard
            let requestURL = request.url,
            NativeTranslationEndpoint.isFirstPartyHTTPS(requestURL)
        else {
            throw NativeTranslationLibraryError.deliveryFailed
        }
        try fileManager.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let requestURLString = requestURL.absoluteString
        let envelope = ResumeEnvelope(
            version: 1,
            requestURL: requestURLString,
            resumeData: data,
            bindingDigest: Self.resumeBindingDigest(
                requestURL: requestURLString,
                resumeData: data
            )
        )
        try JSONEncoder().encode(envelope).write(to: url, options: .atomic)
    }

    private static func resumeBindingDigest(requestURL: String, resumeData: Data) -> String {
        var boundData = Data("patribible.resume.v1\0\(requestURL)\0".utf8)
        boundData.append(resumeData)
        return sha256(boundData)
    }

    private func activate(
        _ bundle: NativeTranslationBundle,
        translation: InstalledNativeTranslation,
        activationGeneration: Int
    ) throws {
        try requireTrustedActivation()
        try requireEligible(translation)
        let translationID = try NativeTranslationID(translation.translation.id)
        try requireCurrentActivationGeneration(activationGeneration, for: translationID)
        let corpusVersion = try NativeCorpusVersion(translation.corpusVersion)
        let corpusIdentityDigest = try Self.corpusIdentityDigest(translation)
        try lifecycleLedger.requireCorpusVersionIdentity(
            corpusVersion: corpusVersion.rawValue,
            corpusIdentityDigest: corpusIdentityDigest
        )
        let translationRoot = versionsDirectory
            .appending(path: translation.translation.id, directoryHint: .isDirectory)
        let finalDirectory = translationRoot
            .appending(path: corpusVersion.rawValue, directoryHint: .isDirectory)
            .appending(path: translation.manifestDigest, directoryHint: .isDirectory)
        let stagingDirectory = stagingDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        do {
            try fileManager.createDirectory(at: stagingDirectory, withIntermediateDirectories: true)
            try bundle.manifest.write(
                to: stagingDirectory.appending(path: "manifest.json"),
                options: .atomic
            )
            try bundle.package.write(
                to: stagingDirectory.appending(path: "package.json"),
                options: .atomic
            )
            try fileManager.createDirectory(
                at: finalDirectory.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            if fileManager.fileExists(atPath: finalDirectory.path) {
                let existing = try loadBundle(at: finalDirectory)
                guard existing == bundle else {
                    throw NativeTranslationLibraryError.activationFailed
                }
                try fileManager.removeItem(at: stagingDirectory)
            } else {
                try fileManager.moveItem(at: stagingDirectory, to: finalDirectory)
            }
            let pointer = ActivePointer(
                corpusVersion: corpusVersion.rawValue,
                manifestDigest: translation.manifestDigest
            )
            try requireTrustedActivation()
            try requireCurrentActivationGeneration(activationGeneration, for: translationID)
            let current = try lifecycleLedger.activeRelease(
                translationID: translationID.rawValue
            )
            if current?.manifestDigest != translation.manifestDigest {
                try lifecycleLedger.recordActivation(
                    translationID: translationID.rawValue,
                    corpusVersion: translation.corpusVersion,
                    corpusIdentityDigest: corpusIdentityDigest,
                    releaseBinding: Self.releaseBinding(translation),
                    releaseManifest: bundle.manifest,
                    approvedProductionRelease: approvedProductionRelease,
                    fromManifestDigest: current?.manifestDigest,
                    toManifestDigest: translation.manifestDigest
                )
            }
            do {
                try publish(pointer, for: translationID)
            } catch {
                throw NativeTranslationLibraryError.activationPublicationFailed
            }
        } catch let error as NativeTranslationLibraryError {
            try? fileManager.removeItem(at: stagingDirectory)
            throw error
        } catch let error as CocoaError where error.code == .fileWriteOutOfSpace {
            try? fileManager.removeItem(at: stagingDirectory)
            throw NativeTranslationLibraryError.lowStorage
        } catch {
            try? fileManager.removeItem(at: stagingDirectory)
            throw NativeTranslationLibraryError.activationFailed
        }
    }

    private func activeBundle(id: NativeTranslationID) throws -> NativeTranslationBundle {
        guard let authoritative = try lifecycleLedger.activeRelease(
            translationID: id.rawValue
        ) else {
            throw NativeTranslationLibraryError.notInstalled
        }
        let pointer = try JSONDecoder().decode(
            ActivePointer.self,
            from: Data(contentsOf: activePointerURL(for: id))
        )
        guard
            (try? NativeCorpusVersion(pointer.corpusVersion)) != nil,
            pointer.corpusVersion == authoritative.corpusVersion,
            pointer.manifestDigest == authoritative.manifestDigest
        else {
            throw NativeTranslationLibraryError.notInstalled
        }
        let directory = versionsDirectory
            .appending(path: id.rawValue, directoryHint: .isDirectory)
            .appending(path: pointer.corpusVersion, directoryHint: .isDirectory)
            .appending(path: pointer.manifestDigest, directoryHint: .isDirectory)
        let bundle = try loadBundle(at: directory)
        let rawIdentity = try Self.rawCorpusIdentity(in: bundle)
        guard
            Self.sha256(bundle.manifest) == pointer.manifestDigest,
            rawIdentity.corpusVersion == pointer.corpusVersion
        else {
            throw NativeTranslationLibraryError.notInstalled
        }
        return bundle
    }

    private static func rawCorpusIdentity(
        in bundle: NativeTranslationBundle
    ) throws -> (corpusVersion: String, corpusDigest: String) {
        guard
            let package = try JSONSerialization.jsonObject(with: bundle.package) as? [String: Any],
            let encodedCorpus = package["corpusBytes"] as? String,
            let corpusBytes = Data(base64Encoded: encodedCorpus),
            let corpus = try JSONSerialization.jsonObject(with: corpusBytes) as? [String: Any],
            let corpusVersion = corpus["corpusVersion"] as? String,
            (try? NativeCorpusVersion(corpusVersion)) != nil
        else {
            throw NativeTranslationLibraryError.activationFailed
        }
        return (corpusVersion, sha256(corpusBytes))
    }

    private func bundle(for id: NativeTranslationID) throws -> NativeTranslationBundle {
        try bundledBundles[id.rawValue] ?? activeBundle(id: id)
    }

    private func loadBundle(at directory: URL) throws -> NativeTranslationBundle {
        NativeTranslationBundle(
            manifest: try Data(contentsOf: directory.appending(path: "manifest.json")),
            package: try Data(contentsOf: directory.appending(path: "package.json"))
        )
    }

    private static func inspect(
        bundle: NativeTranslationBundle,
        expectedTranslationID: String,
        publicKeyPEM: String,
        expectedKeyID: String,
        approvedProductionRelease: NativeApprovedProductionRelease?,
        availability: InstalledNativeTranslation.Availability
    ) throws -> InstalledNativeTranslation {
        try inspect(
            opened: open(
                bundle: bundle,
                publicKeyPEM: publicKeyPEM,
                expectedKeyID: expectedKeyID,
                approvedProductionRelease: approvedProductionRelease,
                target: PassageTarget(bookID: "GEN", chapter: 1, verse: 1)
            ),
            bundle: bundle,
            expectedTranslationID: expectedTranslationID,
            expectedKeyID: expectedKeyID,
            availability: availability
        )
    }

    private static func inspect(
        opened: NativeCorpusOpenResult,
        bundle: NativeTranslationBundle,
        expectedTranslationID: String,
        expectedKeyID: String,
        availability: InstalledNativeTranslation.Availability
    ) throws -> InstalledNativeTranslation {
        switch opened {
        case let .opened(passage):
            guard passage.translation.id == expectedTranslationID else {
                throw NativeTranslationLibraryError.translationMismatch
            }
            return InstalledNativeTranslation(
                translation: passage.translation,
                corpusVersion: passage.integrity.corpusVersion,
                sourceSnapshotDigest: passage.integrity.manifest.sourceSnapshotDigest,
                corpusDigest: passage.integrity.corpusDigest,
                canonDigest: passage.integrity.manifest.canonDigest,
                canonID: passage.canonID,
                packageDigest: passage.integrity.manifest.packageDigest,
                indexDigest: passage.integrity.manifest.indexDigest,
                manifestID: passage.integrity.manifest.id,
                manifestDigest: sha256(bundle.manifest),
                signingKeyID: expectedKeyID,
                availability: availability
            )
        case let .rejected(rejection):
            throw NativeTranslationLibraryError.verificationFailed(code: rejection.code)
        }
    }

    private static func load(
        bundle: NativeTranslationBundle,
        publicKeyPEM: String,
        expectedKeyID: String,
        approvedProductionRelease: NativeApprovedProductionRelease?
    ) -> NativeCorpusLoadResult {
        if let reader = bundle.canonicalReadingReader {
            guard let release = approvedProductionRelease, release.manifest == bundle.manifest,
                  release.approval == bundle.canonicalReleaseApproval else {
                return .rejected(CorpusRejection(code: "READING_CONTENT_IDENTITY_INVALID"))
            }
            return .loaded(reader)
        }
        let manifestDigest = sha256(bundle.manifest)
        if manifestDigest == ApprovedNetEdition.manifestDigest {
            return NativeCorpusReader.loadApprovedNet(manifest: bundle.manifest, package: bundle.package,
                publicKeyPEM: publicKeyPEM, expectedKeyID: expectedKeyID)
        }
        if let edition = ApprovedAdditionalEdition.matching(manifestDigest: manifestDigest) {
            return NativeCorpusReader.loadApprovedAdditionalEdition(
                edition: edition, manifest: bundle.manifest, package: bundle.package,
                publicKeyPEM: publicKeyPEM, expectedKeyID: expectedKeyID
            )
        }
        if let release = approvedProductionRelease {
            return NativeCorpusReader.loadApprovedProduction(
                binding: bundle.manifest,
                package: bundle.package,
                releaseManifest: release.manifest,
                releaseApproval: release.approval
            )
        }
        return NativeCorpusReader.load(
            manifest: bundle.manifest,
            package: bundle.package,
            publicKeyPEM: publicKeyPEM,
            expectedKeyID: expectedKeyID
        )
    }

    private static func open(
        bundle: NativeTranslationBundle,
        publicKeyPEM: String,
        expectedKeyID: String,
        approvedProductionRelease: NativeApprovedProductionRelease?,
        target: PassageTarget
    ) -> NativeCorpusOpenResult {
        switch load(
            bundle: bundle,
            publicKeyPEM: publicKeyPEM,
            expectedKeyID: expectedKeyID,
            approvedProductionRelease: approvedProductionRelease
        ) {
        case let .loaded(reader): reader.open(target: target)
        case let .rejected(rejection): .rejected(rejection)
        }
    }

    private static func sha256(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    private static func corpusIdentityDigest(
        _ installed: InstalledNativeTranslation
    ) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return sha256(try encoder.encode(CorpusIdentity(
            corpusVersion: installed.corpusVersion,
            sourceSnapshotDigest: installed.sourceSnapshotDigest,
            corpusDigest: installed.corpusDigest,
            canonDigest: installed.canonDigest,
            translation: TranslationIdentity(
                id: installed.translation.id,
                name: installed.translation.name,
                edition: installed.translation.edition,
                rightsNotice: installed.translation.rightsNotice,
                requiredNotice: installed.translation.requiredNotice,
                officialSource: installed.translation.officialSource,
                sourceDate: installed.translation.sourceDate
            )
        )))
    }

    private func requireTrustedActivation() throws {
        try authorizeCorpusLifecycleAction(.activation)
    }

    private func requireEligible(_ installed: InstalledNativeTranslation) throws {
        try requireReadable(installed)
        if try lifecycleLedger.releaseStatus(
            binding: Self.releaseBinding(installed)
        ) == "quarantined" {
            throw NativeTranslationLibraryError.verificationFailed(code: "STATUS_NOT_APPROVED")
        }
    }

    private func requireReadable(_ installed: InstalledNativeTranslation) throws {
        try lifecycleLedger.requireAuthority()
        guard try !lifecycleLedger.isWithdrawn(corpusVersion: installed.corpusVersion) else {
            throw NativeTranslationLibraryError.corpusWithdrawn
        }
    }

    private func requireKnownVersionReadable(for id: NativeTranslationID) throws {
        let corpusVersion: String
        if let bundled = bundledTranslations[id.rawValue] {
            corpusVersion = bundled.corpusVersion
        } else {
            guard let active = try lifecycleLedger.activeRelease(translationID: id.rawValue) else {
                throw NativeTranslationLibraryError.notInstalled
            }
            corpusVersion = active.corpusVersion
        }
        guard try !lifecycleLedger.isWithdrawn(corpusVersion: corpusVersion) else {
            throw NativeTranslationLibraryError.corpusWithdrawn
        }
    }

    private static func statusRank(_ status: String) -> Int {
        switch status {
        case "approved": 0
        case "quarantined": 1
        case "withdrawn": 2
        default: -1
        }
    }

    private static func releaseBinding(_ installed: InstalledNativeTranslation) -> String {
        [
            installed.manifestID,
            installed.corpusDigest,
            installed.packageDigest,
            installed.indexDigest,
        ].joined(separator: ":")
    }

    private func issueActivationGeneration(for id: NativeTranslationID) -> Int {
        let next = (activationGenerations[id.rawValue] ?? 0) + 1
        activationGenerations[id.rawValue] = next
        return next
    }

    private func requireCurrentActivationGeneration(
        _ generation: Int,
        for id: NativeTranslationID
    ) throws {
        guard activationGenerations[id.rawValue] == generation else {
            throw NativeTranslationLibraryError.activationSuperseded
        }
    }

    private func publish(_ pointer: ActivePointer, for id: NativeTranslationID) throws {
        try fileManager.createDirectory(at: activeDirectory, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        try encoder.encode(pointer).write(to: activePointerURL(for: id), options: .atomic)
    }

    private static func reconcileActivePointers(
        rootDirectory: URL,
        lifecycleLedger: NativeCorpusLifecycleLedger,
        fileManager: FileManager
    ) throws {
        try lifecycleLedger.requireAuthority()
        let activeDirectory = rootDirectory.appending(path: "active", directoryHint: .isDirectory)
        let versionsDirectory = rootDirectory.appending(path: "versions", directoryHint: .isDirectory)
        try fileManager.createDirectory(at: activeDirectory, withIntermediateDirectories: true)
        let authoritative = lifecycleLedger.state.activeReleases
        let pointerURLs = try fileManager.contentsOfDirectory(
            at: activeDirectory,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        )
        for pointerURL in pointerURLs {
            guard
                pointerURL.pathExtension == "json",
                let id = try? NativeTranslationID(pointerURL.deletingPathExtension().lastPathComponent),
                authoritative[id.rawValue] != nil
            else {
                try fileManager.removeItem(at: pointerURL)
                continue
            }
        }
        for (rawID, activation) in authoritative {
            let id = try NativeTranslationID(rawID)
            let translationVersions = versionsDirectory
                .appending(path: rawID, directoryHint: .isDirectory)
            guard fileManager.fileExists(atPath: translationVersions.path) else {
                let pointerURL = activeDirectory.appending(path: "\(id.rawValue).json")
                if fileManager.fileExists(atPath: pointerURL.path) {
                    try fileManager.removeItem(at: pointerURL)
                }
                continue
            }
            let directory = translationVersions
                .appending(path: activation.corpusVersion, directoryHint: .isDirectory)
                .appending(path: activation.manifestDigest, directoryHint: .isDirectory)
            let bundle = NativeTranslationBundle(
                manifest: try Data(contentsOf: directory.appending(path: "manifest.json")),
                package: try Data(contentsOf: directory.appending(path: "package.json"))
            )
            let rawIdentity = try Self.rawCorpusIdentity(in: bundle)
            guard
                Self.sha256(bundle.manifest) == activation.manifestDigest,
                rawIdentity.corpusVersion == activation.corpusVersion
            else {
                throw NativeTranslationLibraryError.lifecycleAuthorityUnavailable
            }
            // The ledger proves this exact manifest was verified before activation. Avoid
            // re-verifying it with a rotated key here so the library can start and replace an
            // old-key release; every passage operation still verifies against current trust.
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
            try encoder.encode(ActivePointer(
                corpusVersion: activation.corpusVersion,
                manifestDigest: activation.manifestDigest
            )).write(
                to: activeDirectory.appending(path: "\(id.rawValue).json"),
                options: .atomic
            )
        }
    }

    private func retainedDirectory(
        for id: NativeTranslationID,
        manifestDigest: String
    ) throws -> URL? {
        let translationRoot = versionsDirectory
            .appending(path: id.rawValue, directoryHint: .isDirectory)
        guard fileManager.fileExists(atPath: translationRoot.path) else { return nil }
        let versions = try fileManager.contentsOfDirectory(
            at: translationRoot,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        )
        var match: URL?
        for version in versions {
            let candidate = version
                .appending(path: manifestDigest, directoryHint: .isDirectory)
            guard fileManager.fileExists(atPath: candidate.path) else { continue }
            guard match == nil else {
                throw NativeTranslationLibraryError.rollbackUnavailable
            }
            match = candidate
        }
        return match
    }

    private var versionsDirectory: URL {
        rootDirectory.appending(path: "versions", directoryHint: .isDirectory)
    }

    private var stagingDirectory: URL {
        rootDirectory.appending(path: "staging", directoryHint: .isDirectory)
    }

    private var activeDirectory: URL {
        rootDirectory.appending(path: "active", directoryHint: .isDirectory)
    }

    private func activePointerURL(for id: NativeTranslationID) -> URL {
        activeDirectory.appending(path: "\(id.rawValue).json")
    }

    private func resumeURL(for id: NativeTranslationID) -> URL {
        rootDirectory
            .appending(path: "resume", directoryHint: .isDirectory)
            .appending(path: "\(id.rawValue).data")
    }
}
