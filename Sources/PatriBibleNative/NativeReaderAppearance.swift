import SwiftUI

struct NativeReaderAppearance {
    let preference: NativeReaderPresentation.Appearance

    var colorScheme: ColorScheme {
        preference == .dark ? .dark : .light
    }

    var background: Color {
        switch preference {
        case .light: PatriBibleBrand.light
        case .paper: PatriBibleBrand.parchment
        case .dark: Color(red: 26 / 255, green: 29 / 255, blue: 28 / 255)
        }
    }

    var surface: Color {
        preference == .dark
            ? Color(red: 39 / 255, green: 42 / 255, blue: 40 / 255)
            : PatriBibleBrand.light
    }

    var ink: Color {
        preference == .dark ? PatriBibleBrand.light : PatriBibleBrand.ink
    }

    var secondary: Color {
        preference == .dark ? PatriBibleBrand.stoneLight : PatriBibleBrand.stoneDark
    }

    var accent: Color {
        preference == .dark ? PatriBibleBrand.brass : PatriBibleBrand.brassDark
    }

    var rule: Color {
        preference == .dark ? PatriBibleBrand.stoneDark : PatriBibleBrand.stoneLight
    }
}

extension View {
    func nativeReaderSheetPresentation() -> some View {
        modifier(NativeReaderSheetPresentation())
    }

    func nativeReaderInlineTitle() -> some View {
        #if os(iOS)
        navigationBarTitleDisplayMode(.inline)
        #else
        self
        #endif
    }

    func nativeReaderNavigationSurface(appearance: NativeReaderAppearance) -> some View {
        #if os(iOS)
        background(appearance.background.ignoresSafeArea())
            .toolbarBackground(appearance.background, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
        #else
        background(appearance.background.ignoresSafeArea())
        #endif
    }

    func nativeReaderVerseSheetPresentation(
        appearance: NativeReaderAppearance
    ) -> some View {
        #if os(iOS)
        nativeReaderSheetPresentation()
            .presentationBackground(appearance.background)
        #else
        self
        #endif
    }
}

private struct NativeReaderSheetPresentation: ViewModifier {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    func body(content: Content) -> some View {
        #if os(iOS)
        content
            .presentationDetents(dynamicTypeSize.isAccessibilitySize
                                 ? [.large] : [.fraction(NativeCompactStyle.sheetFraction), .large])
            .presentationDragIndicator(.visible)
            .presentationCornerRadius(NativeCompactStyle.sheetCornerRadius)
        #else
        content
        #endif
    }
}
