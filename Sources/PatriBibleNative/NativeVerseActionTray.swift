import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

enum NativeVerseActionStyle {
    static let cardHeight: CGFloat = 72
    static let gap: CGFloat = 8
    static let inset: CGFloat = 16
    static let radius: CGFloat = 12
    static let expandDistance: CGFloat = 24
}

struct NativeVerseActionTray: View {
    let selection: NativeVerseActionSelection
    let appearance: NativeReaderAppearance
    let onPresent: (NativeVerseActionRequest.Kind) -> Void

    var body: some View {
        VStack(spacing: 0) {
            NativeVerseActionButtons(selection: selection, appearance: appearance, compact: true, onPresent: onPresent)
            Button { onPresent(.expanded) } label: {
                Label("Swipe up for more", systemImage: "chevron.up")
                    .font(.caption)
                    .frame(maxWidth: .infinity, minHeight: NativeCompactStyle.touchTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(appearance.secondary)
            .accessibilityLabel("Expand verse actions")
            .accessibilityValue(selection.reference)
            .accessibilityIdentifier("expand-verse-actions")
            .simultaneousGesture(DragGesture(minimumDistance: NativeVerseActionStyle.expandDistance)
                .onEnded { value in
                    if value.translation.height < -NativeVerseActionStyle.expandDistance { onPresent(.expanded) }
                })
        }
        .padding(.horizontal, NativeVerseActionStyle.inset)
        .padding(.top, NativeVerseActionStyle.gap)
        .background {
            UnevenRoundedRectangle(topLeadingRadius: NativeCompactStyle.sheetCornerRadius,
                                   topTrailingRadius: NativeCompactStyle.sheetCornerRadius)
                .fill(appearance.surface)
                .ignoresSafeArea(.container, edges: .bottom)
        }
        .overlay(alignment: .top) { Divider().overlay(appearance.rule).accessibilityHidden(true) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Selected verses")
        .accessibilityValue(selection.reference)
        .accessibilityIdentifier("compact-verse-actions")
    }
}

struct NativeVerseActionButtons: View {
    let selection: NativeVerseActionSelection
    let appearance: NativeReaderAppearance
    var compact = false
    let onPresent: (NativeVerseActionRequest.Kind) -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .body) private var iconSize = 21.0
    @State private var didCopy = false

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize && !compact {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())],
                          spacing: NativeVerseActionStyle.gap) { buttons }
            } else {
                HStack(spacing: NativeVerseActionStyle.gap) { buttons }
            }
        }
        .buttonStyle(.plain)
        .onChange(of: selection.reference) { _, _ in didCopy = false }
    }

    @ViewBuilder private var buttons: some View {
            Button { onPresent(.highlight) } label: { label("Highlight", systemName: "highlighter") }
                .accessibilityIdentifier("highlight-selected-verses")
            Button { copyNativeVerseText(selection.shareText); didCopy = true } label: {
                label(didCopy ? "Copied" : "Copy", systemName: "doc.on.doc")
            }
            .accessibilityIdentifier("copy-selected-verse")
            ShareLink(item: selection.shareText) { label("Share", systemName: "square.and.arrow.up") }
                .accessibilityIdentifier("share-selected-verse")
            Button { onPresent(.folders) } label: { label("Save to folder", systemName: "folder") }
                .accessibilityIdentifier("choose-save-folders")
    }

    private func label(_ title: String, systemName: String) -> some View {
        VStack(spacing: NativeVerseActionStyle.gap) {
            Image(systemName: systemName)
                .font(usesSymbolsOnly ? .system(size: min(iconSize, NativeCompactStyle.touchTarget)) : .title3)
            if !usesSymbolsOnly {
                Text(title).font(.subheadline).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, minHeight: NativeVerseActionStyle.cardHeight)
        .padding(.horizontal, NativeVerseActionStyle.gap / 2)
        .foregroundStyle(appearance.ink)
        .background(appearance.background, in: RoundedRectangle(cornerRadius: NativeVerseActionStyle.radius))
        .overlay { RoundedRectangle(cornerRadius: NativeVerseActionStyle.radius).stroke(appearance.rule, lineWidth: 1) }
        .contentShape(RoundedRectangle(cornerRadius: NativeVerseActionStyle.radius))
        .accessibilityLabel(title)
    }

    private var usesSymbolsOnly: Bool { compact && dynamicTypeSize.isAccessibilitySize }
}

func copyNativeVerseText(_ text: String) {
    #if canImport(UIKit)
    UIPasteboard.general.string = text
    #elseif canImport(AppKit)
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(text, forType: .string)
    #endif
}
