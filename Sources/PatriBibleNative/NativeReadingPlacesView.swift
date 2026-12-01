import CorpusVerifier
import SwiftUI

struct NativeReadingPlaceBar: View {
    let passage: VerifiedPassage
    @ObservedObject var readerStateModel: NativeReaderStateController
    @ObservedObject var drag: NativeReadingPlaceDragController
    let onOpenReference: (NativeReaderResume) async -> String?
    @State private var opening = false
    @State private var errorMessage: String?

    private var appearance: NativeReaderAppearance {
        NativeReaderAppearance(preference: readerStateModel.snapshot.presentation.appearance)
    }
    private var current: NativeReaderResume {
        NativeReaderResume(translationID: passage.translation.id,
            target: NativeStoredPassageTarget(bookID: passage.target.bookID, chapter: passage.target.chapter)!)!
    }

    var body: some View {
        VStack(alignment: .leading, spacing: NativeCompactStyle.gap) {
            HStack(spacing: NativeHighlightStyle.gap) {
                ForEach(NativeReadingPlaceSlot.allCases) { slot in
                    let reference = readerStateModel.snapshot.profile?.readingPlaces.first { $0.slot == slot.rawValue }?.reference
                    NativeReadingPlaceControl(slot: slot, reference: reference,
                        current: current, savedLabel: reference.map(label) ?? "Empty",
                        currentLabel: label(current), appearance: appearance, disabled: opening,
                        onTap: { tap(slot: slot, reference: reference) },
                        prepare: { preparedActions(slot: slot, reference: reference) },
                        onBeginDrag: { beginDrag(slot: slot, reference: reference) },
                        onActivateDrag: { reading in drag.activate(reading) },
                        onEndDrag: { drag.end(id: $0, accepted: $1) })
                    .frame(width: NativeReadingPlaceStyle.width, height: NativeCompactStyle.touchTarget)
                }
                Spacer(minLength: 0)
            }
            if opening { ProgressView("Verifying reading place") }
            if let undo = readerStateModel.readingPlaceUndo {
                HStack {
                    Text(undo.message).font(.footnote).accessibilityIdentifier("reading-place-status")
                    Button { mutate { try readerStateModel.undoReadingPlace(); return true } } label: {
                        Text("Undo").frame(minWidth: NativeCompactStyle.touchTarget, minHeight: NativeCompactStyle.touchTarget)
                            .contentShape(Rectangle())
                    }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("reading-place-undo")
                }
            }
            if let errorMessage {
                Text(errorMessage).font(.footnote).accessibilityIdentifier("reading-place-error")
            }
        }
        .padding(.horizontal, NativeCompactStyle.readerInset)
        .foregroundStyle(appearance.ink)
        .task(id: readerStateModel.readingPlaceUndo?.id) {
            guard let id = readerStateModel.readingPlaceUndo?.id else { return }
            try? await Task.sleep(for: .seconds(NativeReadingPlaceStyle.undoSeconds))
            if !Task.isCancelled { readerStateModel.discardReadingPlaceUndo(id: id) }
        }
        .onChange(of: drag.completedChange?.id) { _, _ in
            guard let completed = drag.takeCompleted() else { return }
            mutate { try readerStateModel.changeReadingPlace(completed.change) }
        }
    }

    private func label(_ reference: NativeReaderResume) -> String {
        let book = passage.navigation.testaments.flatMap(\.books).first { $0.id == reference.target.bookID }?.name
        return reference.readingPlaceLabel(bookName: book)
    }

    private func intent(slot: NativeReadingPlaceSlot, reference: NativeReaderResume?, after: NativeReaderResume?) -> NativeReadingPlaceChange? {
        guard let source = readerStateModel.readingPlaceMutationSource else { return nil }
        return NativeReadingPlaceChange(slot: slot.rawValue, before: reference, after: after, source: source)
    }

    private func preparedActions(slot: NativeReadingPlaceSlot, reference: NativeReaderResume?) -> NativeReadingPlaceActions? {
        guard let reference, let move = intent(slot: slot, reference: reference, after: current),
              let remove = intent(slot: slot, reference: reference, after: nil) else { return nil }
        return NativeReadingPlaceActions(context: drag, open: { open(reference) },
            move: { mutate { try readerStateModel.changeReadingPlace(move) } },
            remove: { mutate { try readerStateModel.changeReadingPlace(remove) } })
    }

    private func beginDrag(slot: NativeReadingPlaceSlot, reference: NativeReaderResume?) -> NativeReadingPlaceDragController.Item? {
        guard let reference, let change = intent(slot: slot, reference: reference, after: current) else { return nil }
        return drag.prepare(change: change, destination: label(current))
    }

    private func tap(slot: NativeReadingPlaceSlot, reference: NativeReaderResume?) {
        if let reference { if !reference.hasSameChapter(as: current) { open(reference) }; return }
        guard let change = intent(slot: slot, reference: nil, after: current) else {
            errorMessage = "This bookmark could not be saved. Your previous places are kept."; return
        }
        mutate { try readerStateModel.changeReadingPlace(change) }
    }

    private func mutate(_ operation: () throws -> Bool) {
        errorMessage = nil
        do { if try operation() { NativeReadingPlaceFeedback.changed() } }
        catch { errorMessage = error.localizedDescription }
    }

    private func open(_ reference: NativeReaderResume) {
        guard !opening, !reference.hasSameChapter(as: current) else { return }
        drag.cancel(); opening = true; errorMessage = nil
        Task { errorMessage = await onOpenReference(reference); opening = false }
    }
}

enum NativeReadingPlaceStyle {
    static let width: CGFloat = 56
    static let badgeSize: CGFloat = 9
    // Fixed bookmark identities stay legible inside the compact 44-point
    // control. Full chapter names and actions retain unrestricted scaling.
    static let numberPointSize: CGFloat = 14
    static let maximumNumberPointSize: CGFloat = 18
    static let symbolPointSize: CGFloat = 16
    static let maximumSymbolPointSize: CGFloat = 20
    static let undoSeconds: Double = 12
}

@MainActor struct NativeReadingPlaceActions {
    let isCurrent: () -> Bool
    let open: () -> Void
    let move: () -> Void
    let remove: () -> Void

    init(context: NativeReadingPlaceDragController, open: @escaping () -> Void,
         move: @escaping () -> Void, remove: @escaping () -> Void) {
        let generation = context.generation
        self.isCurrent = { context.generation == generation }
        self.open = { if context.generation == generation { open() } }
        self.move = { if context.generation == generation { move() } }
        self.remove = { if context.generation == generation { remove() } }
    }
}
