// swift-tools-version: 6.2
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "ApiPackage",
    platforms: [.macOS(.v26), .iOS(.v26)],
    
    products: [
      .library(name: "ApiPackage", targets: ["ApiPackage"]),
      .library(name: "AudioPackage", targets: ["AudioPackage"]),
      .library(name: "RingBufferPackage", targets: ["RingBufferPackage"]),
    ],
    
    dependencies: [
      .package(url: "https://github.com/robbiehanson/CocoaAsyncSocket", from: "7.6.5"),
      .package(url: "https://github.com/auth0/JWTDecode.swift", from: "3.2.0"),
    ],
    
    // --------------- Modules ---------------
    targets: [
      // ApiPackage
      .target( name: "ApiPackage", dependencies: [
        .target(name: "AudioPackage"),
        .product(name: "JWTDecode", package: "JWTDecode.swift"),
        .product(name: "CocoaAsyncSocket", package: "CocoaAsyncSocket"),
      ]),

       // AudioPackage
      .target( name: "AudioPackage", dependencies: [
        .target(name: "RingBufferPackage"),
//        .target(name: "ApiPackage"),
      ]),

      // RingBufferPackage
      .target( name: "RingBufferPackage", dependencies: [
      ]),
    ]
)

