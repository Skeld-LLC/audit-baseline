// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// Names for the audit types Apple's accessibility audit reports, read from the raw bit mask so this works without XCTest.
/// Bit values are from XCUIAutomation's XCUIAccessibilityAuditTypes.h (Xcode 15 and later).
public enum AuditKind {
    static let names: [(bit: UInt64, name: String)] = [
        (1 << 0, "contrast"),
        (1 << 1, "element detection"),
        (1 << 2, "hit region"),
        (1 << 3, "element description"),
        (1 << 16, "dynamic type"),       // iOS, tvOS, watchOS
        (1 << 17, "text clipped"),       // iOS, tvOS, watchOS
        (1 << 18, "trait"),              // iOS, tvOS, watchOS
        (1 << 32, "action"),             // macOS
        (1 << 33, "parent-child"),       // macOS
    ]

    /// "contrast", "contrast+hit region", or "other(<raw>)" for a type this version does not know.
    public static func name(rawValue: UInt64) -> String {
        let found = names.filter { rawValue & $0.bit != 0 }.map(\.name)
        let known = names.reduce(UInt64(0)) { $0 | $1.bit }
        let unknown = rawValue & ~known
        var parts = found
        if unknown != 0 || parts.isEmpty { parts.append("other(\(unknown == 0 ? rawValue : unknown))") }
        return parts.joined(separator: "+")
    }
}
