import CorpusVerifier
import Foundation
import SwiftUI

enum NativePrivacyDisclosure {
    static let privacyPolicyURL = URL(string: "https://patribible.com/privacy")!
    static let privacyChoicesURL = URL(string: "https://patribible.com/privacy#choices")!
    static let supportPageURL = URL(string: "https://patribible.com/support")!
    static let supportAddress = "support@patribible.com"

    static let offlineSummary = [
        "Reading and Exact search run on this iPhone. Search terms are discarded when you close Exact.",
        "Your reading position, highlights, saved folders, reading places and display choices stay on this iPhone. Your local profile can be exported for backup or transfer.",
        "Erase All Local Data clears those records and returns to the verified King James Version first-launch defaults. Exported files stay wherever you saved them.",
        "Support diagnostics are prepared only when you ask. Review them before sending through your mail app."
    ]
}

struct NativeSupportEvidenceField: Equatable, Identifiable, Sendable {
    enum Kind: String, CaseIterable, Sendable {
        case productBuild
        case operatingSystem
        case coarseDeviceClass
        case connectivity
        case storage
        case integrity
        case errorResult

        var label: String {
            switch self {
            case .productBuild: "Product / build"
            case .operatingSystem: "Operating system"
            case .coarseDeviceClass: "Device class"
            case .connectivity: "Connectivity"
            case .storage: "Local storage"
            case .integrity: "Corpus integrity"
            case .errorResult: "Error result"
            }
        }
    }

    let kind: Kind
    let value: String

    var id: Kind { kind }
    var label: String { kind.label }
}

struct NativeSupportEvidence: Equatable, Sendable {
    enum ProductBuild: Equatable, Sendable {
#if !PATRIBIBLE_APPSTORE
        case fixture
#endif
        case release(version: String, build: Int)
        case unavailable

        static func current(in bundle: Bundle = .main) -> ProductBuild {
            guard
                let version = bundle.object(
                    forInfoDictionaryKey: "CFBundleShortVersionString"
                ) as? String,
                version.count <= 24,
                version.range(of: "^[0-9]+(?:\\.[0-9]+){0,3}$", options: .regularExpression) != nil,
                let buildText = bundle.object(
                    forInfoDictionaryKey: "CFBundleVersion"
                ) as? String,
                let build = Int(buildText),
                build >= 0
            else {
                return .unavailable
            }
            return .release(version: version, build: build)
        }

        fileprivate var supportValue: String {
            switch self {
#if !PATRIBIBLE_APPSTORE
            case .fixture: "Patri Bible / fixture build"
#endif
            case let .release(version, build): "Patri Bible \(version) (\(build))"
            case .unavailable: "Patri Bible / build unavailable"
            }
        }
    }

    enum CoarseDeviceClass: String, Sendable {
        case iPhone = "iPhone"
    }

    enum Connectivity: String, Sendable {
        case online = "Online"
        case offline = "Offline"
        case notChecked = "Not checked"
    }

    enum Storage: String, Sendable {
        case available = "Available"
        case unavailable = "Unavailable"
    }

    enum Integrity: String, Sendable {
        case verified = "Verified"
        case unavailable = "Unavailable"
    }

    enum ErrorResult: String, Equatable, Sendable {
        case none
        case deliveryUnavailable
        case storageUnavailable
        case integrityUnavailable
        case other

        static func sanitized(code: String?) -> ErrorResult {
            switch code {
            case nil: .none
            case "DELIVERY_FAILED", "TRANSLATION_UNAVAILABLE", "TRANSLATION_NOT_INSTALLED":
                .deliveryUnavailable
            case "READER_STATE_CORRUPT", "READER_STATE_UNAVAILABLE":
                .storageUnavailable
            case "BAD_SIGNATURE", "PACKAGE_DIGEST_MISMATCH", "MANIFEST_DIGEST_MISMATCH",
                "PASSAGE_TARGET_INVALID", "PASSAGE_TARGET_STALE":
                .integrityUnavailable
            default:
                .other
            }
        }

