import CorpusVerifier
import SwiftUI

struct PassagePickerView: View {
    let passage: VerifiedPassage
    let onOpen: (PassageTarget) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @State private var bookID: String
    @State private var chapter: Int
    @State private var startVerse: Int
    @State private var endVerse: Int

    init(passage: VerifiedPassage, onOpen: @escaping (PassageTarget) -> Void) {
        self.passage = passage
        self.onOpen = onOpen
        _bookID = State(initialValue: passage.target.bookID)
        _chapter = State(initialValue: passage.target.chapter)
        _startVerse = State(initialValue: passage.target.verse ?? 0)
        _endVerse = State(initialValue: passage.target.endVerse ?? 0)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Book", selection: $bookID) {
                        ForEach(passage.navigation.testaments, id: \.id) { testament in
                            Section(testament.name) {
                                ForEach(testament.books, id: \.id) { book in
                                    Text(book.name).tag(book.id)
                                }
                            }
                        }
                    }
                    .accessibilityIdentifier("book-picker")
                }

                Section {
                    NativeChapterGrid(
                        chapters: selectedBook.chapters.map(\.number),
                        selection: $chapter,
                        appearance: appearance
                    )
                }

                Section {
                    Picker("Start at", selection: $startVerse) {
                        Text("Whole chapter").tag(0)
                        ForEach(selectedChapter.verses, id: \.self) { verse in
                            Text("Verse \(verse)").tag(verse)
                        }
                    }
                    .accessibilityIdentifier("verse-picker")

                    if startVerse > 0 {
                        Picker("End at", selection: $endVerse) {
                            Text("Single verse").tag(0)
                            ForEach(
                                selectedChapter.verses.filter { $0 >= startVerse },
                                id: \.self
                            ) { verse in
                                Text("Verse \(verse)").tag(verse)
                            }
                        }
                        .accessibilityIdentifier("end-verse-picker")
                    }
                }
            }
            .contentMargins(.horizontal, NativeCompactStyle.pickerInset, for: .scrollContent)
            .scrollContentBackground(.hidden)
            .background(appearance.background)
            .tint(appearance.accent)
            .navigationTitle("Choose Passage")
            .nativeReaderInlineTitle()
            .onChange(of: bookID) { _, _ in
                chapter = selectedBook.chapters.first!.number
                startVerse = 0
                endVerse = 0
            }
            .onChange(of: chapter) { _, _ in
                startVerse = 0
                endVerse = 0
            }
            .onChange(of: startVerse) { _, _ in endVerse = 0 }
            .safeAreaInset(edge: .bottom) {
                HStack(spacing: 12) {
                    if startVerse > 0 {
                        Button {
                            startVerse = 0
                            endVerse = 0
                        } label: {
                            Text("Clear verses")
                                .frame(minHeight: 44)
                        }
                        .buttonStyle(.bordered)
                        .tint(appearance.accent)
                        .accessibilityHint("Keeps the selected book and chapter and clears the verse selection")
                        .accessibilityIdentifier("clear-passage-verses")
                    }
                    Button {
                        onOpen(PassageTarget(
                            bookID: bookID,
                            chapter: chapter,
                            verse: startVerse == 0 ? nil : startVerse,
                            endVerse: endVerse == 0 ? nil : endVerse
                        ))
                        dismiss()
                    } label: {
                        Text("Read \(selectedBook.name) \(chapter)")
                            .font(.headline)
                            .frame(maxWidth: .infinity, minHeight: 50)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(appearance.accent)
                    .accessibilityIdentifier("open-passage")
                }
                .padding(.horizontal, NativeCompactStyle.pickerInset)
                .padding(.vertical, 10)
                .background(appearance.background)
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }

    private var appearance: NativeReaderAppearance {
        NativeReaderAppearance(preference: colorScheme == .dark ? .dark : .paper)
    }

    private var selectedBook: ScriptureBookNavigation {
        passage.navigation.testaments.flatMap(\.books)
            .first { $0.id == bookID } ?? passage.navigation.currentBook
    }

    private var selectedChapter: ScriptureChapterNavigation {
        selectedBook.chapters.first { $0.number == chapter } ?? selectedBook.chapters[0]
    }
}
