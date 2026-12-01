import CorpusVerifier
import Foundation
import SwiftUI

public enum NativeReaderState: Equatable, Sendable {
    case ready(VerifiedPassage)
    case unavailable(code: String)
}


@MainActor
public final class NativeReaderStateController: ObservableObject {
    @Published private(set) var snapshot = NativeStoredReaderState.defaults
    @Published private(set) var storageCode: String?
    @Published private(set) var readingPlaceUndo: NativeReadingPlaceUndo?
    private let persistence: (any NativeReaderStatePersisting)?
    private var rejectedStoreCode: String?
    private var writeSource: NativeReaderStateWriteSource?
    private var profileDefaultTranslationID = "kjv-1769"
    private(set) var profileGeneration: UInt64 = 0
    private var isResettingLocalData = false

    public init(
        store: NativeReaderStateStore?,
        storageFailureCode: String? = nil
    ) {
        persistence = store
        storageCode = storageFailureCode
        rejectedStoreCode = storageFailureCode
    }

    init(
        persistence: (any NativeReaderStatePersisting)?,
        storageFailureCode: String? = nil
    ) {
        self.persistence = persistence
        storageCode = storageFailureCode
        rejectedStoreCode = storageFailureCode
    }

    var canLoad: Bool { persistence != nil }

    public func configureProfileDefaultTranslationID(_ translationID: String) {
        profileDefaultTranslationID = translationID
    }

    var readingPlaceDefaultTranslationID: String { profileDefaultTranslationID }

    var readingPlaceMutationSource: NativeReaderStateWriteSource? {
        guard let writeSource, writeSource.version != nil else { return nil }
        switch writeSource.result {
        case let .ready(state) where state == snapshot: return writeSource
        case .missing where snapshot == .defaults: return writeSource
        default: return nil
        }
    }

    func load() -> NativeReaderStateLoadResult {
        if let rejectedStoreCode {
            storageCode = rejectedStoreCode
            return .rejected(code: rejectedStoreCode)
        }
        let source = persistence?.readForWrite()
        if let undo = readingPlaceUndo, undo.expectedSource != source { readingPlaceUndo = nil }
        writeSource = source
        let result = source?.result ?? .missing
        if case let .rejected(code) = result {
            rejectedStoreCode = code
            storageCode = code
        }
        return result
    }

    func restorePlanForLaunch() -> NativeReaderRestorePlan {
        NativeReaderRestorePlan.forLoadResult(load())
    }

    func replace(with snapshot: NativeStoredReaderState) {
        self.snapshot = snapshot
    }

