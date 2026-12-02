// swift-tools-version: 6.2
import PackageDescription

let package = Package(
  name: "TimbroKit",
  platforms: [.macOS(.v26)],
  products: [
    .library(name: "TimbroKit", targets: ["TimbroKit"])
  ],
  targets: [
    // Núcleo testável, sem interface. Biblioteca: as APIs são `nonisolated` e quem chama
    // decide onde o trabalho roda.
    .target(
      name: "TimbroKit",
      swiftSettings: [.enableUpcomingFeature("NonisolatedNonsendingByDefault")]
    ),
    .testTarget(name: "TimbroKitTests", dependencies: ["TimbroKit"]),
  ],
  swiftLanguageModes: [.v6]
)
