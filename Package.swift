// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "PlugGuard",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(
            name: "PlugGuard",
            path: "Sources/PlugGuard",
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
        )
    ]
)
