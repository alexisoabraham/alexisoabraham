// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "NVMeHealth",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "NVMeHealth", targets: ["NVMeHealth"])
    ],
    targets: [
        .executableTarget(
            name: "NVMeHealth",
            path: "Sources/NVMeHealth"
        )
    ]
)
