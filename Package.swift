// swift-tools-version: 5.10
import PackageDescription

var products: [Product] = [.executable(name: "Advisor", targets: ["Advisor"])]
var targets: [Target] = [.executableTarget(name: "Advisor", dependencies: ["MayhemCore"])]
var excluded: [String] = []
#if os(macOS)
products.append(.executable(name: "ARAMuse", targets: ["Mayhem"]))
targets.append(.executableTarget(name: "Mayhem", dependencies: ["MayhemCore"]))
targets.append(.testTarget(name: "MayhemCoreTests", dependencies: ["MayhemCore"]))
#else
excluded = ["LiveClient.swift", "Migration.swift"]
#endif
targets.append(.target(name: "MayhemCore", exclude: excluded, resources: [.process("Resources")]))
let package = Package(name: "ARAMuse", platforms: [.macOS(.v14)], products: products, targets: targets)
