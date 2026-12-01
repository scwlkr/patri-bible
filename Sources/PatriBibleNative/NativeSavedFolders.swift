import Foundation

enum NativeSavedFolderError: Error, LocalizedError, Equatable {
    case invalidName, duplicateName, protectedFolder, folderUnavailable, invalidSelection, profileLimit, resetInProgress

    var errorDescription: String? {
        switch self {
        case .invalidName: "Enter a folder name of 1 to 80 characters. Spaces at the beginning and end are removed. Nothing was changed."
        case .duplicateName: "A folder with that name already exists. Choose another name. Nothing was changed."
        case .protectedFolder: "Saved verses is the default folder. It cannot be renamed or deleted."
        case .folderUnavailable: "This folder is unavailable. Nothing was changed."
        case .invalidSelection: "Choose one or more verses to save. Nothing was changed."
        case .profileLimit: "This change would exceed the local profile limit. Remove some saved passages or folders before adding more. Nothing was changed."
        case .resetInProgress: "Local data is being erased. Wait until it finishes before changing saved folders."
        }
    }
}

extension NativeLocalProfile {
    func addingSavedFolder(id: String, name: String) throws -> Self {
        guard isValid, NativeLocalProfile.matches(id, "^[a-zA-Z0-9][a-zA-Z0-9_-]{0,79}$"),
              !folders.contains(where: { $0.id == id }) else { throw NativeSavedFolderError.folderUnavailable }
        let name = try validSavedFolderName(name)
        var result = self
        result.folders.append(NativeProfileFolder(id: id, name: name))
        guard result.isValid else { throw NativeSavedFolderError.profileLimit }
        return result
    }

    func renamingSavedFolder(id: String, name: String) throws -> Self {
        guard id != NativeProfileFolder.saved.id else { throw NativeSavedFolderError.protectedFolder }
        guard isValid, let index = folders.firstIndex(where: { $0.id == id }) else {
            throw NativeSavedFolderError.folderUnavailable
        }
        let name = try validSavedFolderName(name, excludingID: id)
        var result = self
        result.folders[index].name = name
        return result
    }

    func deletingSavedFolder(id: String) throws -> Self {
        guard id != NativeProfileFolder.saved.id else { throw NativeSavedFolderError.protectedFolder }
        guard isValid, folders.contains(where: { $0.id == id }) else { throw NativeSavedFolderError.folderUnavailable }
        var result = self
        result.folders.removeAll { $0.id == id }
        for index in result.saves.indices where result.saves[index].folderIDs.contains(id) {
            result.saves[index].folderIDs.removeAll { $0 == id }
            if result.saves[index].folderIDs.isEmpty { result.saves[index].folderIDs = [NativeProfileFolder.saved.id] }
        }
        return result
    }

    func settingSaveMembership(
        references: [NativeReaderResume], folderID: String, included: Bool
    ) throws -> Self {
        guard isValid, folders.contains(where: { $0.id == folderID }) else { throw NativeSavedFolderError.folderUnavailable }
        guard !references.isEmpty, references.allSatisfy({ $0.target.verse != nil }) else {
            throw NativeSavedFolderError.invalidSelection
        }
        var result = self
        if included {
            var indices = Dictionary(uniqueKeysWithValues: saves.enumerated().map { ($0.element.reference.profileKey, $0.offset) })
            for reference in references {
                if let index = indices[reference.profileKey] {
                    if !result.saves[index].folderIDs.contains(folderID) { result.saves[index].folderIDs.append(folderID) }
                } else {
                    indices[reference.profileKey] = result.saves.count
                    result.saves.append(NativeProfileSave(reference: reference, folderIDs: [folderID]))
                }
            }
        } else {
            let keys = Set(references.map(\.profileKey))
            result.saves = result.saves.compactMap { save in
                guard keys.contains(save.reference.profileKey) else { return save }
                let remaining = save.folderIDs.filter { $0 != folderID }
                return remaining.isEmpty ? nil : NativeProfileSave(reference: save.reference, folderIDs: remaining)
            }
        }
        guard result.isValid else { throw NativeSavedFolderError.profileLimit }
        return result
    }

    private func validSavedFolderName(_ rawName: String, excludingID: String? = nil) throws -> String {
        let name = Self.trimmedFolderName(rawName)
        guard !name.isEmpty, name.unicodeScalars.count <= 80 else { throw NativeSavedFolderError.invalidName }
        let key = Self.normalizedName(name)
        guard !folders.contains(where: { $0.id != excludingID && Self.normalizedName($0.name) == key }) else {
            throw NativeSavedFolderError.duplicateName
        }
        return name
    }
}

extension NativeReaderResume {
    var profileReferenceLabel: String {
        let verses = target.endVerse.map { "\(target.verse ?? 1)–\($0)" } ?? target.verse.map(String.init)
        return "\(target.bookID) \(target.chapter)" + (verses.map { ":\($0)" } ?? "")
    }
}
