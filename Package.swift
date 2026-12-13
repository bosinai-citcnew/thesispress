// swift-tools-version:5.5
// 論文排版小幫手：給 macOS 12 以上（Apple 晶片與 Intel）使用的論文排版工具。
import PackageDescription

let package = Package(
    name: "ThesisPress",
    platforms: [
        .macOS(.v12)
    ],
    targets: [
        // 不含畫面的核心：論文資料、範本、內文標記解析、Word 檔產生與讀取。只用 Foundation，方便測試。
        .target(
            name: "ThesisCore",
            path: "Sources/ThesisCore"
        ),
        // 畫面（SwiftUI）與 PDF 排版（AppKit 文字排版）。
        .executableTarget(
            name: "ThesisPress",
            dependencies: ["ThesisCore"],
            path: "Sources/ThesisPress"
        ),
        .testTarget(
            name: "ThesisCoreTests",
            dependencies: ["ThesisCore"],
            path: "Tests/ThesisCoreTests"
        )
    ]
)
