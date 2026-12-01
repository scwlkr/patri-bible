import CorpusVerifier
import SwiftUI

@MainActor
final class NativeLocalExactController: ObservableObject {
    typealias Search = @MainActor (String, ScriptureSearchScope) async throws -> [ScriptureSearchHit]
    @Published private(set) var results: [ScriptureSearchHit] = []
    @Published private(set) var hasSubmitted = false
    @Published private(set) var isLoading = false
    @Published private(set) var errorMessage: String?
    private var task: Task<Void, Never>?
    private var generation = 0

    func reset() {
        task?.cancel(); generation &+= 1
        results = []; hasSubmitted = false; isLoading = false; errorMessage = nil
    }

    func submit(query: String, scope: ScriptureSearchScope, search: @escaping Search) {
        reset()
        let current = generation
        hasSubmitted = true; isLoading = true
        task = Task {
            do {
                guard !query.isEmpty, query.unicodeScalars.count <= 400 else { throw NativeExactSearchError.invalidQuery }
                let found = try await search(query, scope)
                guard !Task.isCancelled, generation == current else { return }
                results = found
            } catch {
                guard !Task.isCancelled, generation == current else { return }
                errorMessage = "Exact is unavailable for this edition. Reading remains independent."
            }
            isLoading = false
        }
    }
}

struct NativeLocalExactResults: View {
    @ObservedObject var controller: NativeLocalExactController
    let onOpen: (PassageTarget) -> Void

    var body: some View {
        if controller.hasSubmitted {
            Section("Exact results") {
                if controller.isLoading { ProgressView("Finding exact matches") }
                if let error = controller.errorMessage { Text(error).foregroundStyle(.secondary) }
                else if !controller.isLoading && controller.results.isEmpty { Text("No exact matches found.") }
                ForEach(Array(controller.results.enumerated()), id: \.offset) { _, hit in
                    Button { onOpen(hit.target) } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(hit.reference).font(PatriBibleBrand.displayFont(size: 20, relativeTo: .headline))
                            Text(hit.excerpt).font(PatriBibleBrand.displayFont(size: 18, relativeTo: .body))
                        }.frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("local-exact-result-\(hit.target.bookID)/\(hit.target.chapter)/\(hit.target.verse ?? 1)")
                }
            }
        }
    }
}

private enum NativeExactSearchError: Error { case invalidQuery }
