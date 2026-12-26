// swift-tools-version: 6.0
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import PackageDescription

let package = Package(
    name: "AuditBaseline",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        // Pure Swift: what an audit found, the list of accepted problems and the comparison. No XCTest; its tests run on Linux too.
        .library(name: "AuditBaseline", targets: ["AuditBaseline"]),
        // For UI test bundles only: runs Apple's accessibility audit and checks it against the list.
        .library(name: "AuditBaselineXCTest", targets: ["AuditBaselineXCTest"]),
    ],
    targets: [
        .target(name: "AuditBaseline"),
        .target(
            name: "AuditBaselineXCTest",
            dependencies: ["AuditBaseline"],
            linkerSettings: [.linkedFramework("XCTest", .when(platforms: [.iOS, .macOS]))]
        ),
        .testTarget(name: "AuditBaselineTests", dependencies: ["AuditBaseline"]),
    ]
)
