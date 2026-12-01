import PatriBibleNative
import SwiftUI

@main
struct PatriBibleApp: App {
    private let lifecycle: NativeReaderLifecycleComposition
    private let readerState: NativeReaderStateController

    init() {
        lifecycle = NativeProductionTranslationLibrary.load()
        if let store = try? NativeReaderStateStore.live() {
            readerState = NativeReaderStateController(store: store)
        } else {
            readerState = NativeReaderStateController(store: nil, storageFailureCode: "READER_STATE_UNAVAILABLE")
        }
    }

    var body: some Scene {
        WindowGroup {
            NativeReaderRootView(
                lifecycleComposition: lifecycle,
                readerStateController: readerState,
                translationStorageEraser: NativeProductionTranslationLibrary.localDataEraser(ifLibraryUnavailable: lifecycle.library),
                reloadTranslationLibrary: { NativeProductionTranslationLibrary.load().library }
            )
        }
    }
}
