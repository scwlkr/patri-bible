import CorpusVerifier
import SwiftUI

struct QuietFocusReaderView: View {
    let passage: VerifiedPassage
    @ObservedObject var readerStateModel: NativeReaderStateController
    let onNavigate: (PassageTarget) -> Void
    let onChoosePassage: () -> Void
    let onChooseTranslation: () -> Void
    let onChoosePresentation: () -> Void
    let onSearch: () -> Void
    let onPrivacySupport: () -> Void
    let onLocalProfile: () -> Void
    let onYou: () -> Void
    let onOpenProfileReference: (NativeReaderResume) async -> String?
    let canChooseTranslation: Bool
    let canSearch: Bool
    let isBundledTranslation: Bool

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var readingPlaceDrag = NativeReadingPlaceDragController()
    @State private var scriptureFrame: CGRect = .zero
    @State private var dockFrame: CGRect = .zero
    @State private var selectedVerseNumbers: Set<Int> = []
    @State private var verseActionRequest: NativeVerseActionRequest?
    @State private var verseTrayHeight: CGFloat = 0

    private var presentation: NativeReaderPresentation {
        readerStateModel.snapshot.presentation
    }

    private var appearance: NativeReaderAppearance {
        NativeReaderAppearance(preference: presentation.appearance)
    }

