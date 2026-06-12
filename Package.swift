// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "NotepadAir",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(
            name: "NotepadAir",
            path: "Sources/NotepadAir"
        )
    ],
    // Swift 5 language mode — AppKit main-actor usage gains nothing from
    // Swift 6 strict concurrency, and a 5.9 tools-version keeps older
    // toolchains (Xcode 15+ CLT) able to build.
    swiftLanguageVersions: [.v5]
)
