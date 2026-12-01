import SwiftUI

private struct NativeReadingLayout: ViewModifier {
    let presentation: NativeReaderPresentation
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    func body(content: Content) -> some View {
        content
            .frame(maxWidth: maximumWidth, alignment: .leading)
            .padding(.horizontal, horizontalPadding)
            .frame(maxWidth: .infinity)
    }

    private var maximumWidth: CGFloat {
        if dynamicTypeSize.isAccessibilitySize { return .infinity }
        return switch presentation.readingMeasure {
        case .focused: 520
        case .standard: 680
        case .wide: 840
        }
    }

    private var horizontalPadding: CGFloat {
        if dynamicTypeSize.isAccessibilitySize { return 16 }
        return switch presentation.readingMeasure {
        case .focused: 48
        case .standard: 24
        case .wide: 12
        }
    }
}

extension View {
    func nativeReadingLayout(_ presentation: NativeReaderPresentation) -> some View {
        modifier(NativeReadingLayout(presentation: presentation))
    }
}
