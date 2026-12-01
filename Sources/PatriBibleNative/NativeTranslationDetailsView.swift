import CorpusVerifier
import SwiftUI

struct TranslationDetailsView: View {
    let installed: InstalledNativeTranslation
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                detail("Translation", installed.translation.name)
                detail("Edition", installed.translation.edition)
                detail("Rights", installed.translation.requiredNotice)
                if installed.translation.id == "dra-1899" {
                    detail("Numbering", "Douay–Rheims chapter and verse numbering; Psalms may differ from other editions.")
                }
            }
            .navigationTitle("Translation Details")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .patriBibleBrandChrome()
    }

    private func detail(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.body)
                .textSelection(.enabled)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(label)
        .accessibilityValue(value)
    }
}