    func updatePresentation(_ presentation: NativeReaderPresentation) {
        if writeSource == nil { _ = load() }
        let sourceState: NativeStoredReaderState
        switch writeSource?.result {
        case let .ready(state): sourceState = state
        case .missing: sourceState = .defaults
        default: return
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        do {
            guard try encoder.encode(sourceState) == encoder.encode(snapshot) else {
                storageCode = "READER_STATE_UNAVAILABLE"
                return
            }
        } catch { storageCode = "READER_STATE_UNAVAILABLE"; return }
        var next = snapshot
        next.presentation = presentation
        commit(next)
    }

    func updateResume(_ resume: NativeReaderResume) {
        var next = latestSnapshot()
        next.resume = resume
        commit(next, advancingReadingPlaceUndo: true)
    }

    func persistProfileResume(_ resume: NativeReaderResume) throws {
        var next = try readableProfileState()
        next.resume = resume
        guard commit(next, advancingReadingPlaceUndo: true) else { throw NativeLocalProfileError.storageUnavailable }
    }

    func setHighlights(
        references: [NativeReaderResume], color: NativeProfileHighlight.Color?,
        defaultTranslationID: String
    ) throws {
        var next = try readableProfileState()
        next.profile = try (next.profile ?? .defaults).settingHighlights(references: references, color: color)
        do {
            _ = try NativeLocalProfileDocument(state: next, defaultTranslationID: defaultTranslationID).encoded()
        } catch NativeLocalProfileError.tooLarge {
            throw NativeHighlightError.profileLimit
        }
        guard commit(next) else { throw NativeLocalProfileError.storageUnavailable }
    }

    @discardableResult
    func createSavedFolder(name: String, references: [NativeReaderResume] = [], defaultTranslationID: String) throws -> String {
        let id = "folder-\(UUID().uuidString.lowercased())"
        try updateSavedProfile(defaultTranslationID: defaultTranslationID) {
            var added = try $0.addingSavedFolder(id: id, name: name)
            if !references.isEmpty {
                added = try added.settingSaveMembership(references: references, folderID: id, included: true)
            }
            return added
        }
        return id
    }

    func renameSavedFolder(id: String, name: String, defaultTranslationID: String) throws {
        try updateSavedProfile(defaultTranslationID: defaultTranslationID) { try $0.renamingSavedFolder(id: id, name: name) }
    }

    func deleteSavedFolder(id: String, defaultTranslationID: String) throws {
        try updateSavedProfile(defaultTranslationID: defaultTranslationID) { try $0.deletingSavedFolder(id: id) }
    }

    func setSaveMembership(references: [NativeReaderResume], folderID: String, included: Bool,
                           defaultTranslationID: String) throws {
        try updateSavedProfile(defaultTranslationID: defaultTranslationID) {
            try $0.settingSaveMembership(references: references, folderID: folderID, included: included)
        }
    }

    private func updateSavedProfile(defaultTranslationID: String,
                                    mutation: (NativeLocalProfile) throws -> NativeLocalProfile) throws {
        guard !isResettingLocalData else { throw NativeSavedFolderError.resetInProgress }
        var next = try readableProfileState()
        next.profile = try mutation(next.profile ?? .defaults)
        do {
            _ = try NativeLocalProfileDocument(state: next, defaultTranslationID: defaultTranslationID).encoded()
        } catch NativeLocalProfileError.tooLarge {
            throw NativeSavedFolderError.profileLimit
        }
        guard commit(next) else { throw NativeLocalProfileError.storageUnavailable }
    }

    func eraseAllLocalData() throws {
        guard let persistence else {
            storageCode = "READER_STATE_UNAVAILABLE"
            throw NativeReaderStateStorageError.unavailable
        }
        do {
            try persistence.clear()
            writeSource = nil
            readingPlaceUndo = nil
            profileGeneration &+= 1
            snapshot = .defaults
            rejectedStoreCode = nil
            storageCode = nil
        } catch {
            storageCode = "READER_STATE_UNAVAILABLE"
            throw NativeReaderStateStorageError.unavailable
        }
    }

    func setReadingPlace(slot: Int, reference: NativeReaderResume, replacing: NativeReaderResume? = nil,
                         defaultTranslationID _: String) throws {
        var next = try readableProfileState()
        let document = try NativeLocalProfileDocument(state: next, defaultTranslationID: profileDefaultTranslationID)
        next.profile = try document.profile.settingReadingPlace(slot: slot, reference: reference, replacing: replacing)
        _ = try NativeLocalProfileDocument(state: next, defaultTranslationID: profileDefaultTranslationID).encoded()
        guard commit(next) else { throw NativeLocalProfileError.storageUnavailable }
    }

    func removeReadingPlace(slot: Int, reference: NativeReaderResume, defaultTranslationID _: String) throws {
        var next = try readableProfileState()
        let document = try NativeLocalProfileDocument(state: next, defaultTranslationID: profileDefaultTranslationID)
        next.profile = try document.profile.removingReadingPlace(slot: slot, reference: reference)
        _ = try NativeLocalProfileDocument(state: next, defaultTranslationID: profileDefaultTranslationID).encoded()
        guard commit(next) else { throw NativeLocalProfileError.storageUnavailable }
    }

    @discardableResult
    func changeReadingPlace(_ change: NativeReadingPlaceChange) throws -> Bool {
        guard NativeReadingPlaceSlot(rawValue: change.slot) != nil else { throw NativeReadingPlaceError.invalidSlot }
        if let after = change.after, after.target.verse != nil || after.target.endVerse != nil {
            throw NativeReadingPlaceError.invalidChapter
        }
        var next = try readableProfileState()
        guard change.source.version != nil, writeSource == change.source else { throw NativeReadingPlaceError.slotChanged }
        let profile = try NativeLocalProfileDocument(state: next, defaultTranslationID: profileDefaultTranslationID).profile
        guard profile.readingPlaces.first(where: { $0.slot == change.slot })?.reference == change.before else {
            throw NativeReadingPlaceError.slotChanged
        }
        if change.before == change.after { return false }
        if let before = change.before, let after = change.after, before.hasSameChapter(as: after) { return false }
        if let after = change.after {
            next.profile = try profile.settingReadingPlace(slot: change.slot, reference: after, replacing: change.before)
        } else if let before = change.before {
            next.profile = try profile.removingReadingPlace(slot: change.slot, reference: before)
        }
        _ = try NativeLocalProfileDocument(state: next, defaultTranslationID: profileDefaultTranslationID).encoded()
        guard let acknowledged = commitAcknowledged(next) else { throw NativeLocalProfileError.storageUnavailable }
        if let before = change.before, acknowledged.version != nil {
            readingPlaceUndo = NativeReadingPlaceUndo(slot: change.slot, before: before, after: change.after,
                                                     expectedSource: acknowledged)
        }
        return true
    }

    func undoReadingPlace() throws {
        guard let undo = readingPlaceUndo else { throw NativeReadingPlaceError.slotChanged }
        var next = try readableProfileState()
        guard readingPlaceUndo?.id == undo.id, writeSource == undo.expectedSource else {
            throw NativeReadingPlaceError.slotChanged
        }
        let profile = try NativeLocalProfileDocument(state: next, defaultTranslationID: profileDefaultTranslationID).profile
        next.profile = try profile.settingReadingPlace(slot: undo.slot, reference: undo.before, replacing: undo.after)
        _ = try NativeLocalProfileDocument(state: next, defaultTranslationID: profileDefaultTranslationID).encoded()
        guard commit(next) else { throw NativeLocalProfileError.storageUnavailable }
        readingPlaceUndo = nil
    }

    func discardReadingPlaceUndo(id: UUID) {
        if readingPlaceUndo?.id == id { readingPlaceUndo = nil }
    }

    private func latestSnapshot() -> NativeStoredReaderState {
        switch load() {
        case let .ready(stored): return stored
        case .missing: return .defaults
        case .rejected: return snapshot
        }
    }

    @discardableResult
    private func commit(_ next: NativeStoredReaderState, advancingReadingPlaceUndo: Bool = false) -> Bool {
        commitAcknowledged(next, advancingReadingPlaceUndo: advancingReadingPlaceUndo) != nil
    }

    private func commitAcknowledged(_ next: NativeStoredReaderState,
                                    advancingReadingPlaceUndo: Bool = false) -> NativeReaderStateWriteSource? {
        guard !isResettingLocalData, rejectedStoreCode == nil else { return nil }
        guard let persistence else {
            storageCode = "READER_STATE_UNAVAILABLE"
            return nil
        }
        do {
            _ = try NativeLocalProfileDocument(state: next, defaultTranslationID: profileDefaultTranslationID).encoded()
            guard let writeSource else { throw NativeReaderStateStorageError.unavailable }
            let acknowledged = try persistence.saveAcknowledged(next, defaultTranslationID: profileDefaultTranslationID, source: writeSource)
            if var undo = readingPlaceUndo {
                var resumeOnly: NativeStoredReaderState?
                if case let .ready(previous) = writeSource.result { resumeOnly = previous; resumeOnly?.resume = next.resume }
                if advancingReadingPlaceUndo, undo.expectedSource == writeSource, resumeOnly == next,
                   acknowledged.version?.epoch == writeSource.version?.epoch {
                    undo.expectedSource = acknowledged
                    readingPlaceUndo = undo
                } else { readingPlaceUndo = nil }
            }
            self.writeSource = acknowledged
            snapshot = next
            storageCode = nil
            return acknowledged
        } catch is NativeLocalProfileError {
            storageCode = "LOCAL_PROFILE_LIMIT"
        } catch let error as NativeReaderStateStorageError {
            storageCode = error == .corrupt
                ? "READER_STATE_CORRUPT"
                : "READER_STATE_UNAVAILABLE"
        } catch {
            storageCode = "READER_STATE_UNAVAILABLE"
        }
        return nil
    }

    func beginLocalDataReset() {
        isResettingLocalData = true
        readingPlaceUndo = nil
        profileGeneration &+= 1
    }

    func endLocalDataReset() { isResettingLocalData = false }

    func prepareProfileExport(defaultTranslationID: String) throws -> NativeProfileExport {
        let state = try readableProfileState()
        let document = try NativeLocalProfileDocument(state: state, defaultTranslationID: defaultTranslationID)
        return NativeProfileExport(data: try document.encoded(), state: state, generation: profileGeneration, source: writeSource)
    }

    func importProfile(
        _ document: NativeLocalProfileDocument,
        mode: NativeProfileImportMode,
        defaultTranslationID: String,
        expectedGeneration: UInt64,
        backup: NativeProfileExport? = nil
    ) throws {
        guard expectedGeneration == profileGeneration else { throw NativeLocalProfileError.stalePreparation }
        guard document.isValid else { throw NativeLocalProfileError.invalid }
        let current = try readableProfileState()
        var next = current
        switch mode {
        case .merge:
            let existing = try NativeLocalProfileDocument(state: current, defaultTranslationID: defaultTranslationID)
            let merged = try existing.merging(document)
            next.profile = merged.profile
        case .replace:
            guard let backup, backup.generation == profileGeneration, backup.state == current,
                  backup.source?.version == writeSource?.version, backup.source?.payload == writeSource?.payload else {
                throw NativeLocalProfileError.stalePreparation
            }
            next.resume = document.reader.resume
            next.presentation = document.reader.presentation
            next.profile = document.profile
        }
        // Compact import bytes can grow when integers are canonically encoded.
        // Both modes must remain exportable before replacing any stored records.
        _ = try NativeLocalProfileDocument(state: next, defaultTranslationID: defaultTranslationID).encoded()
        // All Reader writes and resets use this main-actor, synchronous persistence path.
        guard let persistence else { throw NativeLocalProfileError.storageUnavailable }
        do {
            guard let writeSource else { throw NativeReaderStateStorageError.unavailable }
            self.writeSource = try persistence.saveAcknowledged(next, defaultTranslationID: profileDefaultTranslationID, source: writeSource)
            readingPlaceUndo = nil
            snapshot = next
            storageCode = nil
        } catch {
            storageCode = (error as? NativeReaderStateStorageError) == .corrupt
                ? "READER_STATE_CORRUPT" : "READER_STATE_UNAVAILABLE"
            throw NativeLocalProfileError.storageUnavailable
        }
    }

    private func readableProfileState() throws -> NativeStoredReaderState {
        guard !isResettingLocalData else { throw NativeLocalProfileError.stalePreparation }
        guard persistence != nil else { throw NativeLocalProfileError.storageUnavailable }
        switch load() {
        case let .ready(state): return state
        case .missing: return .defaults
        case let .rejected(code):
            storageCode = code
            throw code == "READER_STATE_CORRUPT"
                ? NativeLocalProfileError.storageCorrupt : NativeLocalProfileError.storageUnavailable
        }
    }
}

enum NativeProfileImportMode: String, CaseIterable { case merge, replace }

struct NativeProfileExport {
    let data: Data
    let state: NativeStoredReaderState
    let generation: UInt64
    let source: NativeReaderStateWriteSource?
}

enum NativeReaderRootSurfaceState: Equatable {
    case restoring
    case resolved(NativeReaderState)
}

struct NativeReaderTranslationIntent: Equatable {
    private(set) var translationID: String?

