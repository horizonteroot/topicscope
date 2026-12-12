// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "TopicScope",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "TopicScope", targets: ["TopicScope"]),
        .library(name: "TopicScopeCore", targets: ["TopicScopeCore"]),
    ],
    dependencies: [
        .package(url: "https://github.com/swift-server-community/mqtt-nio.git", from: "2.11.0"),
        .package(url: "https://github.com/apple/swift-nio.git", from: "2.60.0"),
        .package(url: "https://github.com/apple/swift-nio-ssl.git", from: "2.25.0"),
    ],
    targets: [
        .target(
            name: "TopicScopeCore",
            dependencies: [
                .product(name: "MQTTNIO", package: "mqtt-nio"),
                .product(name: "NIOCore", package: "swift-nio"),
                .product(name: "NIOPosix", package: "swift-nio"),
                .product(name: "NIOSSL", package: "swift-nio-ssl"),
            ]
        ),
        .executableTarget(
            name: "TopicScope",
            dependencies: ["TopicScopeCore"]
        ),
        .testTarget(
            name: "TopicScopeCoreTests",
            dependencies: ["TopicScopeCore"]
        ),
    ]
)
