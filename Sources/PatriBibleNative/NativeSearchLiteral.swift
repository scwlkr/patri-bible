import Foundation
import SwiftUI

enum NativeSearchLiteral {
    static func ranges(query: String, in text: String) -> [Range<String.Index>] {
        let expression = try! NSRegularExpression(pattern: "[\\p{L}\\p{N}]+")
        func words(_ value: String) -> [(String, Range<String.Index>)] {
            expression.matches(in: value, range: NSRange(value.startIndex..., in: value)).compactMap {
                guard let range = Range($0.range, in: value) else { return nil }
                return (String(value[range]).folding(options: .caseInsensitive,
                    locale: Locale(identifier: "en_US_POSIX")), range)
            }
        }
        let needle = words(query).map(\.0), haystack = words(text)
        guard !needle.isEmpty, haystack.count >= needle.count else { return [] }
        return (0...(haystack.count - needle.count)).compactMap { start in
            guard Array(haystack[start..<(start + needle.count)].map(\.0)) == needle else { return nil }
            return haystack[start].1.lowerBound..<haystack[start + needle.count - 1].1.upperBound
        }
    }

    static func text(_ value: String, query: String, matched: Bool) -> AttributedString {
        var result = AttributedString(value)
        guard matched else { return result }
        for range in ranges(query: query, in: value) {
            if let lower = AttributedString.Index(range.lowerBound, within: result),
               let upper = AttributedString.Index(range.upperBound, within: result) {
                result[lower..<upper].inlinePresentationIntent = .stronglyEmphasized
            }
        }
        return result
    }
}
