// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Stund",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "Stund", targets: ["Stund"]),
        .library(name: "StundKit", targets: ["StundKit"]),
    ],
    targets: [
        // Data, klocka, rapportmotor och Harvest-import – utan gränssnitt
        .target(name: "StundKit", path: "Sources/StundKit"),
        // Menyradsappen (AppKit + SwiftUI)
        .executableTarget(name: "Stund", dependencies: ["StundKit"], path: "Sources/Stund"),
        .testTarget(name: "StundKitTests", dependencies: ["StundKit"], path: "Tests/StundKitTests"),
    ]
)
