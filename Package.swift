// swift-tools-version: 6.0
import CompilerPluginSupport
import PackageDescription

let package = Package(
    name: "HostingRouter",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "HostingRouter", targets: ["HostingRouter"]),
        // `@RouteMap` / `@Page`: opt in to the macros; re-exports HostingRouter
        .library(name: "HostingRouterRouteMap", targets: ["HostingRouterRouteMap"]),
    ],
    dependencies: [
        .package(url: "https://github.com/swiftlang/swift-syntax.git", "600.0.0"..<"700.0.0"),
    ],
    targets: [
        .macro(
            name: "HostingRouterMacros",
            dependencies: [
                .product(name: "SwiftSyntaxMacros", package: "swift-syntax"),
                .product(name: "SwiftCompilerPlugin", package: "swift-syntax"),
            ]
        ),
        .target(name: "HostingRouter"),
        .target(name: "HostingRouterRouteMap", dependencies: ["HostingRouter", "HostingRouterMacros"]),
        .testTarget(name: "HostingRouterTests", dependencies: ["HostingRouter", "HostingRouterRouteMap"]),
        .testTarget(
            name: "HostingRouterMacroTests",
            dependencies: [
                "HostingRouterMacros",
                .product(name: "SwiftSyntaxMacrosTestSupport", package: "swift-syntax"),
            ]
        ),
    ]
)
