// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Lectern",
    platforms: [.macOS(.v15)],
    products: [
        .executable(name: "Lectern", targets: ["LecternApp"]),
    ],
    dependencies: [
        .package(url: "https://github.com/groue/GRDB.swift.git", from: "7.0.0"),
    ],
    targets: [
        .target(name: "LecternCore"),
        .target(name: "LecternLeccap", dependencies: ["LecternCore"]),
        .target(name: "LecternPlayer", dependencies: ["LecternCore"]),
        .target(
            name: "LecternTranscripts",
            dependencies: ["LecternCore"],
            resources: [.process("Resources/en-zipf.tsv")]
        ),
        .target(name: "LecternSlides", dependencies: ["LecternCore"]),
        .target(
            name: "LecternLibrary",
            dependencies: ["LecternCore", .product(name: "GRDB", package: "GRDB.swift")]
        ),
        .target(name: "LecternWorker", dependencies: ["LecternCore", "LecternLibrary"]),
        .target(name: "LecternQuiz", dependencies: ["LecternCore"]),
        .executableTarget(
            name: "LecternApp",
            dependencies: [
                "LecternCore", "LecternLeccap", "LecternPlayer", "LecternTranscripts",
                "LecternSlides", "LecternLibrary", "LecternWorker", "LecternQuiz",
            ]
        ),
        .testTarget(name: "LecternCoreTests", dependencies: ["LecternCore"]),
        .testTarget(name: "LecternLeccapTests", dependencies: ["LecternLeccap"]),
        .testTarget(name: "LecternTranscriptsTests", dependencies: ["LecternTranscripts"]),
        .testTarget(name: "LecternSlidesTests", dependencies: ["LecternSlides"]),
        .testTarget(name: "LecternLibraryTests", dependencies: ["LecternLibrary"]),
        .testTarget(name: "LecternWorkerTests", dependencies: ["LecternWorker"]),
        .testTarget(name: "LecternQuizTests", dependencies: ["LecternQuiz", "LecternCore"]),
        .testTarget(
            name: "LecternAppTests",
            dependencies: ["LecternApp", "LecternCore", "LecternLeccap", "LecternLibrary", "LecternSlides", "LecternWorker"]
        ),
    ]
)