    var body: some View {
        VStack(spacing: 0) {
            NativeReaderHeaderView(
                passage: passage,
                appearance: appearance,
                provenance: readerProvenance,
                canChooseTranslation: canChooseTranslation,
                canSearch: canSearch,
                onChoosePassage: { clearSelection(); onChoosePassage() },
                onChooseTranslation: { clearSelection(); onChooseTranslation() },
                onChoosePresentation: { clearSelection(); onChoosePresentation() },
                onSearch: { clearSelection(); onSearch() },
                onPrivacySupport: { clearSelection(); onPrivacySupport() },
                onLocalProfile: { clearSelection(); onLocalProfile() },
                onYou: { clearSelection(); onYou() }
            )
            NativeReadingPlaceBar(passage: passage, readerStateModel: readerStateModel,
                                  drag: readingPlaceDrag,
                                  onOpenReference: onOpenProfileReference)
            ScrollView {
                NativeReaderVerseList(
                    verses: passage.verses,
                    presentation: presentation,
                    appearance: appearance,
                    selectedVerseNumbers: selectedVerseNumbers,
                    onSelect: toggleVerse,
                    highlightColors: (readerStateModel.snapshot.profile ?? .defaults).highlightColors(
                        translationID: passage.translation.id, bookID: passage.target.bookID,
                        chapter: passage.target.chapter
                    )
                )
                .nativeReadingLayout(presentation)
                .padding(.top, 16)
                .padding(.bottom, NativeCompactStyle.readerBottomSpacing)
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
            }
            .id("\(passage.translation.id):\(passage.target.bookID):\(passage.target.chapter):\(passage.target.verse ?? 0):\(passage.target.endVerse ?? 0)")
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("reader-scripture")
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: {
                scriptureFrame = $0
            }
            .onDrop(of: [NativeReadingPlaceDragController.type], delegate: NativeReadingPlaceDrop(drag: readingPlaceDrag, destination: .chapter,
                validHeight: { NativeReadingPlaceDrop.visibleChapterHeight(scripture: scriptureFrame, dock: dockFrame) }))
            .overlay(alignment: .top) {
                if let item = readingPlaceDrag.active {
                    Label("Move to \(item.destination)", systemImage: "bookmark")
                        .font(.footnote)
                        .padding(NativeCompactStyle.headerGap)
                        .background(readingPlaceDrag.destination == .chapter ? appearance.accent : appearance.surface,
                                    in: RoundedRectangle(cornerRadius: NativeCompactStyle.cornerRadius))
                        .foregroundStyle(readingPlaceDrag.destination == .chapter ? appearance.background : appearance.ink)
                        .allowsHitTesting(false)
                        .accessibilityIdentifier("reading-place-move-target")
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                VStack(spacing: 0) {
                    chapterNavigation.overlay {
                        if readingPlaceDrag.active != nil {
                            Label("Remove bookmark", systemImage: "trash")
                                .font(.callout)
                                .frame(maxWidth: .infinity, minHeight: NativeCompactStyle.chapterControlSize)
                                .background(readingPlaceDrag.destination == .removal ? appearance.accent : appearance.surface)
                                .foregroundStyle(readingPlaceDrag.destination == .removal ? appearance.background : appearance.ink)
                                .contentShape(Rectangle())
                                .onDrop(of: [NativeReadingPlaceDragController.type], delegate: NativeReadingPlaceDrop(drag: readingPlaceDrag, destination: .removal))
                                .accessibilityIdentifier("reading-place-remove-target")
                        }
                    }
                    if let selection {
                        if verseActionRequest == nil {
                            NativeVerseActionTray(selection: selection, appearance: appearance) { kind in
                                guard verseActionRequest == nil else { return }
                                verseActionRequest = NativeVerseActionRequest(kind: kind, selection: selection)
                            }
                            .background(GeometryReader { geometry in
                                Color.clear.preference(key: NativeVerseTrayHeight.self, value: geometry.size.height)
                            })
                            .onPreferenceChange(NativeVerseTrayHeight.self) { verseTrayHeight = $0 }
                        } else {
                            Color.clear.frame(height: verseTrayHeight).accessibilityHidden(true)
                        }
                    }
                }
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: {
                    dockFrame = $0
                }
            }
        }
        .foregroundStyle(appearance.ink)
        .background(appearance.background.ignoresSafeArea())
        .preferredColorScheme(appearance.colorScheme)
        .sheet(item: $verseActionRequest) { request in
            Group {
                switch request.kind {
                case .expanded:
                    NativeVerseActionsView(
                        selection: request.selection,
                        readerStateModel: readerStateModel,
                        appearance: appearance,
                        onClose: clearSelection,
                        onCollapse: { verseActionRequest = nil },
                        onViewChapter: {
                            clearSelection()
                            onNavigate(PassageTarget(
                                bookID: passage.target.bookID,
                                chapter: passage.target.chapter
                            ))
                        }
                    )
                case .highlight, .folders:
                    NativeVerseSelectionDestination(request: request, readerStateModel: readerStateModel, appearance: appearance)
                }
            }
            .foregroundStyle(appearance.ink)
            .tint(appearance.accent)
            .preferredColorScheme(appearance.colorScheme)
            .nativeReaderVerseSheetPresentation(appearance: appearance)
        }
        .onChange(of: passage.target) { _, _ in clearSelection() }
        .onChange(of: passage.translation.id) { _, _ in clearSelection() }
        .onChange(of: readerStateModel.profileGeneration) { _, _ in clearSelection() }
        .onChange(of: scenePhase) { _, phase in if phase != .active { readingPlaceDrag.cancel() } }
        .onDisappear { readingPlaceDrag.cancel() }
        .onChange(of: verseActionRequest?.id) { _, request in if request != nil { readingPlaceDrag.cancel() } }
        .overlay {

        }
    }

    private var chapterNavigation: some View {
        HStack {
            chapterButton(
                systemName: "chevron.left", label: "Previous chapter",
                identifier: "previous-chapter", target: passage.navigation.previousChapter
            )
            Spacer(minLength: 0)
            chapterButton(
                systemName: "chevron.right", label: "Next chapter",
                identifier: "next-chapter", target: passage.navigation.nextChapter
            )
        }
        .padding(.horizontal, NativeCompactStyle.readerInset)
        .padding(.vertical, NativeCompactStyle.headerGap)
        .background(alignment: .bottom) {
            chapterDockBackdrop
                .padding(.top, usesOpaqueChapterDock ? 0 : -NativeCompactStyle.chapterFadeExtension)
                .ignoresSafeArea(.container, edges: .bottom)
        }
    }

    private var chapterDockBackdrop: some View {
        Group {
            if usesOpaqueChapterDock {
                Rectangle().fill(appearance.background)
            } else {
                ZStack {
                    Rectangle()
                        .fill(.ultraThinMaterial)
                        .mask(LinearGradient(
                            colors: [.clear, .black],
                            startPoint: .top,
                            endPoint: .bottom
                        ))
                    LinearGradient(
                        stops: [
                            .init(color: appearance.background.opacity(0), location: 0),
                            .init(color: appearance.background.opacity(0.45), location: 0.45),
                            .init(color: appearance.background, location: 0.8),
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var usesOpaqueChapterDock: Bool {
        reduceTransparency || colorSchemeContrast == .increased || dynamicTypeSize.isAccessibilitySize
    }

    private func chapterButton(
        systemName: String, label: String, identifier: String, target: PassageTarget?
    ) -> some View {
        Button {
            if let target { clearSelection(); onNavigate(target) }
        } label: {
            Image(systemName: systemName)
                .font(.system(size: 19, weight: .medium))
                .frame(width: NativeCompactStyle.chapterControlSize,
                       height: NativeCompactStyle.chapterControlSize)
                .overlay { Circle().stroke(appearance.rule, lineWidth: 1) }
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(target == nil)
        .opacity(target == nil ? 0.45 : 1)
        .accessibilityLabel(label)
        .accessibilityIdentifier(identifier)
    }

    private var selection: NativeVerseActionSelection? {
        NativeVerseActionSelection(passage: passage, numbers: selectedVerseNumbers)
    }

    private func toggleVerse(_ number: Int) {
        guard readingPlaceDrag.active == nil else { return }
        guard passage.verses.contains(where: { $0.number == number }) else { return }
        if !selectedVerseNumbers.insert(number).inserted { selectedVerseNumbers.remove(number) }
    }

    private func clearSelection() {
        readingPlaceDrag.cancel()
        verseActionRequest = nil
        selectedVerseNumbers = []
    }

    private var readerProvenance: String {
        let availability = isBundledTranslation
            ? "Bundled for offline reading" : "Downloaded for offline reading"
        return "\(presentation.appearance.rawValue.capitalized) appearance; \(readerStateModel.snapshot.profile?.saves.count ?? 0) saved passages; \(availability)"
    }

    private var passageTargetToken: String {
        [
            passage.target.bookID,
            String(passage.target.chapter),
            passage.target.verse.map(String.init) ?? "chapter",
            passage.target.endVerse.map(String.init) ?? "single",
        ].joined(separator: ".")
    }
}

private struct NativeVerseTrayHeight: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() }
}
