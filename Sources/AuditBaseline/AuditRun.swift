// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation

/// What one run found: which screens were really checked, and how many of each problem were on them.
public struct AuditRun: Sendable, Equatable {
    /// How many times a line was found, and on which elements, for the failure message.
    public struct Found: Sendable, Equatable {
        public var count: Int
        public var names: [String]
    }

    public let variant: String
    /// The screens whose audit finished. Nothing is said about any other screen.
    public private(set) var checked: Set<String> = []
    public private(set) var found: [IssueLine: Found] = [:]

    public init(variant: String) { self.variant = IssueLine.cleanVariant(variant) }

    /// Adds a screen's findings. The same screen may be added more than once (its top and its scrolled end, say): the counts add up.
    public mutating func add(screen: String, _ findings: [IssueLine: Found]) {
        checked.insert(IssueLine.cleanScreen(screen))
        found.merge(findings) { Found(count: $0.count + $1.count, names: $0.names + $1.names) }
    }

    func covers(_ line: IssueLine) -> Bool { line.variant == variant && checked.contains(line.screen) }
}

/// Runs the audit on one screen after another and keeps the result. The audit itself is passed in, so this is tested without a simulator.
public final class AuditSession {
    public private(set) var run: AuditRun
    /// Screens the audit could not run on, with the reason.
    public private(set) var failures: [(screen: String, reason: String)] = []
    public var stabilizer: LabelStabilizer
    public var detail: IssueLine.Detail
    /// Extra attempts when the audit itself throws (it can time out on a slow or busy machine). A problem it finds is never retried away.
    public var retries: Int
    /// How often a screen with contrast problems is looked at. Only what every look finds counts.
    public var contrastLooks: Int

    public init(variant: String, stabilizer: LabelStabilizer = .standard, detail: IssueLine.Detail = .elementUnlessContrast, retries: Int = 2, contrastLooks: Int = 2) {
        run = AuditRun(variant: variant)
        self.stabilizer = stabilizer
        self.detail = detail
        self.retries = max(0, retries)
        self.contrastLooks = max(1, contrastLooks)
    }

    /// Checks one screen. `look` runs the audit once and returns everything it found; `settle` waits until the screen is still; `pause` waits a moment
    /// before another attempt. Returns nil, or the reason if the audit could not run. Then the screen does not count as checked.
    ///
    /// The audit reads contrast from a picture of the screen, and a picture taken while something moves shows problems that are not there. So a screen with
    /// contrast problems gets a second look, and a contrast line counts as often as it was found in the look that found it least.
    @discardableResult
    public func audit(screen: String, settle: () -> Void = {}, pause: () -> Void = {}, look: () throws -> [AuditFinding]) -> String? {
        func once() throws -> [IssueLine: AuditRun.Found] {
            var attempt = 0
            while true {
                do {
                    settle()
                    var out: [IssueLine: AuditRun.Found] = [:]
                    for finding in try look() {
                        let line = IssueLine(variant: run.variant, screen: screen, finding: finding, stabilizer: stabilizer, detail: detail)
                        out[line, default: .init(count: 0, names: [])].count += 1
                        out[line]!.names.append(finding.name)
                    }
                    return out
                } catch {
                    attempt += 1
                    guard attempt <= retries else { throw error }
                    pause()
                }
            }
        }
        do {
            var kept = try once()
            var looks = 1
            while looks < contrastLooks, kept.keys.contains(where: \.isContrast) {
                pause()
                let again = try once()
                for (line, first) in kept where line.isContrast {
                    guard let second = again[line] else { kept[line] = nil; continue }
                    if second.count < first.count { kept[line] = second }
                }
                looks += 1
            }
            run.add(screen: screen, kept)
            return nil
        } catch {
            failures.append((screen, "\(error)"))
            return "\(error)"
        }
    }
}
