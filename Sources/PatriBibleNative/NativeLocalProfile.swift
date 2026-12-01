import Foundation

public struct NativeProfileHighlight: Codable, Equatable, Sendable {
    public enum Color: String, Codable, CaseIterable, Sendable {
        case yellow, green, blue, pink, purple
    }
    public var reference: NativeReaderResume
    public var color: Color
}

public struct NativeProfileFolder: Codable, Equatable, Sendable {
    public var id: String
    public var name: String

    public static let saved = NativeProfileFolder(id: "saved", name: "Saved verses")
}

public struct NativeProfileSave: Codable, Equatable, Sendable {
    public var reference: NativeReaderResume
    public var folderIDs: [String]
}

public struct NativeProfileReadingPlace: Codable, Equatable, Sendable {
    public var slot: Int
    public var reference: NativeReaderResume
}

public struct NativeLocalProfile: Codable, Equatable, Sendable {
    public var highlights: [NativeProfileHighlight]
    public var folders: [NativeProfileFolder]
    public var saves: [NativeProfileSave]
    public var readingPlaces: [NativeProfileReadingPlace]

    public init(
        highlights: [NativeProfileHighlight] = [],
        folders: [NativeProfileFolder] = [.saved],
        saves: [NativeProfileSave] = [],
        readingPlaces: [NativeProfileReadingPlace] = []
    ) {
        self.highlights = highlights
        self.folders = folders
        self.saves = saves
        self.readingPlaces = readingPlaces
    }

    public static let defaults = NativeLocalProfile()

    var referencedEditionIDs: [String] {
        let ids = highlights.map { $0.reference.translationID }
            + saves.map { $0.reference.translationID }
            + readingPlaces.map { $0.reference.translationID }
        return Array(Set(ids)).sorted()
    }

    var isValid: Bool {
        let folderIDs = Set(folders.map(\.id))
        let folderNames = Set(folders.map { Self.normalizedName($0.name) })
        return highlights.count <= 10_000 && saves.count <= 10_000
            && readingPlaces.count <= 3
            && folders.count <= 1_000 && folders.contains(.saved)
            && folderIDs.count == folders.count && folderNames.count == folders.count
            && folders.allSatisfy { folder in
                Self.matches(folder.id, "^[a-zA-Z0-9][a-zA-Z0-9_-]{0,79}$")
                    && !folder.name.isEmpty && folder.name.unicodeScalars.count <= 80
                    && folder.name == folder.name.trimmingCharacters(in: Self.portableWhitespace)
                    && (folder.id == "saved") == (Self.normalizedName(folder.name) == Self.normalizedName("Saved verses"))
            }
            && Set(highlights.map { $0.reference.profileKey }).count == highlights.count
            && highlights.allSatisfy { $0.reference.target.verse != nil && $0.reference.target.endVerse == nil }
            && Set(saves.map { $0.reference.profileKey }).count == saves.count
            && saves.allSatisfy {
                $0.reference.target.verse != nil && !$0.folderIDs.isEmpty
                    && Set($0.folderIDs).count == $0.folderIDs.count
                    && Set($0.folderIDs).isSubset(of: folderIDs)
            }
            && Set(readingPlaces.map(\.slot)).count == readingPlaces.count
            && readingPlaces.allSatisfy { (1...3).contains($0.slot) }

    }

    static func matches(_ value: String, _ pattern: String) -> Bool {
        guard let range = value.range(of: pattern, options: .regularExpression) else { return false }
        return range == value.startIndex..<value.endIndex
    }

    static func normalizedName(_ name: String) -> Data {
        // JavaScript compares lowercase strings by their encoded scalar sequence.
        // Swift String equality also folds canonical Unicode equivalence.
        Data(name.lowercased().utf8)
    }

    static func trimmedFolderName(_ name: String) -> String {
        name.trimmingCharacters(in: portableWhitespace)
    }

    // Matches JavaScript String.trim so web and native accept the same folder names.
    private static let portableWhitespace = CharacterSet(charactersIn:
        "\u{0009}\u{000A}\u{000B}\u{000C}\u{000D}\u{0020}\u{00A0}\u{1680}"
        + "\u{2000}\u{2001}\u{2002}\u{2003}\u{2004}\u{2005}\u{2006}\u{2007}\u{2008}\u{2009}\u{200A}"
        + "\u{2028}\u{2029}\u{202F}\u{205F}\u{3000}\u{FEFF}"
    )

