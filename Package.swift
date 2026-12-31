// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "BRB",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(
            name: "BRB",
            path: "Sources/BRB",
            linkerSettings: [
                .linkedFramework("IOKit"),
                .linkedFramework("CoreAudio"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("LocalAuthentication"),
                .linkedFramework("LocalAuthenticationEmbeddedUI"),
                .linkedFramework("CoreWLAN"),
                .linkedFramework("CoreLocation"),
                .linkedFramework("UserNotifications"),
                .linkedFramework("ServiceManagement"),
            ]
        ),
        .testTarget(name: "BRBTests", dependencies: ["BRB"], path: "Tests/BRBTests"),
    ]
)