    init(initialState: NativeReaderState) {
        if case let .ready(passage) = initialState {
            translationID = passage.translation.id
        } else {
            translationID = nil
        }
    }

    mutating func select(_ translationID: String) {
        self.translationID = translationID
    }

    mutating func accept(_ state: NativeReaderState) {
        if case let .ready(passage) = state {
            translationID = passage.translation.id
        }
    }

    mutating func seedAfterExplicitRecovery(_ state: NativeReaderState) {
        guard translationID == nil else { return }
        accept(state)
    }

    @MainActor
    func open(
        target: PassageTarget,
        using opener: (String, PassageTarget) async -> NativeReaderState
    ) async -> NativeReaderState? {
        guard let translationID else { return nil }
        return await opener(translationID, target)
    }
}

public struct NativeReaderRootView: View {
    @State private var state: NativeReaderState
    @State private var navigationPassage: VerifiedPassage?
    @State private var translationIntent: NativeReaderTranslationIntent
    @State private var recoveryCode: String?
    @State private var isChoosingPassage = false
    @StateObject private var translationOpening = NativeTranslationOpeningState(presentationIsActive: false)
    @StateObject private var translationMutations = NativeTranslationMutationState()
    @State private var isChoosingPresentation = false
    @State private var isSearching = false
    @State private var isManagingPrivacySupport = false
    @State private var isManagingLocalProfile = false
    @State private var youPresentation = NativeYouPresentationState()
    @State private var showsUnavailableTranslation = false
    @State private var isErasingLocalData = false
    @State private var readerOperationGeneration: UInt64 = 0
    @State private var searchSession = 0
    @State private var readingSession: NativeReadingSession?
    @State private var translationLibrary: NativeTranslationLibrary?
    @ObservedObject private var readerStateModel: NativeReaderStateController
    @State private var didRestoreReaderState = false
    @State private var receivedExplicitTarget = false
    @State private var explicitTarget: PassageTarget?
    @State private var didFinishReaderStateRestore = false
    private let translationStorageEraser: NativeTranslationLocalDataEraser?
    private let reloadTranslationLibrary: () -> NativeTranslationLibrary?
    private let bundledTranslationID: String
    private let optionalTranslations: [NativeTranslationOption]
    private var translationCatalog: NativeTranslationCatalogState { translationOpening.catalog }

