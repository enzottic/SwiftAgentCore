// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "SwiftAgentCore",
    platforms: [
        .macOS(.v13),
        .iOS(.v16)
    ],
    products: [
        .library(name: "SwiftAgentCore", targets: ["SwiftAgentCore"])
    ],
    dependencies: [
        // CryptoKit's API for Linux, where CryptoKit doesn't exist.
        .package(url: "https://github.com/apple/swift-crypto.git", "3.0.0"..<"5.0.0"),
    ],
    targets: [
        .target(
            name: "SwiftAgentCore",
            dependencies: [
                .product(name: "Crypto", package: "swift-crypto", condition: .when(platforms: [.linux])),
            ],
            path: "Sources/SwiftAgentCore"
        ),
        .testTarget(
            name: "SwiftAgentCoreTests",
            dependencies: ["SwiftAgentCore"],
            path: "Tests/SwiftAgentCoreTests"
        )
    ]
)
