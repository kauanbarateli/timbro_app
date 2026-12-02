// swift-tools-version: 6.2
import PackageDescription

// Prova A (ticket 02). Descartável: serve para medir a captura em duas faixas.
let package = Package(
    name: "capture",
    platforms: [.macOS(.v26)],
    products: [
        .executable(name: "timbro-spike", targets: ["TimbroSpike"])
    ],
    targets: [
        // Lógica pura e testável: linha do tempo, posicionamento por horário de host,
        // CAF, medidor de nível, correlação cruzada e análise.
        .target(name: "CaptureCore"),
        .executableTarget(
            name: "TimbroSpike",
            dependencies: ["CaptureCore"],
            exclude: ["Info.plist"],
            linkerSettings: [
                // Embute o Info.plist (descrições de uso de microfone, áudio do sistema e tela).
                .unsafeFlags([
                    "-Xlinker", "-sectcreate",
                    "-Xlinker", "__TEXT",
                    "-Xlinker", "__info_plist",
                    "-Xlinker", "Sources/TimbroSpike/Info.plist",
                ])
            ]
        ),
        .testTarget(name: "CaptureCoreTests", dependencies: ["CaptureCore"]),
    ]
)