        fileprivate var supportValue: String {
            switch self {
            case .none: "None"
            case .deliveryUnavailable: "Delivery unavailable"
            case .storageUnavailable: "Local storage unavailable"
            case .integrityUnavailable: "Corpus verification unavailable"
            case .other: "Other error"
            }
        }
    }

    private(set) var fields: [NativeSupportEvidenceField]

    private init(fields: [NativeSupportEvidenceField]) {
        self.fields = fields
    }

    static func prepare(
        productBuild: ProductBuild,
        operatingSystemMajor: Int,
        coarseDeviceClass: CoarseDeviceClass,
        connectivity: Connectivity,
        storage: Storage,
        integrity: Integrity,
        error: ErrorResult
    ) -> NativeSupportEvidence {
        NativeSupportEvidence(fields: [
            field(.productBuild, productBuild.supportValue),
            field(.operatingSystem, "iOS \(max(0, operatingSystemMajor))"),
            field(.coarseDeviceClass, coarseDeviceClass.rawValue),
            field(.connectivity, connectivity.rawValue),
            field(.storage, storage.rawValue),
            field(.integrity, integrity.rawValue),
            field(.errorResult, error.supportValue),
        ])
    }

    mutating func remove(_ kind: NativeSupportEvidenceField.Kind) {
        fields.removeAll { $0.kind == kind }
    }

    var emailBody: String {
        (["Support Evidence (prepared locally)"] + fields.map {
            "\($0.label): \($0.value)"
        }).joined(separator: "\n")
    }

    var emailDraftURL: URL? {
        var components = URLComponents()
        components.scheme = "mailto"
        components.path = NativePrivacyDisclosure.supportAddress
        components.queryItems = [
            URLQueryItem(name: "subject", value: "Patri Bible Support"),
            URLQueryItem(name: "body", value: emailBody),
        ]
        return components.url
    }

    private static func field(
        _ kind: NativeSupportEvidenceField.Kind,
        _ value: String
    ) -> NativeSupportEvidenceField {
        NativeSupportEvidenceField(kind: kind, value: value)
    }

}

@MainActor
struct NativeLocalDataEraser {
    let readerState: NativeReaderStateController
    let translationLibrary: NativeTranslationLibrary?
    let translationStorageEraser: NativeTranslationLocalDataEraser?

    init(
        readerState: NativeReaderStateController,
        translationLibrary: NativeTranslationLibrary
    ) {
        self.readerState = readerState
        self.translationLibrary = translationLibrary
        translationStorageEraser = nil
    }

    init(
        readerState: NativeReaderStateController,
        translationLibrary: NativeTranslationLibrary?,
        translationStorageEraser: NativeTranslationLocalDataEraser?
    ) {
        self.readerState = readerState
        self.translationLibrary = translationLibrary
        self.translationStorageEraser = translationStorageEraser
    }

    func eraseAllLocalData() async throws {
        var firstError: (any Error)?
        do {
            if let translationLibrary {
                try await translationLibrary.eraseAllLocalData()
            } else if let translationStorageEraser {
                try await translationStorageEraser.eraseAllLocalData()
            } else {
                throw NativeTranslationLibraryError.activationFailed
            }
        } catch {
            firstError = error
        }
        do {
            try readerState.eraseAllLocalData()
        } catch {
            if firstError == nil { firstError = error }
        }
        if let firstError { throw firstError }
    }
}

enum NativeLocalDataResetError: Error, Equatable {
    case bundledDefaultsUnavailable
}

struct NativeLocalDataResetRecovery {
    let translationLibrary: NativeTranslationLibrary
    let state: NativeReaderState
    let passage: VerifiedPassage
}

@MainActor
struct NativeLocalDataResetCoordinator {
    let readerState: NativeReaderStateController
    let currentTranslationLibrary: NativeTranslationLibrary?
    let translationStorageEraser: NativeTranslationLocalDataEraser?
    let reloadTranslationLibrary: () -> NativeTranslationLibrary?
    let bundledTranslationID: String

