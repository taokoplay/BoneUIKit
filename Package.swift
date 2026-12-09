// swift-tools-version: 5.9
import PackageDescription

let components: [(directory: String, module: String)] = [
    ("Shell", "BoneShellKit"),
    ("Table", "BoneTableKit"),
    ("Tabs", "BoneTabsKit"),
    ("Slider", "BoneSliderKit"),
    ("ZoomImage", "BoneZoomImageKit")
]
let modules = components.map { $0.module }

let package = Package(
    name: "BoneUIKit",
    platforms: [.iOS(.v15)],
    products: [.library(name: "BoneUIKit", targets: ["BoneUIKit"])]
        + modules.map { .library(name: $0, targets: [$0]) },
    targets: [
        .target(name: "BoneScrollSupport", path: "Sources/ScrollSupport"),
        .target(name: "BoneUIKit", dependencies: modules.map { .target(name: $0) }, path: "Sources/Exports")
    ] + components.map { component in
        .target(
            name: component.module,
            dependencies: ["Shell", "Table"].contains(component.directory) ? [.target(name: "BoneScrollSupport")] : [],
            path: "Sources/\(component.directory)",
            resources: component.directory == "Slider" ? [.process("Resources")] : []
        )
    } + components.map { component in
        .testTarget(
            name: "\(component.directory)Tests",
            dependencies: [.target(name: component.module)],
            path: "Tests/\(component.directory)"
        )
    },
    swiftLanguageVersions: [.v5]
)
