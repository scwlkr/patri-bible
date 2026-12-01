import Foundation

enum SearchLexicon {
    static func tokens(_ value: String) -> [String] {
        let normalized = value
            .precomposedStringWithCanonicalMapping
            .lowercased()
            .precomposedStringWithCanonicalMapping
        let scalars = Array(normalized.unicodeScalars)
        var tokens: [String] = []
        var current = ""

        func flush() {
            if !current.isEmpty { tokens.append(current) }
            current = ""
        }

        for (index, scalar) in scalars.enumerated() {
            if isInternalJoiner(scalar) {
                if !current.isEmpty, scalars.indices.contains(index + 1), isLexicalScalar(scalars[index + 1]) {
                    continue
                }
                flush()
            } else if isLexicalScalar(scalar) {
                current.unicodeScalars.append(scalar)
            } else {
                flush()
            }
        }
        flush()
        return tokens
    }

    static func matches(
        _ valueTokens: [String],
        queryTokens: [String],
        isPhrase: Bool
    ) -> Bool {
        guard !queryTokens.isEmpty else { return false }
        if !isPhrase {
            let values = Set(valueTokens)
            return queryTokens.allSatisfy(values.contains)
        }
        guard queryTokens.count <= valueTokens.count else { return false }
        for start in 0...(valueTokens.count - queryTokens.count) {
            if Array(valueTokens[start..<(start + queryTokens.count)]) == queryTokens { return true }
        }
        return false
    }

    private static func isLexicalScalar(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.properties.generalCategory {
        case .uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .modifierLetter, .otherLetter,
             .nonspacingMark, .spacingMark, .enclosingMark,
             .decimalNumber, .letterNumber, .otherNumber:
            return true
        default:
            return false
        }
    }

    private static func isInternalJoiner(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0x0027, 0x2018, 0x2019, 0x02BC, 0xFF07:
            return true
        default:
            return scalar.properties.generalCategory == .dashPunctuation
        }
    }
}
