import SwiftUI

enum PatriBibleBrand {
    static let displayFontName = "Source Serif 4"
    static let controlFontName = "Source Sans 3"

    static let ink = Color(red: 19 / 255, green: 17 / 255, blue: 14 / 255)
    static let parchment = Color(red: 244 / 255, green: 237 / 255, blue: 223 / 255)
    static let light = Color(red: 255 / 255, green: 253 / 255, blue: 248 / 255)
    static let stoneDark = Color(red: 81 / 255, green: 75 / 255, blue: 67 / 255)
    static let stoneLight = Color(red: 207 / 255, green: 196 / 255, blue: 178 / 255)
    static let brass = Color(red: 176 / 255, green: 138 / 255, blue: 82 / 255)
    static let brassDark = Color(red: 125 / 255, green: 96 / 255, blue: 55 / 255)

    static func displayFont(size: CGFloat, relativeTo style: Font.TextStyle) -> Font {
        .custom(displayFontName, size: size, relativeTo: style)
    }

    static func controlFont(size: CGFloat = 17, relativeTo style: Font.TextStyle = .body) -> Font {
        .custom(controlFontName, size: size, relativeTo: style)
    }
}

struct PatriBibleBrandMark: View {
    var size: CGFloat = 28

    var body: some View {
        Image("PatriBibleMark", bundle: .main)
            .resizable()
            .renderingMode(.template)
            .scaledToFit()
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

struct PatriBibleBrandLockup: View {
    var compact = false

    var body: some View {
        HStack(spacing: compact ? 8 : 11) {
            PatriBibleBrandMark(size: compact ? 22 : 30)
            Text("PATRI BIBLE")
                .font(PatriBibleBrand.displayFont(
                    size: compact ? 16 : 19,
                    relativeTo: compact ? .subheadline : .headline
                ))
                .tracking(compact ? 1.8 : 2.6)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Patri Bible")
    }
}

private struct PatriBibleBrandChrome: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        content
            .font(PatriBibleBrand.controlFont())
            .tint(colorScheme == .dark ? PatriBibleBrand.brass : PatriBibleBrand.brassDark)
    }
}

extension View {
    func patriBibleBrandChrome() -> some View {
        modifier(PatriBibleBrandChrome())
    }
}
