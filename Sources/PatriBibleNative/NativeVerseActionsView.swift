import CorpusVerifier
import SwiftUI

struct NativeVerseActionsView: View {
    let selection: NativeVerseActionSelection
    @ObservedObject var readerStateModel: NativeReaderStateController
    let appearance: NativeReaderAppearance
    let onClose: () -> Void
    let onCollapse: () -> Void
    let onViewChapter: () -> Void
    @State private var child: NativeVerseActionRequest?
    @State private var didCopyReference = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: NativeHighlightStyle.sectionGap) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: NativeCompactStyle.gap) {
                        Text(selection.reference)
                            .font(PatriBibleBrand.displayFont(size: 26, relativeTo: .title2))
                            .accessibilityHeading(.h2)
                        Text(selection.passage.translation.name).font(.caption).foregroundStyle(appearance.secondary)
                    }
                    Spacer()
                    Button(action: onClose) {
                        Image(systemName: "xmark")
                            .frame(width: NativeCompactStyle.touchTarget, height: NativeCompactStyle.touchTarget)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Clear selection and close verse actions")
                    .accessibilityIdentifier("close-verse-actions")
                }
                Text(selection.text)
                    .font(PatriBibleBrand.displayFont(size: 17, relativeTo: .body))
                    .foregroundStyle(appearance.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("selected-verse-preview")
                NativeVerseActionButtons(selection: selection, appearance: appearance) { kind in
                    child = NativeVerseActionRequest(kind: kind, selection: selection)
                }
                row("View Chapter", systemName: "book.pages", identifier: "view-selected-chapter", action: onViewChapter)
                row(didCopyReference ? "Reference Copied" : "Copy Reference", systemName: "link",
                    identifier: "copy-selected-reference") {
                    copyNativeVerseText("\(selection.reference) (\(selection.translationLabel))")
                    didCopyReference = true
                }
                row("Collapse verse actions", systemName: "chevron.down",
                    identifier: "collapse-verse-actions", action: onCollapse)
                ForEach(selection.verses, id: \.number) { verse in
                    if let footnotes = verse.presentation?.footnotes, !footnotes.isEmpty {
                        VStack(alignment: .leading, spacing: NativeCompactStyle.headerGap) {
                            Text("Footnotes · verse \(verse.number)").font(.headline).accessibilityHeading(.h2)
                            ForEach(Array(footnotes.enumerated()), id: \.offset) { _, footnote in
                                Text("\(footnote.reference) · \(footnote.text)")
                                    .font(.footnote).foregroundStyle(appearance.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .accessibilityLabel("Footnote for verse \(verse.number). \(footnote.reference). \(footnote.text)")
                            }
                        }
                    }
                }
            }
            .frame(maxWidth: 560, alignment: .leading)
            .padding(NativeCompactStyle.readerInset)
            .frame(maxWidth: .infinity)
        }
        .foregroundStyle(appearance.ink)
        .background(appearance.background.ignoresSafeArea())
        .preferredColorScheme(appearance.colorScheme)
        .accessibilityIdentifier("verse-actions-scroll")
        .sheet(item: $child) { request in
            NativeVerseSelectionDestination(request: request, readerStateModel: readerStateModel, appearance: appearance)
                .nativeReaderSheetPresentation()
        }
    }

    private func row(_ title: String, systemName: String, identifier: String,
                     action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: systemName)
                .font(PatriBibleBrand.displayFont(size: 18, relativeTo: .body))
                .frame(maxWidth: .infinity, minHeight: NativeCompactStyle.touchTarget, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
    }
}

struct NativeVerseSelectionDestination: View {
    let request: NativeVerseActionRequest
    @ObservedObject var readerStateModel: NativeReaderStateController
    let appearance: NativeReaderAppearance
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        switch request.kind {
        case .folders:
            NativeSaveFoldersView(references: request.selection.references, readerStateModel: readerStateModel,
                                  defaultTranslationID: request.selection.passage.translation.id)
        case .highlight:
            NavigationStack {
                ScrollView {
                    NativeVerseHighlightActions(references: request.selection.references,
                        selectionLabel: request.selection.reference, defaultTranslationID: request.selection.passage.translation.id,
                        readerStateModel: readerStateModel,
                        appearance: appearance)
                        .padding(NativeCompactStyle.readerInset)
                }
                .nativeReaderNavigationSurface(appearance: appearance)
                .navigationTitle("Highlight")
                .nativeReaderInlineTitle()
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            }
        case .expanded:
            EmptyView()
        }
    }
}
