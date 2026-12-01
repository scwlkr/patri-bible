import CorpusVerifier
import SwiftUI

struct NativePresentationSettingsView: View {
    let passage: VerifiedPassage?
    @ObservedObject var readerStateModel: NativeReaderStateController
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var showsMoreOptions = false

    private var presentation: Binding<NativeReaderPresentation> {
        Binding(
            get: { readerStateModel.snapshot.presentation },
            set: { readerStateModel.updatePresentation($0) }
        )
    }

    private var appearance: NativeReaderAppearance {
        NativeReaderAppearance(preference: presentation.wrappedValue.appearance)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    VStack(alignment: .leading, spacing: 12) {
                        sectionTitle("Text size")
                        Picker("Text size", selection: presentation.textSize) {
                            Text("Small").tag(NativeReaderPresentation.TextSize.small)
                            Text("Standard").tag(NativeReaderPresentation.TextSize.standard)
                            Text("Large").tag(NativeReaderPresentation.TextSize.large)
                        }
                        .pickerStyle(.segmented)
                        .accessibilityIdentifier("presentation-text-size")
                    }

                    VStack(alignment: .leading, spacing: 12) {
                        sectionTitle("Reading face")
                        Picker("Reading face", selection: presentation.typeTreatment) {
                            Text("Scripture serif").tag(NativeReaderPresentation.TypeTreatment.serif)
                            Text("System").tag(NativeReaderPresentation.TypeTreatment.system)
                        }
                        .pickerStyle(.segmented)
                        .accessibilityIdentifier("presentation-type-treatment")
                    }

                    VStack(alignment: .leading, spacing: 12) {
                        sectionTitle("Appearance")
                        HStack(spacing: 10) {
                            appearanceTile(.paper, title: "Paper", sample: PatriBibleBrand.parchment)
                            appearanceTile(.light, title: "Light", sample: PatriBibleBrand.light)
                            appearanceTile(.dark, title: "Dark", sample: PatriBibleBrand.ink)
                        }
                        .accessibilityIdentifier("presentation-appearance")
                    }

                    DisclosureGroup("Spacing & width", isExpanded: $showsMoreOptions) {
                        VStack(alignment: .leading, spacing: 16) {
                            sectionTitle("Line spacing")
                            Picker("Line spacing", selection: presentation.lineSpacing) {
                                Text("Compact").tag(NativeReaderPresentation.LineSpacing.compact)
                                Text("Standard").tag(NativeReaderPresentation.LineSpacing.standard)
                                Text("Relaxed").tag(NativeReaderPresentation.LineSpacing.relaxed)
                            }
                            .pickerStyle(.segmented)
                            .accessibilityIdentifier("presentation-line-spacing")
                            sectionTitle("Text width")
                            Picker("Text width", selection: presentation.readingMeasure) {
                                Text("Narrow").tag(NativeReaderPresentation.ReadingMeasure.focused)
                                Text("Standard").tag(NativeReaderPresentation.ReadingMeasure.standard)
                                Text("Wide").tag(NativeReaderPresentation.ReadingMeasure.wide)
                            }
                            .pickerStyle(.segmented)
                            .accessibilityIdentifier("presentation-reading-measure")
                        }
                        .padding(.top, 10)
                    }
                    .font(.body.weight(.semibold))
                    .foregroundStyle(appearance.ink)

                    if let code = readerStateModel.storageCode {
                        Text("Changes could not be saved. \(code)")
                            .font(.footnote)
                            .foregroundStyle(.red)
                            .accessibilityLabel("Local Reader State changes could not be saved")
                            .accessibilityValue(code)
                    }
                }
                .frame(maxWidth: 560, alignment: .leading)
                .padding(20)
                .frame(maxWidth: .infinity)
            }
            .accessibilityIdentifier("presentation-controls")
            .safeAreaInset(edge: .top, spacing: 0) { livePreview }
            .background(appearance.background.ignoresSafeArea())
            .tint(appearance.accent)
            .preferredColorScheme(appearance.colorScheme)
            .navigationTitle("View Settings")
            .nativeReaderInlineTitle()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    @ViewBuilder
    private var livePreview: some View {
        if let passage {
            VStack(alignment: .leading, spacing: 8) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        sectionTitle("Live preview")
                        Spacer()
                    }
                    Text("\(passage.reference) · \(passage.translation.name)")
                        .font(.caption)
                        .foregroundStyle(appearance.secondary)
                }
                .padding(.horizontal, 20)
                ScrollView {
                    NativeReaderVerseList(
                        verses: Array(passage.verses.prefix(2)),
                        presentation: presentation.wrappedValue,
                        appearance: appearance,
                        selectedVerseNumbers: [],
                        onSelect: nil
                    )
                    .nativeReadingLayout(presentation.wrappedValue)
                    .padding(.vertical, 8)
                }
                .frame(height: dynamicTypeSize.isAccessibilitySize ? 200 : 130)
                .accessibilityIdentifier("presentation-live-preview")
            }
            .padding(.vertical, 12)
            .background(appearance.background)
            .overlay(alignment: .bottom) { appearance.rule.frame(height: 1) }
        }
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title.uppercased())
            .font(.caption.weight(.semibold))
            .tracking(1.5)
            .foregroundStyle(appearance.secondary)
    }

    private func appearanceTile(
        _ value: NativeReaderPresentation.Appearance,
        title: String,
        sample: Color
    ) -> some View {
        let isSelected = presentation.wrappedValue.appearance == value
        return Button {
            presentation.appearance.wrappedValue = value
        } label: {
            VStack(spacing: 9) {
                RoundedRectangle(cornerRadius: 8)
                    .fill(sample)
                    .frame(height: 66)
                    .overlay(alignment: .leading) {
                        VStack(alignment: .leading, spacing: 6) {
                            ForEach([42.0, 32.0, 38.0], id: \.self) { width in
                                Capsule()
                                    .fill(value == .dark ? PatriBibleBrand.parchment : PatriBibleBrand.ink)
                                    .frame(width: width, height: 3)
                            }
                        }
                        .padding(.leading, 12)
                    }
                    .overlay {
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(isSelected ? appearance.accent : appearance.rule, lineWidth: isSelected ? 2 : 1)
                    }
                Text(title)
                    .font(.subheadline.weight(isSelected ? .semibold : .regular))
                    .foregroundStyle(appearance.ink)
            }
            .frame(maxWidth: .infinity, minHeight: 100)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }

}
