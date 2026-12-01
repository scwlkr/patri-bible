import SwiftUI

enum NativeProfileStyle {
    static let gap: CGFloat = 12
    static let inset: CGFloat = 16
    static let cornerRadius: CGFloat = 16
    static let iconSize: CGFloat = 44
    static let minimumCountWidth: CGFloat = 82
    static let minimumLargeCountWidth: CGFloat = 112
    static var heading: Font { PatriBibleBrand.displayFont(size: 32, relativeTo: .largeTitle) }
    static var section: Font { PatriBibleBrand.displayFont(size: 22, relativeTo: .title2) }
    static var identity: Font { PatriBibleBrand.displayFont(size: 24, relativeTo: .title2) }
    static var row: Font { PatriBibleBrand.displayFont(size: 20, relativeTo: .headline) }
}

struct NativeProfileHeading: View {
    let title: String
    let subtitle: String
    let appearance: NativeReaderAppearance

    var body: some View {
        VStack(alignment: .leading, spacing: NativeCompactStyle.gap) {
            Text(title).font(NativeProfileStyle.heading).accessibilityAddTraits(.isHeader)
            Text(subtitle).font(PatriBibleBrand.controlFont()).foregroundStyle(appearance.secondary)
        }
        .fixedSize(horizontal: false, vertical: true)
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .listRowInsets(EdgeInsets(top: NativeProfileStyle.gap, leading: 0,
                                 bottom: NativeProfileStyle.gap, trailing: 0))
    }
}

struct NativeProfileSection<Content: View>: View {
    let title: String?
    let appearance: NativeReaderAppearance
    let content: Content

    init(_ title: String? = nil, appearance: NativeReaderAppearance,
         @ViewBuilder content: () -> Content) {
        self.title = title; self.appearance = appearance; self.content = content()
    }

    var body: some View {
        Section { content } header: {
            if let title {
                Text(title).font(NativeProfileStyle.section).foregroundStyle(appearance.ink)
                    .textCase(nil).accessibilityAddTraits(.isHeader)
            }
        }
        .listRowBackground(appearance.surface)
        .listRowSeparatorTint(appearance.rule)
    }
}

struct NativeProfileDestinationLabel: View {
    let title: String
    let systemImage: String
    var detail: String = ""
    let appearance: NativeReaderAppearance

    var body: some View {
        HStack(spacing: NativeProfileStyle.gap) {
            Image(systemName: systemImage)
                .font(.title3)
                .foregroundStyle(appearance.accent)
                .frame(width: NativeProfileStyle.iconSize, height: NativeProfileStyle.iconSize)
                .background(appearance.accent.opacity(0.12),
                            in: RoundedRectangle(cornerRadius: NativeHighlightStyle.cornerRadius))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: NativeCompactStyle.gap) {
                Text(title).font(NativeProfileStyle.row)
                if !detail.isEmpty { Text(detail).font(.footnote).foregroundStyle(appearance.secondary) }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(appearance.ink)
        .frame(maxWidth: .infinity, minHeight: NativeCompactStyle.touchTarget, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(detail)
    }
}

struct NativeProfileIdentity: View {
    let title: String
    let detail: String
    let appearance: NativeReaderAppearance

    var body: some View {
        HStack(spacing: NativeProfileStyle.inset) {
            Image(systemName: "person.crop.circle")
                .font(.largeTitle).foregroundStyle(appearance.accent).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: NativeCompactStyle.gap) {
                Text(title).font(NativeProfileStyle.identity)
                Text(detail).font(.subheadline).foregroundStyle(appearance.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, NativeProfileStyle.gap)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("profile-identity")
    }
}

struct NativeProfileHighlightSummary: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .title2) private var minimumCountWidth = NativeProfileStyle.minimumCountWidth
    @ScaledMetric(relativeTo: .title2) private var minimumLargeCountWidth = NativeProfileStyle.minimumLargeCountWidth
    let profile: NativeLocalProfile
    let appearance: NativeReaderAppearance

    private var columns: [GridItem] {
        if dynamicTypeSize.isAccessibilitySize { return [GridItem(.flexible(minimum: 0))] }
        // Portable profiles can contain 10,000 highlights. Reserve room for the
        // complete formatted count, while keeping small ordinary summaries compact.
        let minimum = profile.highlights.count >= 1_000 ? minimumLargeCountWidth : minimumCountWidth
        return [GridItem(.adaptive(minimum: minimum), spacing: NativeProfileStyle.gap)]
    }

    var body: some View {
        LazyVGrid(columns: columns, spacing: NativeProfileStyle.gap) {
            ForEach(NativeProfileHighlight.Color.allCases, id: \.rawValue) { color in
                let count = profile.highlights.filter { $0.color == color }.count
                VStack(spacing: NativeCompactStyle.headerGap) {
                    Capsule().fill(color.background(appearance: appearance))
                        .frame(height: NativeCompactStyle.gap)
                    Text(count.formatted()).font(NativeProfileStyle.identity)
                    Text(color.name).font(.caption).foregroundStyle(appearance.secondary)
                }
                .padding(NativeProfileStyle.gap)
                .frame(maxWidth: .infinity)
                .background(appearance.background, in: RoundedRectangle(cornerRadius: NativeProfileStyle.cornerRadius))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(color.name) highlights")
                .accessibilityValue("\(count)")
                .accessibilityIdentifier("profile-highlight-count-\(color.rawValue)")
            }
        }
        .padding(.vertical, NativeCompactStyle.gap)
    }
}

extension View {
    func nativeLibraryListAppearance(_ appearance: NativeReaderAppearance) -> some View {
        self
#if os(iOS)
            .listStyle(.insetGrouped)
#endif
            .font(PatriBibleBrand.controlFont())
            .nativeProfileListAppearance(appearance)
    }
}
