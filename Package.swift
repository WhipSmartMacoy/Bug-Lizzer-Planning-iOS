// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "BugLizzer",
    platforms: [.iOS(.v17)],
    products: [
        .library(name: "BugLizzer", targets: ["BugLizzer"]),
    ],
    dependencies: [
        .package(url: "https://github.com/supabase/supabase-swift.git", from: "2.5.0"),
    ],
    targets: [
        .target(
            name: "BugLizzer",
            dependencies: [.product(name: "Supabase", package: "supabase-swift")]
        ),
    ]
)
