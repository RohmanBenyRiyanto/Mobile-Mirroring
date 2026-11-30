// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "TestSupport",
    platforms: [.macOS("15.0")],
    products: [.library(name: "TestSupport", targets: ["TestSupport"])],
    targets: [.target(name: "TestSupport")]
)
