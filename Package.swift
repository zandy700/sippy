// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Sippy",
    platforms: [.macOS(.v13)],
    products: [.executable(name: "Sippy", targets: ["Sippy"])],
    targets: [
        .target(name: "SippyCore"),
        // Localization/*.lproj is copied into the app bundle by tools/build_app.sh, not built by SwiftPM.
        .executableTarget(name: "Sippy", dependencies: ["SippyCore"], exclude: ["Localization"]),
        .executableTarget(name: "CoreChecks", dependencies: ["SippyCore"], path: "Tests/CoreChecks"),
    ]
)