    func merging(_ incoming: Self) throws -> Self {
        guard isValid, incoming.isValid else { throw NativeLocalProfileError.invalid }
        var result = self
        var remapped: [String: String] = [:]
        var folderIDs = Set(folders.map(\.id))
        var namesToIDs = Dictionary(uniqueKeysWithValues: folders.map { (Self.normalizedName($0.name), $0.id) })
        for folder in incoming.folders {
            let name = Self.normalizedName(folder.name)
            if folderIDs.contains(folder.id) {
                remapped[folder.id] = folder.id
            } else if let currentID = namesToIDs[name] {
                remapped[folder.id] = currentID
            } else {
                result.folders.append(folder)
                remapped[folder.id] = folder.id
                folderIDs.insert(folder.id)
                namesToIDs[name] = folder.id
            }
        }
        var highlightKeys = Set(highlights.map { $0.reference.profileKey })
        for highlight in incoming.highlights {
            if highlightKeys.insert(highlight.reference.profileKey).inserted {
                result.highlights.append(highlight)
            }
        }
        var saveIndices = Dictionary(uniqueKeysWithValues: saves.enumerated().map { ($0.element.reference.profileKey, $0.offset) })
        for save in incoming.saves {
            let key = save.reference.profileKey
            let memberships = save.folderIDs.compactMap { remapped[$0] }
            if let index = saveIndices[key] {
                var currentMemberships = Set(result.saves[index].folderIDs)
                for id in memberships {
                    if currentMemberships.insert(id).inserted {
                        result.saves[index].folderIDs.append(id)
                    }
                }
            } else {
                saveIndices[key] = result.saves.count
                result.saves.append(NativeProfileSave(reference: save.reference, folderIDs: Array(Set(memberships)).sorted()))
            }
        }
        for place in incoming.readingPlaces {
            if let current = result.readingPlaces.first(where: { $0.slot == place.slot }) {
                guard current.reference == place.reference else { throw NativeLocalProfileError.placeConflict }
            } else { result.readingPlaces.append(place) }
        }
        guard result.isValid else { throw NativeLocalProfileError.invalid }
        return result
    }

}

extension NativeReaderResume {
    var profileKey: String {
        let target = target
        return [translationID, target.bookID, String(target.chapter),
                target.verse.map(String.init) ?? "", target.endVerse.map(String.init) ?? ""].joined(separator: ":")
    }
}

public enum NativeLocalProfileError: Error, LocalizedError, Equatable {
    case invalid, placeConflict, unsupportedVersion, tooLarge, storageUnavailable, storageCorrupt, stalePreparation

    public var errorDescription: String? {
        switch self {
        case .invalid: "This file has invalid or incomplete profile data. Nothing was imported."
        case .placeConflict: "A reading place uses the same slot with a different reference. Nothing changed. Keep your current backup, then choose Replace to use the imported profile."
        case .unsupportedVersion: "This profile format or version is not supported. Nothing was imported."
        case .tooLarge: "Profile files must be no larger than 2 MiB. Nothing was imported."
        case .storageUnavailable: "Local storage is unavailable. The profile could not be saved."
        case .storageCorrupt: "Existing local data could not be read safely. Profile changes are unavailable; nothing was replaced."
        case .stalePreparation: "Your local data changed. Choose the file again and export a fresh backup before replacing."
        }
    }
}

public struct NativeLocalProfileDocument: Codable, Equatable, Sendable {
    public struct Reader: Codable, Equatable, Sendable {
        public var resume: NativeReaderResume?
        public var presentation: NativeReaderPresentation

        private enum CodingKeys: String, CodingKey { case resume, presentation }

        public func encode(to encoder: Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            if let resume { try container.encode(resume, forKey: .resume) }
            else { try container.encodeNil(forKey: .resume) }
            try container.encode(presentation, forKey: .presentation)
        }
    }

