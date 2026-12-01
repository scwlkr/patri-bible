// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "PatriBibleCorpus",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [.library(name: "PatriBibleNative", targets: ["PatriBibleNative"])],
    targets: [
        .target(name: "CorpusVerifier", resources: [.copy("Resources/bible-library.json")]),
        .target(name: "PatriBibleNative", dependencies: ["CorpusVerifier"]),
    ]
)
