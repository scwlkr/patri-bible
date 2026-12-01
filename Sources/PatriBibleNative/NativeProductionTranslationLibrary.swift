import Foundation

public enum NativeProductionTranslationLibrary {
    public static let bundledTranslationID = "kjv-1769"

    public static func load(in bundle: Bundle = .main) -> NativeReaderLifecycleComposition {
        guard let root = storageRoot() else {
            return NativeReaderLifecycleComposition(unavailableCode: "DELIVERY_FAILED")
        }

        func scripture(_ file: String) throws -> Data {
            guard let url = bundle.url(forResource: file, withExtension: "json") else {
                throw NativeTranslationLibraryError.deliveryFailed
            }
            return try Data(contentsOf: url)
        }

        do {
            let binding = try scripture("kjv-1769-binding")
            let package = try scripture("kjv-1769-package")
            let release = try NativeApprovedProductionRelease(
                manifest: scripture("release-manifest"),
                approval: scripture("release-approval")
            )
            let library = try NativeTranslationLibrary(
                rootDirectory: root,
                bundled: NativeTranslationBundle(manifest: binding, package: package),
                bundledTranslationID: bundledTranslationID,
                approvedProductionRelease: release,
                downloader: downloader(in: bundle)
            )
            return NativeReaderLifecycleComposition(library: library, bundledTranslationID: bundledTranslationID)
        } catch {
            return NativeReaderLifecycleComposition(unavailableCode: "CORPUS_LIFECYCLE_UNAVAILABLE")
        }
    }

    public static func localDataEraser(
        ifLibraryUnavailable library: NativeTranslationLibrary?,
        in bundle: Bundle = .main
    ) -> NativeTranslationLocalDataEraser? {
        guard library == nil, let root = storageRoot() else { return nil }
        return NativeTranslationLocalDataEraser(rootDirectory: root, downloader: downloader(in: bundle))
    }

    private static func storageRoot() -> URL? {
        let support = try? FileManager.default.url(
            for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true
        )
        return support?.appending(path: "PatriBible/Translations", directoryHint: .isDirectory)
    }

    private static func downloader(in bundle: Bundle) -> BackgroundURLSessionTranslationDownloader {
        BackgroundURLSessionTranslationDownloader(
            identifier: "\(bundle.bundleIdentifier ?? "si.wlkr.patribible.reader").translation-downloads"
        )
    }
}
