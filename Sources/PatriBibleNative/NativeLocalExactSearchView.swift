import CorpusVerifier
import SwiftUI

@MainActor
struct NativeLocalExactSearchView: View {
    let passage: VerifiedPassage
    let appearance: NativeReaderAppearance
    let onSearch: NativeLocalExactController.Search
    let onOpen: (ScriptureSearchHit) async -> String?
    @Environment(\.dismiss) private var dismiss
    @StateObject private var controller = NativeLocalExactController()
    @State private var query = ""
    @State private var selectedScope = "all"
    @State private var visibleCount = 50
    @State private var opening = false
    @State private var openError: String?
    @FocusState private var queryIsFocused: Bool

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("Exact in \(passage.translation.name)")
                        .font(.subheadline)
                        .foregroundStyle(appearance.secondary)
                        .accessibilityLabel("Current edition")
                        .accessibilityValue("\(passage.translation.name), \(passage.translation.edition), \(passage.translation.id)")
                        .accessibilityIdentifier("local-exact-edition")
                    TextField("Words or quoted phrase", text: $query)
                        .font(PatriBibleBrand.controlFont())
                        .autocorrectionDisabled()
                        .focused($queryIsFocused)
                        .accessibilityLabel("Exact search terms")
                        .accessibilityIdentifier("local-exact-query")
                        .disabled(opening)
                        .onSubmit(submit)
                    Picker("Search in", selection: $selectedScope) {
                        Text("All Scripture").tag("all")
                        ForEach(passage.navigation.testaments, id: \.id) { testament in
                            Section(testament.name) {
                                Text(testament.name).tag("testament:\(testament.id)")
                                ForEach(testament.books, id: \.id) { book in
                                    Text(book.name).tag("book:\(book.id)")
                                }
                            }
                        }
                    }
                    .pickerStyle(.menu)
                    .accessibilityHint("Search the current edition's whole canon, one Testament, or one of its books")
                    .accessibilityIdentifier("local-exact-scope")
                    .disabled(opening)
                    Button(action: submit) {
                        Label("Search", systemImage: "magnifyingglass")
                            .frame(maxWidth: .infinity, minHeight: NativeCompactStyle.touchTarget)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || controller.isLoading || opening)
                    .accessibilityIdentifier("local-exact-submit")
                    if controller.isLoading {
                        Button("Cancel search") { controller.reset() }
                            .frame(minHeight: NativeCompactStyle.touchTarget)
                            .accessibilityIdentifier("local-exact-cancel")
                    }
                }
                results
            }
            .scrollContentBackground(.hidden)
            .nativeReaderNavigationSurface(appearance: appearance)
            .foregroundStyle(appearance.ink)
            .tint(appearance.accent)
            .preferredColorScheme(appearance.colorScheme)
            .navigationTitle("Exact")
            .nativeReaderInlineTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { clear(); dismiss() }.accessibilityLabel("Close Exact search")
                }
            }
        }
        .onChange(of: query) { _, _ in resetResults() }
        .onChange(of: selectedScope) { _, _ in resetResults() }
        .onDisappear(perform: clear)
    }

    @ViewBuilder
    private var results: some View {
        if controller.hasSubmitted {
            Section("Exact results") {
                if controller.isLoading { ProgressView("Searching…") }
                if let error = controller.errorMessage { Text(error).accessibilityIdentifier("local-exact-error") }
                else if !controller.isLoading {
                    if controller.results.isEmpty { Text("No matching verses in this scope. Try different words or a wider scope.") }
                    else {
                        Text("\(min(visibleCount, controller.results.count)) of \(controller.results.count) matching verses")
                            .font(.caption).foregroundStyle(appearance.secondary)
                        ForEach(Array(controller.results.prefix(visibleCount)), id: \.reference) { hit in
                            NativeLocalExactResultRow(hit: hit, translationID: passage.translation.id,
                                                      translationName: passage.translation.name,
                                                      appearance: appearance, onOpen: { open(hit) })
                                .disabled(opening)
                        }
                        if visibleCount < controller.results.count {
                            Button("More matching verses") { visibleCount += 50 }
                                .accessibilityIdentifier("local-exact-more")
                        }
                    }
                }
                if opening { ProgressView("Opening passage…") }
                if let openError { Text(openError).accessibilityIdentifier("local-exact-open-error") }
            }
        }
    }

    private var scope: ScriptureSearchScope {
        if selectedScope == "testament:old" { return .testament(.old) }
        if selectedScope == "testament:new" { return .testament(.new) }
        if selectedScope.hasPrefix("book:") { return .book(String(selectedScope.dropFirst(5))) }
        return .all
    }

    private func submit() {
        queryIsFocused = false
        openError = nil
        visibleCount = 50
        controller.submit(query: query.trimmingCharacters(in: .whitespacesAndNewlines), scope: scope, search: onSearch)
    }

    private func open(_ hit: ScriptureSearchHit) {
        opening = true
        openError = nil
        Task {
            openError = await onOpen(hit)
            opening = false
            if openError == nil { clear(); dismiss() }
        }
    }

    private func resetResults() { controller.reset(); visibleCount = 50; openError = nil }
    private func clear() { controller.reset(); query = ""; selectedScope = "all"; openError = nil }
}

private struct NativeLocalExactResultRow: View {
    let hit: ScriptureSearchHit
    let translationID: String
    let translationName: String
    let appearance: NativeReaderAppearance
    let onOpen: () -> Void

    private var coordinate: String { "\(hit.target.bookID):\(hit.target.chapter):\(hit.target.verse ?? 0)" }

    var body: some View {
        VStack(alignment: .leading, spacing: NativeCompactStyle.gap) {
            Button(action: onOpen) {
                HStack {
                    Text(hit.reference).font(PatriBibleBrand.displayFont(size: 20, relativeTo: .headline))
                    Spacer()
                    Image(systemName: "chevron.right").font(.caption).accessibilityHidden(true)
                }
                .frame(maxWidth: .infinity, minHeight: NativeCompactStyle.touchTarget, alignment: .leading)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Open \(hit.reference), \(translationName)")
            .accessibilityHint("Opens the verified original passage in this exact edition")
            .accessibilityIdentifier("local-exact-result-\(translationID)|\(coordinate)")
            Text(hit.text).font(PatriBibleBrand.displayFont(size: 18, relativeTo: .body))
                .textSelection(.enabled)
                .accessibilityIdentifier("local-exact-text-\(coordinate)")
        }
        .foregroundStyle(appearance.ink)
    }
}
