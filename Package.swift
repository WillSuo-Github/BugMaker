// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "BugMaker",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "BugMaker", targets: ["BugMaker"])
    ],
    targets: [
        .executableTarget(name: "BugMaker")
    ]
)
