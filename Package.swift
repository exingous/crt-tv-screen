// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "CRTScreen",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "CRTScreen", targets: ["CRTScreen"]),
    ],
    targets: [
        .target(
            name: "VirtualDisplay",
            linkerSettings: [.linkedFramework("CoreGraphics"), .linkedFramework("Foundation")]
        ),
        .target(name: "CRTKit", dependencies: ["VirtualDisplay"]),
        .executableTarget(name: "CRTScreen", dependencies: ["CRTKit"]),
        .testTarget(name: "CRTKitTests", dependencies: ["CRTKit"]),
    ]
)
