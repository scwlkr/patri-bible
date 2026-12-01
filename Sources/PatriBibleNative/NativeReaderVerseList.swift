import CorpusVerifier
import SwiftUI

struct NativeReaderVerseList: View {
    let verses: [ScriptureVerse]
    let presentation: NativeReaderPresentation
    let appearance: NativeReaderAppearance
    let selectedVerseNumbers: Set<Int>
    let onSelect: ((Int) -> Void)?
    var highlightColors: [Int: NativeProfileHighlight.Color] = [:]
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        LazyVStack(alignment: .leading, spacing: 4) {
            ForEach(verses, id: \.number) { verse in
                VStack(alignment: .leading, spacing: 4) {
                    if let headings = verse.presentation?.headings {
                        ForEach(Array(headings.enumerated()), id: \.offset) { _, heading in
                            Text(heading.text)
                                .font(headingFont(level: heading.level))
                                .italic()
                                .foregroundStyle(
                                    heading.kind == "reference" ? appearance.secondary
                                        : verseAccent(for: verse.number)
                                )
                                .fixedSize(horizontal: false, vertical: true)
                                .accessibilityHeading(.h2)
                        }
                    }

                    if let blocks = verse.presentation?.blocks, !blocks.isEmpty {
                        ForEach(Array(blocks.enumerated()), id: \.offset) { index, block in
                            verseLine(
                                number: index == 0 ? verse.number : nil,
                                text: block.text,
                                hasFootnotes: index == blocks.count - 1
                                    && verse.presentation?.footnotes.isEmpty == false,
                                identifier: "verse-text-\(verse.number)-\(index)", highlightedVerse: verse.number
                            )
                                .padding(.top, block.paragraphStart ? 1 : 0)
                                .padding(.leading, blockIndent(block))
                        }
                    } else {
                        verseLine(
                            number: verse.number,
                            text: verse.text,
                            hasFootnotes: verse.presentation?.footnotes.isEmpty == false,
                            identifier: "verse-text-\(verse.number)", highlightedVerse: verse.number
                        )
                    }

                }
                .padding(.vertical, 1)
                .padding(.horizontal, 3)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    highlightColors[verse.number]?.background(appearance: appearance)
                        ?? (selectedVerseNumbers.contains(verse.number) ? appearance.accent.opacity(0.15) : Color.clear),
                    in: RoundedRectangle(cornerRadius: 9)
                )
                .overlay {
                    if selectedVerseNumbers.contains(verse.number) {
                        RoundedRectangle(cornerRadius: 9).stroke(appearance.accent, lineWidth: 1)
                    }
                }
                .modifier(VerseSelection(verse: verse, selected: selectedVerseNumbers.contains(verse.number), onSelect: onSelect))
            }
        }
    }

    private func highlightValue(for verse: Int) -> String {
        let color = highlightColors[verse].map { "\($0.name) highlight" } ?? "Not highlighted"
        return selectedVerseNumbers.contains(verse) ? "Selected. \(color)" : color
    }

    private func verseLine(
        number: Int?, text: String, hasFootnotes: Bool, identifier: String, highlightedVerse: Int
    ) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 11) {
            if let number {
                Text("\(number)")
                    .font(PatriBibleBrand.displayFont(size: 15, relativeTo: .caption))
                    .foregroundStyle(verseAccent(for: highlightedVerse))
                    .frame(minWidth: 17, alignment: .trailing)
                    .accessibilityHidden(true)
            } else {
                Color.clear.frame(width: 17, height: 1)
                    .accessibilityHidden(true)
            }
            (Text(text) + (hasFootnotes ? Text("†").foregroundColor(verseAccent(for: highlightedVerse)) : Text("")))
                .font(scriptureFont)
                .lineSpacing(lineSpacing)
                .foregroundStyle(appearance.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityLabel(
                    (number.map { "Verse \($0). \(text)" } ?? text)
                        + (hasFootnotes ? " Footnotes in verse actions." : "")
                )
                .accessibilityIdentifier(identifier)
                .accessibilityValue(highlightValue(for: highlightedVerse))
        }
    }

    private func verseAccent(for verse: Int) -> Color {
        highlightColors[verse] == nil ? appearance.accent : appearance.ink
    }

    private var scriptureFont: Font {
        if dynamicTypeSize.isAccessibilitySize {
            return presentation.typeTreatment == .serif
                ? PatriBibleBrand.displayFont(size: 19, relativeTo: .body)
                : .body
        }
        let size: CGFloat
        let style: Font.TextStyle
        switch presentation.textSize {
        case .small: size = 15; style = .callout
        case .standard: size = 17; style = .body
        case .large: size = 21; style = .title3
        }
        return presentation.typeTreatment == .serif
            ? PatriBibleBrand.displayFont(size: size, relativeTo: style)
            : .system(style, design: .default)
    }

    private func headingFont(level: Int) -> Font {
        switch level {
        case 1: PatriBibleBrand.displayFont(size: 17, relativeTo: .title2)
        case 2: PatriBibleBrand.displayFont(size: 16, relativeTo: .title3)
        default: PatriBibleBrand.displayFont(size: 15, relativeTo: .headline)
        }
    }

    private var lineSpacing: CGFloat {
        if dynamicTypeSize.isAccessibilitySize { return 0 }
        return switch presentation.lineSpacing {
        case .compact: 0
        case .standard: 1
        case .relaxed: 5
        }
    }

    private func blockIndent(_ block: ScripturePresentationBlock) -> CGFloat {
        guard block.style == "poetry" || block.style == "list" else { return 0 }
        return CGFloat(max(0, (block.level ?? 1) - 1)) * 18
    }
}

private struct VerseSelection: ViewModifier {
    let verse: ScriptureVerse
    let selected: Bool
    let onSelect: ((Int) -> Void)?

    func body(content: Content) -> some View {
        if let onSelect {
            content
                .contentShape(Rectangle())
                .onTapGesture { onSelect(verse.number) }
                .accessibilityAddTraits(selected ? [.isSelected] : [])
                .accessibilityAction(named: "\(selected ? "Deselect" : "Select") verse \(verse.number)") { onSelect(verse.number) }
                .accessibilityHint(verse.presentation?.footnotes.isEmpty == false
                    ? "\(selected ? "Deselects" : "Selects") verse \(verse.number) for actions and footnotes"
                    : "\(selected ? "Deselects" : "Selects") verse \(verse.number) for actions")
        } else {
            content
        }
    }
}
