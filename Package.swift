// swift-tools-version: 5.10
import PackageDescription
let package = Package(
    name: "Frostline",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "Frostline", targets: ["Mayhem"])],
    targets: [
        .target(name: "MayhemCore", resources: [.process("Resources")]),
        .executableTarget(name: "Mayhem", dependencies: ["MayhemCore"]),
        .testTarget(name: "MayhemCoreTests", dependencies: ["MayhemCore"])
    ]
)