    public init(
        lifecycleComposition: NativeReaderLifecycleComposition,
        readerStateController: NativeReaderStateController,
        translationStorageEraser: NativeTranslationLocalDataEraser? = nil,
        reloadTranslationLibrary: @escaping () -> NativeTranslationLibrary? = { nil }
    ) {
        let initialState = lifecycleComposition.initialState
        _state = State(initialValue: initialState)
        _navigationPassage = State(initialValue: Self.passage(in: initialState))
        _translationIntent = State(initialValue: NativeReaderTranslationIntent(
            initialState: initialState
        ))
        _recoveryCode = State(initialValue: nil)
        _translationLibrary = State(initialValue: lifecycleComposition.library)
        _readingSession = State(initialValue: lifecycleComposition.library.map {
            NativeReadingSession(library: $0, initialState: initialState)
        })
        readerStateController.configureProfileDefaultTranslationID(lifecycleComposition.bundledTranslationID)
        _readerStateModel = ObservedObject(wrappedValue: readerStateController)
        self.translationStorageEraser = translationStorageEraser
        self.reloadTranslationLibrary = reloadTranslationLibrary
        bundledTranslationID = lifecycleComposition.bundledTranslationID
        optionalTranslations = lifecycleComposition.optionalTranslations
    }


    public init(state: NativeReaderState) {
        _state = State(initialValue: state)
        _navigationPassage = State(initialValue: Self.passage(in: state))
        _translationIntent = State(initialValue: NativeReaderTranslationIntent(
            initialState: state
        ))
        _recoveryCode = State(initialValue: nil)
        _readingSession = State(initialValue: nil)
        _translationLibrary = State(initialValue: nil)
        _readerStateModel = ObservedObject(wrappedValue: NativeReaderStateController(store: nil))
        translationStorageEraser = nil
        bundledTranslationID = "kjv-1769"
        optionalTranslations = []
        reloadTranslationLibrary = { nil }
    }

    public var body: some View {
        let translationPresentation = translationOpening.presentationID
        ZStack {
            switch Self.surfaceState(
                didFinishReaderStateRestore: didFinishReaderStateRestore,
                state: state
            ) {
            case .restoring:
                NativeReaderRestoreProgressView()
            case let .resolved(.ready(passage)):
                QuietFocusReaderView(
                    passage: passage,
                    readerStateModel: readerStateModel,
                    onNavigate: navigate,
                    onChoosePassage: { isChoosingPassage = true },
                    onChooseTranslation: presentTranslationPicker,
                    onChoosePresentation: { isChoosingPresentation = true },
                    onSearch: beginSearch,
                    onPrivacySupport: { isManagingPrivacySupport = true },
                    onLocalProfile: { isManagingLocalProfile = true },
                    onYou: presentYou,
                    onOpenProfileReference: openProfileReference,
                    canChooseTranslation: translationLibrary != nil,
                    canSearch: translationLibrary != nil,
                    isBundledTranslation: translationLibrary?.allBundledTranslationDetails().contains {
                        $0.translation.id == passage.translation.id
                    } ?? (passage.translation.id == bundledTranslationID)
                )
                .disabled(translationMutations.isRemoving)
                .safeAreaInset(edge: .top) {
                    if translationMutations.isRemoving {
                        ProgressView("Removing optional download and completing Reader recovery")
                            .padding(NativeCompactStyle.gap)
                    }
                }
            case let .resolved(.unavailable(code)):
                CorpusUnavailableView(
                    code: code,
                    onChoosePassage: { isChoosingPassage = true },
                    showsBundledRecovery: canRecoverWithBundledTranslation,
                    onUseBundled: useBundledTranslation,
                    onPrivacySupport: { isManagingPrivacySupport = true },
                    onLocalProfile: { isManagingLocalProfile = true },
                    onYou: presentYou
                )
            }
        }
        .onOpenURL { url in
            guard !isErasingLocalData, !translationMutations.isRemoving else { return }
            receivedExplicitTarget = true
            guard let target = PassageRoute.target(from: url) else {
                explicitTarget = nil
                apply(.unavailable(code: "PASSAGE_TARGET_INVALID"))
                return
            }
            explicitTarget = target
            if didFinishReaderStateRestore {
                navigate(target)
            }
        }
        .task {
            await restoreReaderStateIfNeeded()
        }
        .sheet(isPresented: $isChoosingPassage) {
            if let passage = navigationPassage {
                PassagePickerView(passage: passage, onOpen: navigate)
                    .nativeReaderSheetPresentation()
            } else if case let .unavailable(code) = state {
                NavigationRecoveryView(
                    code: recoveryCode ?? code,
                    onRetry: retryPassageNavigation
                )
                .nativeReaderSheetPresentation()
            }
        }
        .sheet(isPresented: translationPickerBinding(translationPresentation)) {
            if let translationLibrary, let passage = navigationPassage,
               let presentationID = translationPresentation {
                NativeTranslationLibraryView(
                    library: translationLibrary,
                    bundledTranslationID: bundledTranslationID,
                    options: optionalTranslations,
                    currentTranslationID: passage.translation.id,
                    presentationID: presentationID,
                    onOpen: { startPickerTranslation($0, presentationID: presentationID) },
                    onClose: { closeTranslationPicker(presentationID) },
                    onRemove: removeTranslation,
                    mutations: translationMutations,
                    opening: translationOpening,
                    catalog: translationCatalog
                )
                .id(presentationID)
                .nativeReaderSheetPresentation()
            }
        }
        .sheet(isPresented: $isChoosingPresentation) {
            NativePresentationSettingsView(
                passage: navigationPassage,
                readerStateModel: readerStateModel
            )
            .nativeReaderSheetPresentation()
        }
        .sheet(isPresented: $isSearching) {
            if let passage = navigationPassage {
                    NativeLocalExactSearchView(
                        passage: passage,
                        appearance: NativeReaderAppearance(preference: readerStateModel.snapshot.presentation.appearance),
                        onSearch: { query, scope in
                            try await localExactSearch(translationID: passage.translation.id, query: query, scope: scope)
                        },
                        onOpen: { hit in await openLocalExactResult(hit, translationID: passage.translation.id) }
                    )
                    .id(searchSession)
                    .nativeReaderSheetPresentation()
            }
        }
        .sheet(isPresented: $isManagingPrivacySupport) {
            NativePrivacySupportView(
                storage: readerStateModel.storageCode == nil ? .available : .unavailable,
                integrity: Self.passage(in: state) == nil ? .unavailable : .verified,
                error: .sanitized(
                    code: readerStateModel.storageCode ?? unavailableCode
                ),
                onEraseAllLocalData: eraseAllLocalData
            )
            .nativeReaderSheetPresentation()
        }
        .sheet(isPresented: $isManagingLocalProfile) {
            NativeLocalProfileView(
                readerStateModel: readerStateModel,
                defaultTranslationID: bundledTranslationID,
                availableEditionIDs: Set(translationLibrary?.allBundledTranslationDetails().map { $0.translation.id } ?? []),
                translationLibrary: translationLibrary,
                optionalTranslationIDs: Set(optionalTranslations.map { $0.endpoint.translationID.rawValue }),
                onReplace: restoreImportedProfile,
                onOpenReference: openProfileReference
            )
            .nativeReaderSheetPresentation()
        }
        .sheet(isPresented: $youPresentation.isPresented) {
            NativeYouView(readerStateModel: readerStateModel, passage: Self.passage(in: state),
                          defaultTranslationID: bundledTranslationID,
                          availableEditionIDs: Set(translationLibrary?.allBundledTranslationDetails().map { $0.translation.id } ?? []),
                          translationLibrary: translationLibrary,
                          optionalTranslationIDs: Set(optionalTranslations.map { $0.endpoint.translationID.rawValue }),
                          onReplace: restoreImportedProfile, onOpenReference: openProfileReference)
                .nativeReaderSheetPresentation()
        }
        .alert("Passage unavailable in that edition", isPresented: $showsUnavailableTranslation) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Your current edition and reading position were kept. Choose a passage available in both editions, then try again.")
        }
        .patriBibleBrandChrome()
    }