    public var format = "patribible-profile"
    public var schemaVersion = 2
    public var reader: Reader
    public var profile: NativeLocalProfile
    public static let maximumBytes = 2 * 1_024 * 1_024

    public init(state: NativeStoredReaderState, defaultTranslationID: String) throws {
        reader = Reader(resume: state.resume, presentation: state.presentation)
        profile = state.profile ?? .defaults
        guard isValid else { throw NativeLocalProfileError.invalid }
    }

    public static func parse(_ data: Data) throws -> Self {
        guard data.count <= maximumBytes else { throw NativeLocalProfileError.tooLarge }
        guard String(data: data, encoding: .utf8) != nil,
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw NativeLocalProfileError.invalid
        }
        if readerJSONInteger(root["schemaVersion"]) == 1 {
            let projected = try NativeRetiredProfileV1.document(root)
            return try parse(JSONSerialization.data(withJSONObject: projected))
        }
        guard root["format"] as? String == "patribible-profile", root["schemaVersion"] as? Int == 2 else {
            throw NativeLocalProfileError.unsupportedVersion
        }
        guard NativeLocalProfileShape.document(root),
              let document = try? JSONDecoder().decode(Self.self, from: data), document.isValid else {
            throw NativeLocalProfileError.invalid
        }
        return document
    }

    public func encoded() throws -> Data {
        guard isValid else { throw NativeLocalProfileError.invalid }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let data = try encoder.encode(self)
        guard data.count <= Self.maximumBytes else { throw NativeLocalProfileError.tooLarge }
        return data
    }

    var isValid: Bool { format == "patribible-profile" && schemaVersion == 2 && profile.isValid }

    func merging(_ incoming: Self) throws -> Self {
        guard isValid, incoming.isValid else { throw NativeLocalProfileError.invalid }
        var result = self
        result.profile = try profile.merging(incoming.profile)
        return result
    }

    var referencedEditionIDs: [String] {
        var ids = profile.referencedEditionIDs
        if let resume = reader.resume { ids.append(resume.translationID) }
        return Array(Set(ids)).sorted()
    }
}

enum NativeLocalProfileShape {
    static func document(_ root: [String: Any]) -> Bool {
        guard exact(root, ["format", "schemaVersion", "reader", "profile"]),
              let reader = root["reader"] as? [String: Any], exact(reader, ["resume", "presentation"]),
              presentation(reader["presentation"]), profile(root["profile"]) else { return false }
        return reader["resume"] is NSNull || reference(reader["resume"])
    }

    static func profile(_ value: Any?) -> Bool {
        guard let profile = value as? [String: Any],
              exact(profile, ["highlights", "folders", "saves", "readingPlaces"]),
              let highlights = profile["highlights"] as? [[String: Any]], highlights.count <= 10_000,
              let folders = profile["folders"] as? [[String: Any]], folders.count <= 1_000,
              let saves = profile["saves"] as? [[String: Any]], saves.count <= 10_000,
              let places = profile["readingPlaces"] as? [[String: Any]], places.count <= 3 else { return false }
        return highlights.allSatisfy { exact($0, ["reference", "color"]) && reference($0["reference"]) }
            && folders.allSatisfy { exact($0, ["id", "name"]) }
            && saves.allSatisfy { exact($0, ["reference", "folderIDs"]) && reference($0["reference"]) }
            && places.allSatisfy { exact($0, ["slot", "reference"]) && reference($0["reference"]) }
    }

    static func reference(_ value: Any?) -> Bool {
        guard let reference = value as? [String: Any], exact(reference, ["translationID", "target"]),
              let target = reference["target"] as? [String: Any] else { return false }
        return Set(target.keys).isSuperset(of: ["bookID", "chapter"])
            && Set(target.keys).isSubset(of: ["bookID", "chapter", "verse", "endVerse"])
            && !(target["verse"] is NSNull) && !(target["endVerse"] is NSNull)
    }

    static func presentation(_ value: Any?) -> Bool {
        guard let presentation = value as? [String: Any] else { return false }
        return exact(presentation, ["textSize", "typeTreatment", "lineSpacing", "readingMeasure", "appearance"])
    }

    static func exact(_ value: [String: Any], _ keys: Set<String>) -> Bool { Set(value.keys) == keys }
}
