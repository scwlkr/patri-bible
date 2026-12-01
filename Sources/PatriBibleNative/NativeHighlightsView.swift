import SwiftUI

struct NativeHighlightsView: View {
    @ObservedObject var readerStateModel: NativeReaderStateController
    let availableEditionIDs: Set<String>
    let onOpenReference: (NativeReaderResume) async -> String?
    @State private var openingID: String?
    @State private var errorMessage: String?

    private var appearance: NativeReaderAppearance {
        NativeReaderAppearance(preference: readerStateModel.snapshot.presentation.appearance)
    }

    private var groups: [NativeHighlightGroup] {
        NativeHighlightGroup.make(from: readerStateModel.snapshot.profile?.highlights ?? [])
    }

    var body: some View {
        List {
            if groups.isEmpty {
                Text("No highlights yet.")
                    .accessibilityIdentifier("highlights-empty")
            }
            ForEach(NativeProfileHighlight.Color.allCases, id: \.rawValue) { color in
                let matching = groups.filter { $0.color == color }
                if !matching.isEmpty {
                    Section(color.name) {
                        ForEach(matching) { group in
                            Button {
                                openingID = group.id
                                errorMessage = nil
                                Task {
                                    errorMessage = await onOpenReference(group.reference)
                                    openingID = nil
                                }
                            } label: {
                                HStack(spacing: NativeHighlightStyle.sectionGap) {
                                    Image(systemName: "highlighter")
                                        .frame(width: NativeHighlightStyle.iconSize, height: NativeHighlightStyle.iconSize)
                                        .background(color.background(appearance: appearance), in: RoundedRectangle(cornerRadius: NativeHighlightStyle.cornerRadius))
                                        .accessibilityHidden(true)
                                    VStack(alignment: .leading, spacing: NativeHighlightStyle.gap / 2) {
                                        Text(group.label).font(NativeHighlightStyle.referenceFont)
                                        Text(group.reference.translationID).font(.caption)
                                        if !availableEditionIDs.contains(group.reference.translationID) {
                                            Text("Exact edition unavailable; highlight kept.").font(.footnote)
                                        }
                                    }
                                    Spacer()
                                    if openingID == group.id { ProgressView().accessibilityLabel("Opening highlight") }
                                    else { Image(systemName: "chevron.right").font(.caption) }
                                }
                                .foregroundStyle(appearance.ink)
                                .frame(minHeight: NativeCompactStyle.touchTarget)
                            }
                            .disabled(openingID != nil)
                            .accessibilityLabel("\(color.name) highlight, \(group.label), \(group.reference.translationID)")
                            .accessibilityValue(availableEditionIDs.contains(group.reference.translationID)
                                                ? "Exact edition available" : "Exact edition unavailable; highlight kept")
                            .accessibilityHint("Opens the original verse or range in its exact edition")
                            .accessibilityIdentifier("highlight-group-\(group.id)")
                        }
                    }
                }
            }
            if let errorMessage {
                Section { Text(errorMessage).accessibilityIdentifier("highlight-open-error") }
            }
        }
        .scrollContentBackground(.hidden)
        .background(appearance.background.ignoresSafeArea())
        .foregroundStyle(appearance.ink)
        .tint(appearance.accent)
        .preferredColorScheme(appearance.colorScheme)
        .navigationTitle("Highlights by color")
        .nativeReaderInlineTitle()
    }
}