    private func navigate(_ target: PassageTarget) {
        guard !isErasingLocalData, !translationMutations.isRemoving else { return }
        readerOperationGeneration &+= 1
        let expectedGeneration = readerOperationGeneration
        Task {
            guard !isErasingLocalData, !translationMutations.isRemoving,
                  readerOperationGeneration == expectedGeneration else { return }
            guard let resolvedState = await navigationState(for: target) else { return }
            guard
                !isErasingLocalData, !translationMutations.isRemoving,
                readerOperationGeneration == expectedGeneration
            else { return }
            apply(resolvedState)
        }
    }

    private func navigationState(for target: PassageTarget) async -> NativeReaderState? {
        let currentPassage = navigationPassage
        let currentSession = readingSession
        return await translationIntent.open(target: target) { translationID, target in
            if let currentSession {
                return await currentSession.navigate(
                    translationID: translationID,
                    target: target
                )
            }
            return .unavailable(code: "TRANSLATION_UNAVAILABLE")
        }
    }

    private func openTranslation(_ translationID: String) {
        guard
            !isErasingLocalData, !translationMutations.isRemoving,
            let passage = navigationPassage,
            let translationLibrary
        else { return }
        let requestedGeneration = readerOperationGeneration
        Task {
            let outcome = await translationMutations.withOpening(translationID) {
                guard !isErasingLocalData, !translationMutations.isRemoving,
                      readerOperationGeneration == requestedGeneration else { return .interrupted }
                readerOperationGeneration &+= 1
                let expectedGeneration = readerOperationGeneration
                return await openNativeTranslationSafely(translationID: translationID, target: passage.target,
                    openCandidate: { await translationLibrary.open(translationID: translationID, target: passage.target) },
                    isCurrent: { !isErasingLocalData && readerOperationGeneration == expectedGeneration },
                    commitState: { opened in
                        readingSession = NativeReadingSession(library: translationLibrary, initialState: opened)
                        apply(opened)
                    })
            }
            if case .rejected = outcome, !isErasingLocalData, !translationMutations.isBusy {
                showsUnavailableTranslation = true
            }
        }
    }

    private func translationPickerBinding(_ presentationID: UInt64?) -> Binding<Bool> {
        Binding(get: {
            guard let presentationID else { return false }
            return translationOpening.isPresentationCurrent(presentationID)
        }, set: { isPresented in
            if !isPresented, let presentationID { closeTranslationPicker(presentationID) }
        })
    }

    private func presentTranslationPicker() {
        guard !isErasingLocalData, !translationMutations.isRemoving, let translationLibrary else { return }
        if let previous = translationOpening.presentationID { closeTranslationPicker(previous) }
        translationOpening.present()
        guard let presentationID = translationOpening.presentationID else { return }
        translationCatalog.present(presentationID,
            bundled: translationLibrary.allBundledTranslationDetails(),
            optionalIDs: optionalTranslations.filter { $0.distribution == .available }.map { $0.endpoint.translationID.rawValue },
            lookup: { try await translationLibrary.installedTranslation(id: $0) },
            canInstall: {
                do { try await translationLibrary.authorizeCorpusLifecycleAction(.activation); return true }
                catch { return false }
            },
            isRemoved: { translationMutations.removedEditionIDs.contains($0) })
    }

