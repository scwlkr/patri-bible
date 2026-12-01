import CoreFoundation
import Foundation

/// One-way decoding boundary. Current state and writers have no legacy collection.
enum NativeRetiredProfileV1 {
    static func kindMatches(_ kind: String, target: NativeStoredPassageTarget) -> Bool {
        switch kind {
        case "book": target.chapter == 1 && target.verse == nil && target.endVerse == nil
        case "chapter": target.verse == nil && target.endVerse == nil
        case "verse": target.verse != nil && target.endVerse == nil
        case "range": target.verse != nil && target.endVerse != nil
        default: false
        }
    }

    static func profile(_ value: Any?) throws -> [String: Any] {
        guard var profile = value as? [String: Any],
              NativeLocalProfileShape.exact(profile, ["highlights", "folders", "saves", "readingPlaces", "legacyBookmarks"]),
              let retired = profile["legacyBookmarks"] as? [[String: Any]], retired.count <= 10_000 else {
            throw NativeLocalProfileError.invalid
        }
        var keys = Set<String>()
        for item in retired {
            guard NativeLocalProfileShape.exact(item, ["kind", "reference"]),
                  NativeLocalProfileShape.reference(item["reference"]),
                  let kind = item["kind"] as? String,
                  let value = item["reference"],
                  let reference = try? JSONDecoder().decode(NativeReaderResume.self, from: JSONSerialization.data(withJSONObject: value)),
                  kindMatches(kind, target: reference.target),
                  keys.insert("\(kind):\(reference.profileKey)").inserted else { throw NativeLocalProfileError.invalid }
        }
        profile.removeValue(forKey: "legacyBookmarks")
        guard NativeLocalProfileShape.profile(profile),
              let decoded = try? JSONDecoder().decode(NativeLocalProfile.self, from: JSONSerialization.data(withJSONObject: profile)),
              decoded.isValid else { throw NativeLocalProfileError.invalid }
        return profile
    }

    static func document(_ root: [String: Any]) throws -> [String: Any] {
        guard NativeLocalProfileShape.exact(root, ["format", "schemaVersion", "reader", "profile"]),
              root["format"] as? String == "patribible-profile", readerJSONInteger(root["schemaVersion"]) == 1 else {
            throw NativeLocalProfileError.invalid
        }
        var result = root
        result["schemaVersion"] = 2
        result["profile"] = try profile(root["profile"])
        guard NativeLocalProfileShape.document(result),
              let decoded = try? JSONDecoder().decode(NativeLocalProfileDocument.self, from: JSONSerialization.data(withJSONObject: result)),
              decoded.isValid else { throw NativeLocalProfileError.invalid }
        return result
    }

    static func reader(_ root: [String: Any]) throws -> [String: Any] {
        let required: Set<String> = ["schemaVersion", "resume", "bookmarks", "presentation"]
        guard Set(root.keys).isSuperset(of: required), Set(root.keys).isSubset(of: required.union(["profile"])),
              readerJSONInteger(root["schemaVersion"]) == 1,
              let bookmarks = root["bookmarks"] as? [[String: Any]], bookmarks.count <= 10_000 else {
            throw NativeLocalProfileError.invalid
        }
        var keys = Set<String>()
        for item in bookmarks {
            guard NativeLocalProfileShape.exact(item, ["kind", "target"]),
                  let kind = item["kind"] as? String, let target = item["target"],
                  NativeLocalProfileShape.reference(["translationID": "retired", "target": target]),
                  let decoded = try? JSONDecoder().decode(NativeStoredPassageTarget.self, from: JSONSerialization.data(withJSONObject: target)),
                  kindMatches(kind, target: decoded),
                  let reference = NativeReaderResume(translationID: "retired", target: decoded),
                  keys.insert("\(kind):\(reference.profileKey)").inserted else { throw NativeLocalProfileError.invalid }
        }
        var result = root
        result["schemaVersion"] = 2
        result.removeValue(forKey: "bookmarks")
        if let stored = root["profile"] { result["profile"] = try profile(stored) }
        return result
    }
}

func readerJSONInteger(_ value: Any?) -> Int? {
    guard let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID(),
          number.doubleValue.isFinite, abs(number.doubleValue) <= 9_007_199_254_740_991,
          number.doubleValue.rounded() == number.doubleValue else { return nil }
    return Int(exactly: number.doubleValue)
}
