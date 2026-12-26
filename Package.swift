// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Kumone",
    products: [
        .library(name: "Dummy", targets: ["Dummy"]),
    ],
    targets: [
        .target(name: "Dummy", path: "ci/Dummy"),
        .testTarget(name: "DummyTests", dependencies: ["Dummy"], path: "ci/DummyTests"),
    ]
)
