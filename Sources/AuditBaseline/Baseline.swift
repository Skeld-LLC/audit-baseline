// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation

/// The problems that were looked at and accepted for now: a text file with one problem per line, kept with the code and reviewed like code.
///
///     # The system draws this button.
///     dark · Settings: hit region | Hit area too small [button "Done"]
///     light · Home: contrast | Contrast failed ×2
///
/// `×2` means two of the same. Lines that start with "#" are notes; a note above a line belongs to it and stays with it.
public struct Baseline: Sendable, Equatable {
    public struct Entry: Sendable, Equatable {
        public var count: Int
        /// The note lines above it, without the "#".
        public var notes: [String]
        public init(count: Int = 1, notes: [String] = []) { self.count = count; self.notes = notes }
    }

    /// A line that is neither a problem, a note nor empty. A typo must not silently drop a line.
    public struct UnreadableLine: Error, Equatable, CustomStringConvertible {
        public let number: Int
        public let text: String
        public var description: String { "line \(number) is not a problem or a note: \(text)" }
    }

    public static let defaultHeader = [
        "Accessibility problems that were looked at and accepted for now, one per line. ×2 means two of the same.",
        "A note above a line belongs to it: say there why the problem was accepted.",
        "To refresh the list, run the tests with AUDIT_BASELINE_UPDATE=1 and review the change before committing.",
        "Never add a line to hide a real problem.",
    ]
    static let madeWithPrefix = "Made with: "
    static let countMark = " ×"

    public private(set) var entries: [IssueLine: Entry]
    /// The note lines at the top of the file, up to the first empty line.
    public private(set) var header: [String]
    /// How the last update made its lines: the detail setting and the system version. A different one can make every line look new.
    public private(set) var madeWith: String?
    /// Notes below the last problem.
    private var footer: [String] = []

    public init(entries: [IssueLine: Entry] = [:], header: [String] = Baseline.defaultHeader, madeWith: String? = nil) {
        self.entries = entries
        self.header = header
        self.madeWith = madeWith
    }

