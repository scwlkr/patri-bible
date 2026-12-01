import SwiftUI

enum NativeHighlightStyle {
    static let gap: CGFloat = 8
    static let sectionGap: CGFloat = 12
    static let cornerRadius: CGFloat = 9
    static let minimumColorWidth: CGFloat = 90
    static let iconSize: CGFloat = 36
    static var titleFont: Font { PatriBibleBrand.displayFont(size: 20, relativeTo: .headline) }
    static var referenceFont: Font { PatriBibleBrand.displayFont(size: 18, relativeTo: .body) }
}

extension NativeProfileHighlight.Color {
    var name: String { rawValue.capitalized }

    func backgroundHex(dark: Bool) -> UInt32 {
        switch self {
        case .yellow: dark ? 0x4B3D21 : 0xF4DEA2
        case .green: dark ? 0x263F30 : 0xC5DFC9
        case .blue: dark ? 0x273C50 : 0xC8DBF0
        case .pink: dark ? 0x4A2F3C : 0xF0CEDA
        case .purple: dark ? 0x3C314D : 0xDDCDEE
        }
    }

    func background(appearance: NativeReaderAppearance) -> SwiftUI.Color {
        let hex = backgroundHex(dark: appearance.preference == .dark)
        return SwiftUI.Color(red: Double((hex >> 16) & 0xFF) / 255,
                             green: Double((hex >> 8) & 0xFF) / 255,
                             blue: Double(hex & 0xFF) / 255)
    }
}

struct NativeHighlightColorsView: View {
    let appearance: NativeReaderAppearance
    let selectedColor: NativeProfileHighlight.Color?
    let onChoose: (NativeProfileHighlight.Color) -> Void

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: NativeHighlightStyle.minimumColorWidth), spacing: NativeHighlightStyle.gap)],
                  spacing: NativeHighlightStyle.gap) {
            ForEach(NativeProfileHighlight.Color.allCases, id: \.rawValue) { color in
                Button { onChoose(color) } label: {
                    HStack(spacing: NativeHighlightStyle.gap / 2) {
                        Image(systemName: selectedColor == color ? "checkmark.circle.fill" : "circle")
                        Text(color.name).font(.subheadline)
                    }
                    .frame(maxWidth: .infinity, minHeight: NativeCompactStyle.touchTarget)
                    .foregroundStyle(appearance.ink)
                    .background(color.background(appearance: appearance), in: RoundedRectangle(cornerRadius: NativeHighlightStyle.cornerRadius))
                    .overlay { RoundedRectangle(cornerRadius: NativeHighlightStyle.cornerRadius).stroke(appearance.rule, lineWidth: 1) }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(color.name) highlight")
                .accessibilityValue(selectedColor == color ? "Selected" : "Not selected")
                .accessibilityAddTraits(selectedColor == color ? .isSelected : [])
                .accessibilityIdentifier("highlight-\(color.rawValue)")
            }
        }
    }
}
