import SwiftUI

enum NativeCompactStyle {
    static let touchTarget: CGFloat = 44
    static let gap: CGFloat = 4
    static let rowGap: CGFloat = 12
    static let cornerRadius: CGFloat = 6
    static let readerInset: CGFloat = 20
    static let accessibleReaderInset: CGFloat = 16
    static let headerGap: CGFloat = 8
    static let selectorRuleHeight: CGFloat = 30
    static let chapterControlSize: CGFloat = 48
    static let chapterFadeExtension: CGFloat = 24
    static let readerBottomSpacing: CGFloat = 16
    static let pickerInset: CGFloat = 12
    static let sheetCornerRadius: CGFloat = 24
    static let sheetFraction: CGFloat = 0.75

    static func translationName(_ id: String) -> String {
        switch id {
        case let id where id.hasPrefix("kjv"): "KJV"
        case let id where id.hasPrefix("web"): "WEB"
        case let id where id.hasPrefix("bsb"): "BSB"
        case "net-engnet2016eb": "NET"
        case "asv-1901": "ASV"
        case "fbv-ebible-20260808": "FBV"
        case "dra-1899": "DR"
        case let id where id.hasPrefix("fixture"): "Fixture"
        default: "Edition"
        }
    }
}

struct NativeReaderSelector: View {
    let title: String
    var showsChevron = true
    var expanded = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: NativeCompactStyle.gap) {
                Text(title)
                    .multilineTextAlignment(.leading)
                if showsChevron {
                    Image(systemName: "chevron.down")
                        .font(.caption.weight(.semibold))
                }
            }
            .font(PatriBibleBrand.displayFont(size: 20, relativeTo: .title3))
            .frame(maxWidth: expanded ? .infinity : nil,
                   minHeight: NativeCompactStyle.touchTarget, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct NativeChapterGrid: View {
    let chapters: [Int]
    @Binding var selection: Int
    let appearance: NativeReaderAppearance
    @ScaledMetric(relativeTo: .body) private var minimumWidth = NativeCompactStyle.touchTarget

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: minimumWidth), spacing: NativeCompactStyle.gap)],
                  spacing: NativeCompactStyle.gap) {
            ForEach(chapters, id: \.self) { chapter in
                Button { selection = chapter } label: {
                    Text("\(chapter)")
                        .font(.body.weight(selection == chapter ? .bold : .regular))
                        .frame(maxWidth: .infinity, minHeight: NativeCompactStyle.touchTarget)
                        .background(selection == chapter ? appearance.accent : appearance.surface,
                                    in: RoundedRectangle(cornerRadius: NativeCompactStyle.cornerRadius))
                        .foregroundStyle(selection == chapter ? appearance.background : appearance.ink)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Chapter \(chapter)")
                .accessibilityAddTraits(selection == chapter ? [.isSelected] : [])
                .accessibilityIdentifier("chapter-\(chapter)")
            }
        }
        .accessibilityIdentifier("chapter-picker")
    }
}

struct NativeTranslationRow<Actions: View>: View {
    let translationID: String
    let name: String
    let edition: String
    var isCurrent = false
    var availability: String?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let onOpen: (() -> Void)?
    @ViewBuilder let actions: () -> Actions

    var body: some View {
        HStack(spacing: NativeCompactStyle.rowGap) {
            if let onOpen {
                Button(action: onOpen) { identity }
                    .buttonStyle(.plain)
                    .accessibilityLabel(name)
                    .accessibilityValue("\(edition), \(availability ?? "Available offline")")
                    .accessibilityHint("Keeps the current passage target in this translation")
                    .accessibilityIdentifier("open-\(translationID)")
            } else {
                identity
            }
            if isCurrent {
                Image(systemName: "checkmark")
                    .foregroundStyle(.tint)
                    .accessibilityLabel("Reading")
            }
            actions()
        }
    }

    private var identity: some View {
        HStack(spacing: NativeCompactStyle.rowGap) {
            Text(NativeCompactStyle.translationName(translationID))
                .font(PatriBibleBrand.controlFont(size: 12, relativeTo: .caption).weight(.semibold))
                .frame(minWidth: NativeCompactStyle.touchTarget, minHeight: NativeCompactStyle.touchTarget)
                .background(.quaternary, in: RoundedRectangle(cornerRadius: NativeCompactStyle.cornerRadius))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: NativeCompactStyle.gap) {
                Text(name)
                    .font(PatriBibleBrand.controlFont().weight(.semibold))
                Text(availability.map { "\($0) · \(edition)" } ?? edition)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                    .font(PatriBibleBrand.controlFont(size: 12, relativeTo: .caption))
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .contentShape(Rectangle())
    }
}
