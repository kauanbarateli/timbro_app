// swift-tools-version: 6.2
import PackageDescription

let package = Package(
  name: "TimbroKit",
  platforms: [.macOS(.v26)],
  products: [
    .library(name: "TimbroKit", targets: ["TimbroKit"])
  ],
  dependencies: [
    // Diarização da faixa remota (ticket 09). Versão fixa: a Prova A2 mediu esta. O trait
    // "Diarizer" deixa de fora os backends de voz (TTS); o binário do NemoTextProcessing ainda é
    // resolvido pelo SwiftPM, o que trava em algumas redes (veja spikes/engines/README.md).
    .package(
      url: "https://github.com/FluidInference/FluidAudio.git", exact: "0.18.5",
      traits: ["Diarizer"])
  ],
  targets: [
    // Núcleo testável, sem interface. Biblioteca: as APIs são `nonisolated` e quem chama
    // decide onde o trabalho roda.
    .target(
      name: "TimbroKit",
      dependencies: [.product(name: "FluidAudio", package: "FluidAudio")],
      swiftSettings: [.enableUpcomingFeature("NonisolatedNonsendingByDefault")]
    ),
    .testTarget(
      name: "TimbroKitTests",
      dependencies: ["TimbroKit"],
      // Arquivos-ouro do Markdown, escritos à mão a partir da seção 11 da especificação.
      resources: [.copy("Golden")]
    ),
  ],
  swiftLanguageModes: [.v6]
)
