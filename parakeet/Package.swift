// swift-tools-version: 6.2
import PackageDescription

let package = Package(
  name: "ScrawlParakeet",
  platforms: [.macOS(.v15)],
  products: [.executable(name: "scrawl-parakeet", targets: ["ScrawlParakeet"])],
  dependencies: [
    .package(url: "https://github.com/FluidInference/FluidAudio.git", exact: "0.18.7", traits: [])
  ],
  targets: [
    .executableTarget(
      name: "ScrawlParakeet",
      dependencies: [.product(name: "FluidAudio", package: "FluidAudio")]
    ),
    .testTarget(name: "ScrawlParakeetTests", dependencies: ["ScrawlParakeet"]),
  ]
)
