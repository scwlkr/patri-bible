import SwiftUI

enum NativeSavedFolderStyle {
    static let rowGap: CGFloat = 12
    static let labelGap: CGFloat = 4
    static var referenceFont: Font { PatriBibleBrand.displayFont(size: 18, relativeTo: .body) }
}

extension View {
    func nativeProfileListAppearance(_ appearance: NativeReaderAppearance) -> some View {
        scrollContentBackground(.hidden)
            .background(appearance.background.ignoresSafeArea())
            .foregroundStyle(appearance.ink)
            .tint(appearance.accent)
            .preferredColorScheme(appearance.colorScheme)
    }
}

struct NativeFolderEditorRequest: Identifiable {
    let folder: NativeProfileFolder?
    var id: String { folder?.id ?? "new-folder" }
}

struct NativeFolderNameEditor: View {
    @Environment(\.dismiss) private var dismiss
    let request: NativeFolderEditorRequest
    let appearance: NativeReaderAppearance
    let onSave: (String) throws -> Void
    @State private var name: String
    @State private var errorMessage: String?

    init(request: NativeFolderEditorRequest, appearance: NativeReaderAppearance,
         onSave: @escaping (String) throws -> Void) {
        self.request = request
        self.appearance = appearance
        self.onSave = onSave
        _name = State(initialValue: request.folder?.name ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Folder name") {
                    TextField("Folder name", text: $name)
                        .accessibilityIdentifier("saved-folder-name")
                        .onSubmit(save)
                }
                if let errorMessage { Section { Text(errorMessage).accessibilityIdentifier("saved-folder-name-error") } }
            }
            .nativeProfileListAppearance(appearance)
            .navigationTitle(request.folder == nil ? "New folder" : "Rename folder")
            .nativeReaderInlineTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save).accessibilityIdentifier("save-folder-name")
                }
            }
        }
    }

    private func save() {
        do { try onSave(name); dismiss() }
        catch { errorMessage = error.localizedDescription }
    }
}

struct NativeSavedPassageLabel: View {
    let reference: NativeReaderResume
    let availableEditionIDs: Set<String>
    let appearance: NativeReaderAppearance

    var body: some View {
        VStack(alignment: .leading, spacing: NativeSavedFolderStyle.labelGap) {
            Text(reference.profileReferenceLabel).font(NativeSavedFolderStyle.referenceFont)
            Text(reference.translationID).font(.caption).foregroundStyle(appearance.secondary)
            if !availableEditionIDs.contains(reference.translationID) {
                Text("Exact edition unavailable; saved passage kept.")
                    .font(.footnote)
                    .foregroundStyle(appearance.secondary)
            }
        }
        .foregroundStyle(appearance.ink)
    }
}

struct NativeSavedMembershipRows: View {
    let profile: NativeLocalProfile
    let references: [NativeReaderResume]
    let appearance: NativeReaderAppearance
    let onChange: (String, Bool) -> Void

    private var memberships: [String: Set<String>] {
        Dictionary(uniqueKeysWithValues: profile.saves.map { ($0.reference.profileKey, Set($0.folderIDs)) })
    }

    var body: some View {
        let current = memberships
        ForEach(profile.folders, id: \.id) { folder in
            let count = references.filter { current[$0.profileKey]?.contains(folder.id) == true }.count
            let all = !references.isEmpty && count == references.count
            let value = all ? "Selected" : count == 0 ? "Not selected" : "Mixed, \(count) of \(references.count) selected"
            Button { onChange(folder.id, !all) } label: {
                HStack(spacing: NativeSavedFolderStyle.rowGap) {
                    Image(systemName: all ? "checkmark.square.fill" : count == 0 ? "square" : "minus.square.fill")
                        .foregroundStyle(appearance.accent)
                        .accessibilityHidden(true)
                    Text(folder.name).foregroundStyle(appearance.ink)
                    Spacer()
                    Text(all ? "Selected" : count == 0 ? "" : "Mixed")
                        .font(.caption)
                        .foregroundStyle(appearance.secondary)
                }
                .frame(minHeight: NativeCompactStyle.touchTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(folder.name)
            .accessibilityValue(value)
            .accessibilityAddTraits(all ? .isSelected : [])
            .accessibilityHint(all ? "Removes the selected passages from this folder only"
                                  : "Saves every selected passage to this folder")
            .accessibilityIdentifier("save-folder-membership-\(folder.id)")
        }
    }
}