    private func closeTranslationPicker(_ presentationID: UInt64) {
        guard translationOpening.isPresentationCurrent(presentationID) else { return }
        translationCatalog.endPresentation(presentationID)
        translationOpening.endPresentation(presentationID)
    }

    private func startPickerTranslation(_ translationID: String, presentationID: UInt64) {
        guard !isErasingLocalData, !translationMutations.isBusy,
              translationOpening.isPresentationCurrent(presentationID), !translationOpening.isOpening,
              let passage = navigationPassage, let translationLibrary else { return }
        // Capture the original selection before scheduling the owned task.
        let requestedGeneration = readerOperationGeneration
        translationCatalog.pause(presentationID)
        translationOpening.start(translationID, presentationID: presentationID) { request in
            let outcome = await openPickerTranslation(request, passage: passage, library: translationLibrary,
                                                     requestedGeneration: requestedGeneration)
            if outcome == .opened { translationCatalog.endPresentation(request.presentationID) }
            else if !Task.isCancelled, translationOpening.isCurrent(request) {
                translationCatalog.resume(request.presentationID)
            }
            return outcome
        }
    }

    private func openPickerTranslation(
        _ request: NativeTranslationOpeningState.Request,
        passage: VerifiedPassage, library: NativeTranslationLibrary, requestedGeneration: UInt64
    ) async -> NativeTranslationOpenOutcome {
        guard !Task.isCancelled, !isErasingLocalData, translationOpening.isCurrent(request),
              readerOperationGeneration == requestedGeneration else { return .interrupted }
        let translationID = request.translationID
        let outcome = await translationMutations.withOpening(translationID) {
            guard !Task.isCancelled, !isErasingLocalData, translationOpening.isCurrent(request),
                  readerOperationGeneration == requestedGeneration else { return .interrupted }
            readerOperationGeneration &+= 1
            let expectedGeneration = readerOperationGeneration
            return await openNativeTranslationSafely(
                translationID: translationID,
                target: passage.target,
                openCandidate: {
                    await library.open(translationID: translationID, target: passage.target)
                },
                isCurrent: {
                    !isErasingLocalData && translationOpening.isCurrent(request)
                        && readerOperationGeneration == expectedGeneration
                },
                commitState: { opened in
                    readingSession = NativeReadingSession(library: library, initialState: opened)
                    apply(opened)
                }
            )
        }
        return outcome
    }

    private func presentYou() {
        guard !isErasingLocalData, !translationMutations.isRemoving else { return }
        youPresentation.present()
    }

    private func beginSearch() {
        guard !translationMutations.isRemoving else { return }
        searchSession &+= 1
        isSearching = true
    }

    private func localExactSearch(translationID: String, query: String, scope: ScriptureSearchScope) async throws -> [ScriptureSearchHit] {
        guard !isErasingLocalData, !translationMutations.isRemoving, isSearching, let translationLibrary,
              navigationPassage?.translation.id == translationID else {
            throw NativeTranslationLibraryError.notInstalled
        }
        try Task.checkCancellation()
        let hits = try await translationLibrary.search(translationID: translationID, query: query, scope: scope)
        try Task.checkCancellation()
        return hits
    }

    private func openLocalExactResult(_ hit: ScriptureSearchHit, translationID: String) async -> String? {
        guard !isErasingLocalData, !translationMutations.isRemoving, isSearching, let translationLibrary,
              navigationPassage?.translation.id == translationID else {
            return "This edition is unavailable. The Reader was not changed."
        }
        let expectedSearchSession = searchSession
        readerOperationGeneration &+= 1
        let expectedGeneration = readerOperationGeneration
        let opened = await translationLibrary.open(translationID: translationID, target: hit.target)
        guard !isErasingLocalData, !translationMutations.isRemoving, isSearching, searchSession == expectedSearchSession,
              readerOperationGeneration == expectedGeneration, !Task.isCancelled else {
            return "Search closed or the Reader changed. The result was not opened."
        }
        guard case let .ready(passage) = opened, passage.translation.id == translationID,
              passage.target == hit.target,
              Data(passage.verses.map(\.text).joined(separator: " ").utf8) == Data(hit.text.utf8) else {
            return "This exact passage could not be verified in the installed edition. The Reader was not changed."
        }
        readingSession = NativeReadingSession(library: translationLibrary, initialState: opened)
        apply(opened)
        return nil
    }

    private func removeTranslation(
        _ translationID: String, lease: NativeTranslationMutationState.Lease
    ) async -> NativeTranslationRemovalOutcome {
        guard !isErasingLocalData, translationMutations.isCurrent(lease),
              lease.kind == .removing, lease.translationID == translationID,
              let translationLibrary else { return .failedBeforeAcknowledgement }
        let isCurrentEdition = navigationPassage?.translation.id == translationID
        readerOperationGeneration &+= 1
        let expectedGeneration = readerOperationGeneration
        // A superseded navigation can still finish inside its old actor. Keep
        // that actor detached before removal, including noncurrent removals
        // that will not otherwise replace the Reader session during recovery.
        readingSession = NativeReadingSession(library: translationLibrary, initialState: state)
        let recovery: (() async -> NativeReaderState)? = isCurrentEdition ? {
            await translationLibrary.open(translationID: bundledTranslationID,
                                          target: PassageTarget(bookID: "GEN", chapter: 1))
        } : nil
        let outcome = await removeNativeTranslationSafely(owner: translationMutations, lease: lease,
            remove: { try await translationLibrary.remove(translationID: translationID) },
            recover: recovery, bundledTranslationID: bundledTranslationID,
            isCurrent: { !isErasingLocalData && readerOperationGeneration == expectedGeneration },
            onDeletionAcknowledged: { translationCatalog.acknowledgeRemovals([translationID]) },
            commitRecovery: { recovered in
                readingSession = NativeReadingSession(library: translationLibrary, initialState: recovered)
                if case .unavailable = recovered {
                    navigationPassage = nil
                    translationIntent.select(bundledTranslationID)
                }
                apply(recovered)
            })
        translationCatalog.acknowledgeRemovals(translationMutations.removedEditionIDs)
        return outcome
    }

