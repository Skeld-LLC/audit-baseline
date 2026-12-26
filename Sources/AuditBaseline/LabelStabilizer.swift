// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation

/// Rewrites the parts of an element's label that change from run to run (clock times, dates), so the same problem keeps the same line
/// tomorrow. Without this, "Saved at 12:58 PM" would be a new problem every minute.
///
/// An app adds its own rules after the standard ones: `LabelStabilizer(rules: LabelStabilizer.standard.rules + [.init(#"\d+ steps"#, "STEPS")])`.
public struct LabelStabilizer: Sendable {
    public struct Rule: Sendable {
        public let pattern: String
        public let replacement: String
        /// `pattern` is a regular expression.
        public init(_ pattern: String, _ replacement: String) {
            self.pattern = pattern
            self.replacement = replacement
        }
    }

    public var rules: [Rule]

    public init(rules: [Rule]) { self.rules = rules }

    private static let month = "(?:Jan(?:uary)?|Feb(?:ruary)?|Mar(?:ch)?|Apr(?:il)?|May|June?|July?|Aug(?:ust)?|Sept?(?:ember)?|Oct(?:ober)?|Nov(?:ember)?|Dec(?:ember)?)\\.?"
    private static let weekday = "(?:Mon(?:day)?|Tue(?:s(?:day)?)?|Wed(?:nesday)?|Thu(?:r(?:s(?:day)?)?)?|Fri(?:day)?|Sat(?:urday)?|Sun(?:day)?)"
    /// "Mon, " or "Monday " in front of a date.
    private static let onDay = "(?:\(weekday)\\.?,? )?"
    /// The space before AM may be one that does not break a line.
    private static let ampm = "[\\s\u{202F}\u{00A0}]?[AaPp]\\.?[Mm]\\b\\.?"
    private static let amount = "(?:\\d+|an?|a few)"
    private static let unit = "(?:seconds?|secs?|minutes?|mins?|hours?|hrs?|days?|weeks?|wks?|months?|mos?|years?|yrs?)"

    /// Dates ("Dec 7, 2026", "Mon, Dec 7", "7 December", "12/7/26", "2026-12-07", "December 2026"), clock times (12 and 24 hour, "9 AM"),
    /// "5 min ago", "5m ago", "in 2 days", and "Yesterday", "today", "Monday". English only. The order matters: dates first.
    public static let standard = LabelStabilizer(rules: [
        Rule(#"\b\d{4}-\d{2}-\d{2}\b"#, "DATE"),
        Rule("\\b\(onDay)\(month) \\d{1,2}(?:st|nd|rd|th)?\\b(?!:)(?:,? \\d{4}\\b)?", "DATE"),
        Rule("\\b\(onDay)\\d{1,2}(?:st|nd|rd|th)?\\.? \(month)(?![a-z])(?:,? \\d{4}\\b)?", "DATE"),
        Rule("\\b\(month) \\d{4}\\b", "DATE"),
        Rule(#"\b\d{1,2}/\d{1,2}/(?:\d{4}|\d{2})\b"#, "DATE"),
        Rule(#"\b\d{1,2}\.\d{1,2}\.\d{4}\b"#, "DATE"),
        Rule("\\b\(amount)\\s?(?:\(unit)|[smhdwy]) ago\\b", "AGO"),
        Rule("\\b[Ii]n \(amount) \(unit)\\b", "LATER"),
        Rule("\\b\\d{1,2}:\\d{2}(?::\\d{2})?(?:\(ampm))?", "TIME"),
        Rule("\\b\\d{1,2}\(ampm)", "TIME"),
        Rule(#"\b(?:[Yy]esterday|[Tt]oday|[Tt]omorrow|(?:Mon|Tues|Wednes|Thurs|Fri|Satur|Sun)day)\b"#, "DAY"),
    ])

    /// No rewriting at all.
    public static let none = LabelStabilizer(rules: [])

    public func apply(_ label: String) -> String {
        rules.reduce(label) { text, rule in
            text.replacingOccurrences(of: rule.pattern, with: rule.replacement, options: .regularExpression)
        }
    }
}
