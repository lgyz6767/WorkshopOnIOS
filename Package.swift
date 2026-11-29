// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "WorkshopCoreVerify",
    platforms: [.macOS(.v12)],
    targets: [
        .target(
            name: "CLzma",
            path: "WorkshopOnIOS/CLzma",
            publicHeadersPath: "."
        ),
        .target(
            name: "CShims",
            dependencies: ["CLzma"],
            path: "WorkshopOnIOS/C",
            publicHeadersPath: ".",
            cSettings: [.define("ZSTD_DISABLE_ASM")]
        ),
        .target(
            name: "WorkshopCore",
            dependencies: ["CShims"],
            path: "WorkshopOnIOS/Core",
            exclude: ["Data"]
        ),
        .executableTarget(
            name: "verify",
            dependencies: ["WorkshopCore"],
            path: "verification/Sources/verify",
            linkerSettings: [.linkedLibrary("z"), .linkedLibrary("crypto")]
        ),
    ]
)