    private var unavailableCode: String? {
        if case let .unavailable(code) = state { return code }
        return nil
    }

    private func eraseAllLocalData() async -> Bool {
        guard !isErasingLocalData, !translationMutations.isRemoving else { return false }
        if let presentationID = translationOpening.presentationID {
            closeTranslationPicker(presentationID)
        }
        translationCatalog.invalidateDownloadForReset()
        isErasingLocalData = true
        readerStateModel.beginLocalDataReset()
        isManagingLocalProfile = false
        youPresentation.isPresented = false
        showsUnavailableTranslation = false
        readerOperationGeneration &+= 1
        defer {
            isErasingLocalData = false
            readerStateModel.endLocalDataReset()
        }
        do {
            let reset = try await NativeLocalDataResetCoordinator(
                readerState: readerStateModel,
                currentTranslationLibrary: translationLibrary,
                translationStorageEraser: translationStorageEraser,
                reloadTranslationLibrary: reloadTranslationLibrary,
                bundledTranslationID: bundledTranslationID
            ).eraseAndReloadVerifiedDefaults()
            translationLibrary = reset.translationLibrary
            state = reset.state
            navigationPassage = reset.passage
            translationIntent = NativeReaderTranslationIntent(initialState: reset.state)
            readingSession = NativeReadingSession(
                library: reset.translationLibrary,
                initialState: reset.state
            )
            recoveryCode = nil
            receivedExplicitTarget = false
            explicitTarget = nil
            isChoosingPassage = false
            isChoosingPresentation = false
            isSearching = false
            return true
        } catch NativeLocalDataResetError.bundledDefaultsUnavailable {
            state = .unavailable(code: "DELIVERY_FAILED")
            navigationPassage = nil
            readingSession = nil
            return false
        } catch {
            state = .unavailable(code: "LOCAL_DATA_ERASE_FAILED")
            navigationPassage = nil
            readingSession = nil
            return false
        }
    }

    private var canRecoverWithBundledTranslation: Bool {
        unavailableCode != "TRUST_KEY_COMPROMISED" && Self.shouldOfferBundledRecovery(
            hasTranslationLibrary: translationLibrary != nil,
            hasReadingSession: readingSession != nil,
            translationID: translationIntent.translationID,
            bundledTranslationID: bundledTranslationID
        )
    }

    nonisolated static func shouldOfferBundledRecovery(
        hasTranslationLibrary: Bool,
        hasReadingSession: Bool,
        translationID: String?,
        bundledTranslationID: String
    ) -> Bool {
        hasTranslationLibrary
            && hasReadingSession
            && translationID != nil
            && translationID != bundledTranslationID
    }

    private func useBundledTranslation() {
        openTranslation(bundledTranslationID)
    }

    private func retryPassageNavigation() {
        guard !translationMutations.isRemoving else { return }
        guard let translationLibrary else {
            recoveryCode = "CORPUS_LIFECYCLE_UNAVAILABLE"
            return
        }
        Task {
            guard !translationMutations.isRemoving else { return }
            let recovered = await translationLibrary.open(
                translationID: bundledTranslationID,
                target: PassageTarget(bookID: "GEN", chapter: 1)
            )
            guard !translationMutations.isRemoving else { return }
            switch recovered {
            case let .ready(passage):
                navigationPassage = passage
                translationIntent.seedAfterExplicitRecovery(.ready(passage))
                recoveryCode = nil
            case let .unavailable(code):
                recoveryCode = code
            }
        }
    }

    private func restoreReaderStateIfNeeded() async {
        guard !didRestoreReaderState else { return }
        didRestoreReaderState = true
        if readerStateModel.storageCode != nil {
            await finishReaderStateRestore()
            return
        }
        guard readerStateModel.canLoad else {
            await finishReaderStateRestore()
            return
        }
        switch readerStateModel.restorePlanForLaunch() {
        case .defaults:
            await finishReaderStateRestore()
        case let .resume(savedState):
            readerStateModel.replace(with: savedState)
            guard case .ready = state else {
                await finishReaderStateRestore()
                return
            }
            if let resume = savedState.resume {
                translationIntent.select(resume.translationID)
            }
            if receivedExplicitTarget && explicitTarget == nil {
                await finishReaderStateRestore()
                return
            }
            guard let resume = savedState.resume else {
                await finishReaderStateRestore()
                return
            }
            let requestedExplicitTarget = receivedExplicitTarget ? explicitTarget : nil
            let target = requestedExplicitTarget ?? resume.target.passageTarget
            let restoredState = await navigationState(for: target)
                ?? .unavailable(code: "TRANSLATION_UNAVAILABLE")
            apply(restoredState, persist: false)
            await finishReaderStateRestore(appliedExplicitTarget: requestedExplicitTarget)
        }
    }

    private func finishReaderStateRestore(appliedExplicitTarget: PassageTarget? = nil) async {
        var appliedTarget = appliedExplicitTarget
        while receivedExplicitTarget {
            guard let explicitTarget else {
                apply(.unavailable(code: "PASSAGE_TARGET_INVALID"))
                didFinishReaderStateRestore = true
                return
            }
            guard explicitTarget != appliedTarget else { break }
            guard let resolvedState = await navigationState(for: explicitTarget) else { break }
            apply(resolvedState)
            appliedTarget = explicitTarget
        }
        didFinishReaderStateRestore = true
    }

