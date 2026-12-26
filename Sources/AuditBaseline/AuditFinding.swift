// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation

/// One problem, as the audit reported it.
public struct AuditFinding: Sendable, Equatable {
    /// What `AuditKind` calls it: "contrast", "hit region".
    public var kind: String
    /// Apple's short description.
    public var description: String
    /// `XCUIElement.ElementType`'s raw value, or nil if the audit named no element.
    public var elementType: UInt?
    public var label: String
    /// The accessibility identifier the app gave the element, or "".
    public var identifier: String

    public init(kind: String, description: String, elementType: UInt? = nil, label: String = "", identifier: String = "") {
        self.kind = kind
        self.description = description
        self.elementType = elementType
        self.label = label
        self.identifier = identifier
    }

    /// The kind name `AuditKind` gives contrast problems. They get special care, because the audit reads them from a picture and does not always
    /// find the same ones twice.
    static let contrast = "contrast"
    static func isContrast(kind: String) -> Bool { kind.split(separator: "+").contains(Substring(contrast)) }

    /// The element for a failure message, with everything that helps to find it: `text "Total" #home.total`, or "no element named".
    public var name: String {
        guard let elementType else { return "no element named" }
        var parts = [ElementKind.name(rawValue: elementType), "\"\(IssueLine.shortened(IssueLine.oneLine(label)))\""]
        if !identifier.isEmpty { parts.append("#\(IssueLine.oneLine(identifier))") }
        return parts.joined(separator: " ")
    }
}