    init(
        readerState: NativeReaderStateController,
        currentTranslationLibrary: NativeTranslationLibrary?,
        translationStorageEraser: NativeTranslationLocalDataEraser?,
        reloadTranslationLibrary: @escaping () -> NativeTranslationLibrary?,
        bundledTranslationID: String
    ) {
        self.readerState = readerState
        self.currentTranslationLibrary = currentTranslationLibrary
        self.translationStorageEraser = translationStorageEraser
        self.reloadTranslationLibrary = reloadTranslationLibrary
        self.bundledTranslationID = bundledTranslationID
    }

    func eraseAndReloadVerifiedDefaults() async throws -> NativeLocalDataResetRecovery {
        try await NativeLocalDataEraser(
            readerState: readerState,
            translationLibrary: currentTranslationLibrary,
            translationStorageEraser: translationStorageEraser
        ).eraseAllLocalData()

        guard let recoveredLibrary = currentTranslationLibrary ?? reloadTranslationLibrary() else {
            throw NativeLocalDataResetError.bundledDefaultsUnavailable
        }
        let defaultTarget = PassageTarget(bookID: "GEN", chapter: 1, verse: 1)
        let defaultState = await recoveredLibrary.open(
            translationID: bundledTranslationID,
            target: defaultTarget
        )
        guard case let .ready(defaultPassage) = defaultState,
              defaultPassage.translation.id == bundledTranslationID else {
            throw NativeLocalDataResetError.bundledDefaultsUnavailable
        }
        // Close any post-clear Reader-State write before reset success becomes visible.
        try readerState.eraseAllLocalData()
        return NativeLocalDataResetRecovery(
            translationLibrary: recoveredLibrary,
            state: defaultState,
            passage: defaultPassage
        )
    }
}

struct NativePrivacySupportView: View {
    let storage: NativeSupportEvidence.Storage
    let integrity: NativeSupportEvidence.Integrity
    let error: NativeSupportEvidence.ErrorResult
    let onEraseAllLocalData: () async -> Bool

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var supportEvidence: NativeSupportEvidence?
    @State private var isConfirmingErase = false
    @State private var isErasing = false
    @State private var eraseStatus: EraseStatus?
    @AccessibilityFocusState private var isEraseStatusFocused: Bool