    private func openProfileReference(_ reference: NativeReaderResume) async -> String? {
        guard !isErasingLocalData else { return "Local data is being erased. Try again when it finishes." }
        guard !translationMutations.isRemoving else { return "A translation removal is finishing. Try again when Reader recovery completes." }
        let openedFromYou = youPresentation.isPresented
        let expectedYouGeneration = youPresentation.generation
        readerOperationGeneration &+= 1
        let expectedGeneration = readerOperationGeneration
        return await openNativeProfileReferenceSafely(reference, openCandidate: { reference in
            if let translationLibrary {
                return await translationLibrary.open(translationID: reference.translationID,
                                                     target: reference.target.passageTarget)
            }
            return .unavailable(code: "TRANSLATION_UNAVAILABLE")
        }, isCurrent: {
            !isErasingLocalData && !translationMutations.isRemoving && readerOperationGeneration == expectedGeneration
                && (!openedFromYou || youPresentation.isCurrent(expectedYouGeneration))
        }, persistResume: { resume in
            try readerStateModel.persistProfileResume(resume)
        }, commitState: { opened in
            if let translationLibrary {
                readingSession = NativeReadingSession(library: translationLibrary, initialState: opened)
            }
            apply(opened, persist: false)
            isManagingLocalProfile = false
            if openedFromYou { youPresentation.isPresented = false }
        })
    }

    private func restoreImportedProfile() {
        guard !isErasingLocalData, !translationMutations.isRemoving else { return }
        let resume = readerStateModel.snapshot.resume
        readerOperationGeneration &+= 1
        let expectedGeneration = readerOperationGeneration
        Task {
            guard !isErasingLocalData, !translationMutations.isRemoving, readerOperationGeneration == expectedGeneration else { return }
            let edition = resume?.translationID ?? bundledTranslationID
            let target = resume?.target.passageTarget ?? PassageTarget(bookID: "GEN", chapter: 1, verse: 1)
            translationIntent.select(edition)
            let restored = await navigationState(for: target)
                ?? .unavailable(code: "TRANSLATION_UNAVAILABLE")
            guard !isErasingLocalData, !translationMutations.isRemoving, readerOperationGeneration == expectedGeneration else { return }
            apply(restored, persist: false)
        }
    }

    private func apply(_ newState: NativeReaderState, persist: Bool = true) {
        state = newState
        translationIntent.accept(newState)
        if case let .ready(passage) = newState {
            navigationPassage = passage
            if
                persist,
                let target = NativeStoredPassageTarget(passageTarget: passage.target),
                let resume = NativeReaderResume(
                    translationID: passage.translation.id,
                    target: target
                )
            {
                readerStateModel.updateResume(resume)
            }
        }
    }

    private static func passage(in state: NativeReaderState) -> VerifiedPassage? {
        if case let .ready(passage) = state { return passage }
        return nil
    }

    static func surfaceState(
        didFinishReaderStateRestore: Bool,
        state: NativeReaderState
    ) -> NativeReaderRootSurfaceState {
        didFinishReaderStateRestore ? .resolved(state) : .restoring
    }
}

private struct NativeReaderRestoreProgressView: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(spacing: 20) {
            PatriBibleBrandLockup()
            ProgressView("Loading Reader")
                .accessibilityLabel("Loading Reader")
                .accessibilityHint("Restoring local Reader State")
                .accessibilityIdentifier("reader-state-restoring")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            (colorScheme == .dark ? PatriBibleBrand.ink : PatriBibleBrand.parchment)
                .ignoresSafeArea()
        )
    }
}

private struct CorpusUnavailableView: View {
    let code: String
    let onChoosePassage: () -> Void
    let showsBundledRecovery: Bool
    let onUseBundled: () -> Void
    let onPrivacySupport: () -> Void
    let onLocalProfile: () -> Void
    let onYou: () -> Void
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(spacing: 20) {
            PatriBibleBrandLockup()

            ContentUnavailableView(
                "Not available in Patri Bible v1",
                systemImage: "exclamationmark.triangle",
                description: Text(recoveryDescription)
            )
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Not available in Patri Bible v1")
            .accessibilityValue(recoveryDescription)
            .accessibilityIdentifier("corpus-unavailable")

            Button("Passage navigation", action: onChoosePassage)
                .buttonStyle(.borderedProminent)
                .frame(minHeight: 44)
                .accessibilityHint("Opens canonical passage navigation")
                .accessibilityIdentifier("recover-navigation")

            if showsBundledRecovery {
                Button("Use bundled Scripture", action: onUseBundled)
                    .buttonStyle(.bordered)
                    .frame(minHeight: 44)
                    .accessibilityHint("Explicitly switches to the verified bundled Scripture at the same passage")
                    .accessibilityIdentifier("use-bundled-translation")
            }
            Button("Privacy & Support", action: onPrivacySupport)
                .buttonStyle(.bordered)
                .frame(minHeight: 44)
                .accessibilityIdentifier("privacy-support")
            Button("Local profile", action: onLocalProfile)
                .buttonStyle(.bordered)
                .frame(minHeight: NativeCompactStyle.touchTarget)
                .accessibilityIdentifier("local-profile")
            Button("You", action: onYou)
                .buttonStyle(.bordered)
                .frame(minHeight: NativeCompactStyle.touchTarget)
                .accessibilityHint("Open your activity and personal settings")
                .accessibilityIdentifier("you")
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            (colorScheme == .dark ? PatriBibleBrand.ink : PatriBibleBrand.parchment)
                .ignoresSafeArea()
        )
    }

    private var recoveryDescription: String {
        switch code {
        case "CORPUS_WITHDRAWN":
            "A signed status withdrew this Corpus Version. Its local bytes were not erased, and no other Scripture was substituted."
        case "TRUST_KEY_COMPROMISED":
            "Scripture operations are paused until a reviewed signing-key rotation reaches this app."
        default:
            "The requested passage is unavailable. \(code)"
        }
    }
}

private struct NavigationRecoveryView: View {
    let code: String
    let onRetry: () -> Void

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                PatriBibleBrandLockup(compact: true)
                ContentUnavailableView(
                    "Passage navigation",
                    systemImage: "book.pages",
                    description: Text("The signed Scripture package must be available before choosing a passage. \(code)")
                )
                Button("Retry Scripture package", action: onRetry)
                    .buttonStyle(.borderedProminent)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("retry-passage-navigation")
            }
            .padding()
            .navigationTitle("Passage navigation")
        }
    }
}
