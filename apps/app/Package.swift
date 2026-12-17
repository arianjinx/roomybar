// swift-tools-version: 6.2
import PackageDescription

let approachableConcurrency: [SwiftSetting] = [
  .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
  .enableUpcomingFeature("InferIsolatedConformances"),
]

let package = Package(
  name: "RoomyBar",
  platforms: [.macOS("27.0")],
  targets: [
    .target(name: "RoomyCore", swiftSettings: approachableConcurrency),
    .executableTarget(
      name: "RoomyBar",
      dependencies: ["RoomyCore"],
      swiftSettings: approachableConcurrency + [.defaultIsolation(MainActor.self)]),
    .testTarget(name: "RoomyCoreTests", dependencies: ["RoomyCore"], swiftSettings: approachableConcurrency),
  ]
)
