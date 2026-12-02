// swift-tools-version: 6.2
import PackageDescription

// Prova A2 (ticket 04). Descartável: compara motores locais de transcrição e a diarização em pt-BR.
let package = Package(
    name: "engines",
    platforms: [.macOS(.v26)],
    products: [
        .executable(name: "timbro-engines", targets: ["TimbroEngines"])
    ],
    dependencies: [
        .package(url: "https://github.com/argmaxinc/WhisperKit", from: "1.1.1"),
        // Só ASR, VAD e diarização: o trait "Diarizer" deixa de fora o binário do NemoTextProcessing (TTS) e os backends de voz.
        .package(url: "https://github.com/FluidInference/FluidAudio", from: "0.18.5", traits: ["Diarizer"]),
    ],
    targets: [
        // Lógica pura e testável: normalização de texto, WER, acerto de termos e pontuação da diarização.
        .target(name: "EnginesCore"),
        .executableTarget(
            name: "TimbroEngines",
            dependencies: [
                "EnginesCore",
                .product(name: "WhisperKit", package: "WhisperKit"),
                .product(name: "FluidAudio", package: "FluidAudio"),
            ],
            // Spike descartável: os tipos do WhisperKit e do FluidAudio não são todos Sendable.
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .testTarget(name: "EnginesCoreTests", dependencies: ["EnginesCore"]),
    ]
)
