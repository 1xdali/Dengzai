// swift-tools-version: 5.9
import PackageDescription
let package = Package(name: "Dengzai", platforms: [.macOS(.v13)], products: [.executable(name: "Dengzai", targets: ["Dengzai"])], targets: [.executableTarget(name: "Dengzai", path: "Sources", exclude: ["Integrations/Exchange/ForeignExchangeFallback.swift"])])