    var body: some View {
        NavigationStack {
            List {
                Section("Privacy summary — available offline") {
                    ForEach(
                        Array(NativePrivacyDisclosure.offlineSummary.enumerated()),
                        id: \.offset
                    ) { _, paragraph in
                        Text(paragraph)
                            .textSelection(.enabled)
                    }
                }

                Section("Privacy choices") {
                    Link("Full Privacy Policy", destination: NativePrivacyDisclosure.privacyPolicyURL)
                        .accessibilityIdentifier("privacy-policy-link")
                    Link("Privacy Choices", destination: NativePrivacyDisclosure.privacyChoicesURL)
                        .accessibilityIdentifier("privacy-choices-link")
                }

                Section {
                    Link("Open Support Page", destination: NativePrivacyDisclosure.supportPageURL)
                        .accessibilityIdentifier("support-page-link")
                    Link(
                        "Email \(NativePrivacyDisclosure.supportAddress)",
                        destination: URL(
                            string: "mailto:\(NativePrivacyDisclosure.supportAddress)"
                        )!
                    )
                    .accessibilityIdentifier("email-support-link")
                } header: {
                    Text("Support")
                } footer: {
                    Text("Your default mail app controls the final Send action. Patri Bible has no support form, support account, embedded support SDK, ticket service, or automatic upload.")
                }

                Section {
                    if let supportEvidence {
                        ForEach(supportEvidence.fields) { field in
                            VStack(alignment: .leading, spacing: 8) {
                                Text(field.label)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Text(field.value)
                                    .textSelection(.enabled)
                                    .accessibilityIdentifier(
                                        "support-evidence-\(field.kind.rawValue)"
                                    )
                                Button("Remove \(field.label)", role: .destructive) {
                                    self.supportEvidence?.remove(field.kind)
                                }
                                .frame(minHeight: 44)
                                .accessibilityIdentifier(
                                    "remove-support-evidence-\(field.kind.rawValue)"
                                )
                            }
                        }

                        Button("Include in Email") {
                            if let draft = supportEvidence.emailDraftURL {
                                openURL(draft)
                            }
                        }
                        .frame(minHeight: 44)
                        .accessibilityHint("Places only the fields shown above into an unsent draft in your default mail app")
                        .accessibilityIdentifier("include-support-evidence-in-email")
                    } else {
                        Button("Prepare Support Evidence") {
                            supportEvidence = NativeSupportEvidence.prepare(
                                productBuild: .current(),
                                operatingSystemMajor: ProcessInfo.processInfo
                                    .operatingSystemVersion.majorVersion,
                                coarseDeviceClass: .iPhone,
                                connectivity: .notChecked,
                                storage: storage,
                                integrity: integrity,
                                error: error
                            )
                        }
                        .frame(minHeight: 44)
                        .accessibilityHint("Prepares and previews bounded diagnostic fields locally without uploading or storing them")
                        .accessibilityIdentifier("prepare-support-evidence")
                    }
                } header: {
                    Text("Support Evidence")
                } footer: {
                    Text("Every prepared field appears here first. Remove any field before the separate Include in Email action. Preparing or abandoning this preview creates no upload or local support record.")
                }

                Section {
                    Button("Erase All Local Data", role: .destructive) {
                        isConfirmingErase = true
                    }
                    .disabled(isErasing)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("erase-all-local-data")

                    if let eraseStatus {
                        Text(eraseStatus.message)
                            .foregroundStyle(
                                eraseStatus == .succeeded ? Color.secondary : Color.red
                            )
                            .accessibilityLabel("Local data erasure status")
                            .accessibilityValue(eraseStatus.message)
                            .accessibilityFocused($isEraseStatusFocused)
                            .accessibilityIdentifier("erase-all-local-data-status")
                    }
                } header: {
                    Text("Local data")
                } footer: {
                    Text("This confirmed action is irreversible on this iPhone. It removes Reader State, reading places, optional translations, and derived indexes, then returns to KJV first-launch defaults. Included KJV, WEB and BSB remain available offline.")
                }
            }
            .navigationTitle("Privacy & Support")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .disabled(isErasing)
                }
            }
            .alert("Erase All Local Data?", isPresented: $isConfirmingErase) {
                Button("Cancel", role: .cancel) {}
                Button("Erase All Local Data", role: .destructive) {
                    isErasing = true
                    eraseStatus = nil
                    isEraseStatusFocused = false
                    Task {
                        let succeeded = await onEraseAllLocalData()
                        if succeeded { supportEvidence = nil }
                        eraseStatus = succeeded ? .succeeded : .failed
                        isErasing = false
                        await Task.yield()
                        isEraseStatusFocused = true
                    }
                }
                .accessibilityIdentifier("confirm-erase-all-local-data")
            } message: {
                Text("Permanently remove saved position, reading places, display choices, optional translations, and derived indexes from this iPhone, then return to KJV defaults. Included KJV, WEB and BSB remain available offline.")
            }
        }
        .interactiveDismissDisabled(isErasing)
        .patriBibleBrandChrome()
    }

    private enum EraseStatus: Equatable {
        case succeeded
        case failed

        var message: String {
            switch self {
            case .succeeded:
                "All local data was erased. Patri Bible returned to KJV first-launch defaults. Included KJV, WEB and BSB remain available offline."
            case .failed:
                "Local data could not be fully erased. The reset was not reported as complete."
            }
        }
    }
}
