// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "TransmissionKit",
    platforms: [.iOS(.v26), .macOS(.v26)],
    products: [
        .library(name: "TransmissionKit", targets: ["TransmissionKit"]),
        .library(name: "TransmissionMock", targets: ["TransmissionMock"]),
        .executable(name: "MockServer", targets: ["MockServer"]),
    ],
    targets: [
        // RPC client, models and the observable store used by the app. No UI.
        .target(name: "TransmissionKit"),
        // Simulated Transmission daemon + minimal HTTP server. Deliberately independent of
        // TransmissionKit so that the client is tested against an independent implementation.
        .target(name: "TransmissionMock"),
        .executableTarget(name: "MockServer", dependencies: ["TransmissionMock"]),
        .testTarget(
            name: "TransmissionKitTests",
            dependencies: ["TransmissionKit", "TransmissionMock"]
        ),
    ]
)
