// swift-tools-version: 6.0
import PackageDescription

// Host nativo de prova da Prova B (ticket 03). Descartável: grava o que a extensão envia e responde o mínimo do contrato v1.
let package = Package(
  name: "timbro-spike-host",
  platforms: [.macOS(.v15)],
  products: [.executable(name: "timbro-spike-host", targets: ["timbro-spike-host"])],
  targets: [
    .target(name: "SpikeHostCore"),
    .executableTarget(name: "timbro-spike-host", dependencies: ["SpikeHostCore"]),
    .testTarget(name: "SpikeHostCoreTests", dependencies: ["SpikeHostCore"]),
  ]
)
