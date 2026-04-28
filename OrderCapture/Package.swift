// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "OrderCapture",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "OrderCapture", targets: ["OrderCapture"])
    ],
    dependencies: [
        .package(url: "https://github.com/sindresorhus/KeyboardShortcuts", from: "1.0.0"),
    ],
    targets: [
        .executableTarget(
            name: "OrderCapture",
            dependencies: [
                "KeyboardShortcuts",
            ],
            path: "Sources/OrderCapture",
            linkerSettings: [
                .linkedFramework("Security"),
                .linkedFramework("UniformTypeIdentifiers"),
            ]
        )
    ]
)
