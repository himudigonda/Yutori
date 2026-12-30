// swift-tools-version: 6.0
import PackageDescription

let package = Package(
  name: "YutoriCore",
  platforms: [.macOS(.v14)],
  products: [
    .library(name: "YutoriCore", targets: ["YutoriCore"])
  ],
  targets: [
    .target(name: "YutoriCore"),
    .testTarget(name: "YutoriCoreTests", dependencies: ["YutoriCore"]),
  ]
)
