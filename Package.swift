// swift-tools-version: 5.9
import PackageDescription
let package = Package(name: "LearningNotes", platforms: [.macOS(.v13)], products: [.executable(name: "LearningNotes", targets: ["LearningNotes"])], targets: [.executableTarget(name: "LearningNotes", path: "Sources", exclude: ["Integrations/Exchange/ForeignExchangeFallback.swift"])])
