// swift-tools-version: 5.10
import PackageDescription
let package = Package(
    name: "ARAMuse",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "ARAMuse", targets: ["Mayhem"])],
    targets: [
        .target(name: "MayhemCore", resources: [.process("Resources")]),
        .executableTarget(name: "Mayhem", dependencies: ["MayhemCore"]),
        .testTarget(name: "MayhemCoreTests", dependencies: ["MayhemCore"])
    ]
)
