// swift-tools-version:5.9
import PackageDescription

// whisper.cpp 1.8.7 (MIT), xcframework oficial; de la 1.9 depozitul nu mai are Package.swift.
let package = Package(
    name: "Whisper",
    products: [.library(name: "whisper", targets: ["whisper"])],
    targets: [
        .binaryTarget(
            name: "whisper",
            url: "https://github.com/ggml-org/whisper.cpp/releases/download/v1.8.7/whisper-v1.8.7-xcframework.zip",
            checksum: "501076a091bf4b2d76ec92df9dd13278382dfb266b82bbd438c210a21c10b84c"
        ),
    ]
)
