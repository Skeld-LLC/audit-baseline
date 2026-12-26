// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation

/// A problem as one line of the list, the same on every run and readable in a diff:
///
///     dark · Settings: hit region | Hit area too small [button "Done"]
///
/// "dark" is the variant (a launch setup such as light, dark or largest text), "Settings" the screen. An element with an accessibility identifier
/// is named by that instead of its label: `[button #settings.done]`. The element part is missing when the audit names no element.
public struct IssueLine: Hashable, Sendable {
    /// How much of a problem goes into its line. Finer lines tell problems apart; coarser lines survive runs where the audit
    /// reports the same problem on a slightly different element. Whatever the detail, lines that are the same are counted.
    public enum Detail: String, Sendable {
        /// variant · screen: kind | description [element] for every problem.
        case element
        /// As `.element`, except contrast problems, which leave the element out. The default: in five runs over six screens of a real app
        /// (Dec 12, 2026) the audit named a different set of elements for contrast on most runs, while every other problem and every contrast
        /// description stayed the same.
        case elementUnlessContrast
        /// variant · screen: kind | description. One line per kind of problem per screen.
        case description
        /// variant · screen: kind. The coarsest.
        case kind
    }

    public let variant: String
    public let screen: String
    public let kind: String
    /// Everything after the kind, or "".
    public let rest: String

    static let variantSeparator = " · "
    static let screenSeparator = ": "
    static let restSeparator = " | "

    public init(variant: String, screen: String, finding: AuditFinding, stabilizer: LabelStabilizer = .standard, detail: Detail = .elementUnlessContrast) {
        self.variant = Self.cleanVariant(variant)
        self.screen = Self.cleanScreen(screen)
        kind = finding.kind
        var rest = detail == .kind ? "" : Self.oneLine(finding.description)
        let withElement = detail == .element || (detail == .elementUnlessContrast && !AuditFinding.isContrast(kind: finding.kind))
        if withElement, let type = finding.elementType {
            let id = Self.oneLine(finding.identifier)
            let which = id.isEmpty ? "\"\(Self.shortened(stabilizer.apply(Self.oneLine(finding.label))))\"" : "#\(id)"
            rest += " [\(ElementKind.name(rawValue: type)) \(which)]"
        }
        self.rest = rest
    }

    /// Reads a line back. Nil if it is not one.
    public init?(_ text: String) {
        guard let v = text.range(of: Self.variantSeparator), let s = text.range(of: Self.screenSeparator, range: v.upperBound..<text.endIndex) else { return nil }
        variant = String(text[..<v.lowerBound])
        screen = String(text[v.upperBound..<s.lowerBound])
        if let r = text.range(of: Self.restSeparator, range: s.upperBound..<text.endIndex) {
            kind = String(text[s.upperBound..<r.lowerBound])
            rest = String(text[r.upperBound...])
        } else {
            kind = String(text[s.upperBound...])
            rest = ""
        }
        guard !variant.isEmpty, !screen.isEmpty, !kind.isEmpty else { return nil }
    }

    public var text: String { variant + Self.variantSeparator + screen + Self.screenSeparator + kind + (rest.isEmpty ? "" : Self.restSeparator + rest) }

    var isContrast: Bool { AuditFinding.isContrast(kind: kind) }

    // A variant or a screen name must not hold what separates it from the next part.
    static func cleanVariant(_ s: String) -> String { oneLine(s).replacingOccurrences(of: variantSeparator, with: " - ") }
    static func cleanScreen(_ s: String) -> String { oneLine(s).replacingOccurrences(of: screenSeparator, with: " - ") }

    /// The file is one problem per line, so a label with a line break must not split one.
    static func oneLine(_ text: String) -> String {
        text.split(whereSeparator: \.isNewline).joined(separator: " ").trimmingCharacters(in: .whitespaces)
    }

    /// Long text on screen may be something a person wrote. Enough of it to recognize is enough for a file that is kept with the code.
    static func shortened(_ text: String) -> String { text.count <= 60 ? text : text.prefix(59).trimmingCharacters(in: .whitespaces) + "…" }
}