    public init(text: String) throws {
        entries = [:]
        header = []
        var notes: [String] = []
        for (index, raw) in text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).enumerated() {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty {
                if entries.isEmpty, header.isEmpty { header = notes; notes = [] }
            } else if line.hasPrefix("#") {
                notes.append(line.dropFirst().trimmingCharacters(in: .whitespaces))
            } else {
                var problem = line, count = 1
                if let mark = line.range(of: Self.countMark, options: .backwards), let n = Int(line[mark.upperBound...]), n > 0 {
                    problem = String(line[..<mark.lowerBound]); count = n
                }
                guard let key = IssueLine(problem) else { throw UnreadableLine(number: index + 1, text: line) }
                let earlier = entries[key]
                entries[key] = Entry(count: (earlier?.count ?? 0) + count, notes: (earlier?.notes ?? []) + notes)      // the same line twice is two of the same
                notes = []
            }
        }
        footer = notes
        if let i = header.firstIndex(where: { $0.hasPrefix(Self.madeWithPrefix) }) { madeWith = String(header.remove(at: i).dropFirst(Self.madeWithPrefix.count)) }
    }

    /// Nil if there is no file. Any other problem with it is thrown.
    public init?(contentsOf url: URL) throws {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        try self.init(text: String(contentsOf: url, encoding: .utf8))
    }

    /// The file's text: the header, an empty line, then the problems in alphabetical order, each below its notes.
    public func render() -> String {
        var lines = (header + (madeWith.map { [Self.madeWithPrefix + $0] } ?? [])).map(Self.note)
        if !lines.isEmpty { lines.append("") }
        for (line, entry) in entries.sorted(by: { $0.key.text < $1.key.text }) {
            lines += entry.notes.map(Self.note)
            lines.append(line.text + (entry.count > 1 ? "\(Self.countMark)\(entry.count)" : ""))
        }
        return (lines + footer.map(Self.note)).joined(separator: "\n") + "\n"
    }
    private static func note(_ text: String) -> String { text.isEmpty ? "#" : "# \(text)" }

    /// Compares a run with the list. A line that was found more often than accepted is new. Only screens the run really checked are looked at, so a run of
    /// one screen, or one where the audit could not run, never calls another screen's problems fixed.
    public func compare(_ run: AuditRun) -> Comparison {
        let new = run.found.compactMap { line, found -> Comparison.Change? in
            let accepted = entries[line]?.count ?? 0
            return found.count > accepted ? .init(line: line, accepted: accepted, found: found.count, names: found.names) : nil
        }
        let fewer = entries.compactMap { line, entry -> Comparison.Change? in
            let found = run.found[line]?.count ?? 0
            guard run.covers(line), found < entry.count, !(line.isContrast && found > 0) else { return nil }          // a contrast count goes up and down by itself
            return .init(line: line, accepted: entry.count, found: found, names: [])
        }
        return Comparison(run: run, new: new.sorted { $0.line.text < $1.line.text }, fewer: fewer.sorted { $0.line.text < $1.line.text })
    }

    /// The list after accepting what a run found. Only lines of screens the run really checked change, and notes stay with their lines. A contrast count
    /// only goes up, until the problem is gone: the audit does not find the same number on every run.
    public func updated(with run: AuditRun, madeWith: String? = nil) -> Baseline {
        var out = self
        for (line, entry) in entries where run.covers(line) {
            let found = run.found[line]?.count ?? 0
            if found == 0 { out.entries[line] = nil } else { out.entries[line]!.count = line.isContrast ? max(found, entry.count) : found }
        }
        for (line, found) in run.found where entries[line] == nil { out.entries[line] = Entry(count: found.count) }
        if let madeWith { out.madeWith = madeWith }
        return out
    }

    /// Reads the file, updates it with a run and writes it, while no other test process does the same (screens may be tested in parallel).
    /// Makes the file if there is none. Returns the list before and after.
    @discardableResult
    public static func update(fileAt url: URL, with run: AuditRun, madeWith: String? = nil) throws -> (before: Baseline?, after: Baseline) {
        let folder = open(url.deletingLastPathComponent().path, O_RDONLY | O_CLOEXEC)
        defer { if folder >= 0 { flock(folder, LOCK_UN); close(folder) } }
        if folder >= 0 { flock(folder, LOCK_EX) }
        let before = try Baseline(contentsOf: url)
        let after = (before ?? Baseline()).updated(with: run, madeWith: madeWith)
        if after != before { try after.render().write(to: url, atomically: true, encoding: .utf8) }
        return (before, after)
    }
}

/// One run against the list.
public struct Comparison: Sendable, Equatable {
    public struct Change: Sendable, Equatable {
        public let line: IssueLine
        public let accepted: Int
        public let found: Int
        /// The elements it was found on.
        public let names: [String]
    }

    public let run: AuditRun
    /// Found more often than accepted. These fail the test.
    public let new: [Change]
    /// Accepted, and found less often or not at all, on a screen that was checked. Probably fixed.
    public let fewer: [Change]

    public var passed: Bool { new.isEmpty }

    /// What a person needs to find and judge the new problems: each line, how many were accepted, and the elements.
    public var newProblems: String {
        new.map { change in
            let count = change.accepted == 0 && change.found == 1 ? "" : " (accepted \(change.accepted), found \(change.found))"
            return "  \(change.line.text)\(count)\n    on: \(change.names.joined(separator: ", "))"
        }.joined(separator: "\n")
    }

    /// A readable summary.
    public func report() -> String {
        let total = run.found.values.reduce(0) { $0 + $1.count }
        var lines = ["Accessibility audit (\(run.variant)): \(total) \(total == 1 ? "problem" : "problems") on \(run.checked.count) \(run.checked.count == 1 ? "screen" : "screens")"
            + "\(run.checked.isEmpty ? "" : " (\(run.checked.sorted().joined(separator: ", ")))"), \(new.count) new, \(fewer.count) fixed or fewer."]
        if !new.isEmpty { lines.append("New:\n" + newProblems) }
        if !fewer.isEmpty {
            lines.append("Fixed or fewer (take them off the list with AUDIT_BASELINE_UPDATE=1):")
            lines += fewer.map { "  \($0.line.text)" + ($0.found == 0 ? "" : " (accepted \($0.accepted), found \($0.found))") }
        }
        return lines.joined(separator: "\n")
    }
}
