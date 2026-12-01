import CorpusVerifier
import SwiftUI

struct NativeReaderHeaderView: View {
    let passage: VerifiedPassage
    let appearance: NativeReaderAppearance
    let provenance: String
    let canChooseTranslation: Bool
    let canSearch: Bool
    let onChoosePassage: () -> Void
    let onChooseTranslation: () -> Void
    let onChoosePresentation: () -> Void
    let onSearch: () -> Void
    let onPrivacySupport: () -> Void
    let onLocalProfile: () -> Void
    let onYou: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize { expandedHeader }
            else {
                ViewThatFits(in: .horizontal) {
                    compactHeader
                    expandedHeader
                }
            }
        }
        .buttonStyle(.plain)
        .padding(.horizontal, dynamicTypeSize.isAccessibilitySize
                 ? NativeCompactStyle.accessibleReaderInset : NativeCompactStyle.readerInset)
        .padding(.top, NativeCompactStyle.gap)
        .padding(.bottom, NativeCompactStyle.headerGap)
        .background(appearance.background)
    }

    private var compactHeader: some View {
        HStack(spacing: NativeCompactStyle.headerGap) {
            HStack(spacing: NativeCompactStyle.rowGap) {
                passageButton
                Rectangle()
                    .fill(appearance.accent)
                    .frame(width: 1, height: NativeCompactStyle.selectorRuleHeight)
                    .accessibilityHidden(true)
                translationButton
            }
            .fixedSize(horizontal: true, vertical: false)
            Spacer(minLength: NativeCompactStyle.gap)
            searchButton
            moreMenu
        }
    }

    private var expandedHeader: some View {
        HStack(alignment: .top, spacing: NativeCompactStyle.headerGap) {
            VStack(alignment: .leading, spacing: NativeCompactStyle.gap) {
                passageButton
                translationButton
            }
            Spacer(minLength: 0)
            VStack(spacing: NativeCompactStyle.gap) {
                searchButton
                moreMenu
            }
        }
    }

    private var searchButton: some View {
        Button(action: onSearch) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 23, weight: .regular))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(ApprovedAdditionalEdition(rawValue: passage.translation.id) != nil ? "Exact" : "Search")
        .accessibilityHint(ApprovedAdditionalEdition(rawValue: passage.translation.id) != nil
                           ? "Find exact words or quoted phrases in this installed edition offline. Your query stays on this device."
                           : "Find passages in the current translation")
        .accessibilityIdentifier("search-scripture")
        .disabled(!canSearch)
    }

    private var moreMenu: some View {
        Menu {
            Button(action: onYou) { Label("You", systemImage: "person.crop.circle") }
                .accessibilityHint("Open your activity and personal settings")
                .accessibilityIdentifier("you")
            Button(action: onChoosePresentation) {
                Label("View Settings", systemImage: "textformat.size")
            }
            .accessibilityIdentifier("presentation-settings")
            Button(action: onLocalProfile) {
                Label("Local profile", systemImage: "person.crop.circle")
            }
            .accessibilityIdentifier("local-profile")
            Divider()
            Button(action: onPrivacySupport) {
                Label("Privacy & Support", systemImage: "hand.raised")
            }
            .accessibilityIdentifier("privacy-support")
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 23, weight: .medium))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("More reader actions")
        .accessibilityValue(provenance)
        .accessibilityIdentifier("reader-more")
    }

    private var passageButton: some View {
        NativeReaderSelector(
            title: "\(passage.bookName) \(passage.target.chapter)",
            expanded: dynamicTypeSize.isAccessibilitySize,
            action: onChoosePassage
        )
        .accessibilityLabel("Choose passage")
        .accessibilityValue(passage.accessibleLocation)
        .accessibilityIdentifier("choose-passage")
    }

    private var translationButton: some View {
        NativeReaderSelector(
            title: NativeCompactStyle.translationName(passage.translation.id),
            showsChevron: canChooseTranslation,
            expanded: dynamicTypeSize.isAccessibilitySize,
            action: onChooseTranslation
        )
        .accessibilityLabel("Translation")
        .accessibilityValue(
            "\(passage.translation.name), \(passage.translation.edition), identity \(passage.translation.id)"
        )
        .accessibilityIdentifier("translation-control")
        .disabled(!canChooseTranslation)
    }

}
