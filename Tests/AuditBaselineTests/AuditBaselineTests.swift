// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
@testable import AuditBaseline

private func line(_ text: String) -> IssueLine { IssueLine(text)! }
private func finding(_ kind: String = "hit region", _ description: String = "Hit area too small", _ type: UInt? = 9, _ label: String = "", id: String = "") -> AuditFinding {
    AuditFinding(kind: kind, description: description, elementType: type, label: label, identifier: id)
}
/// A run that found these problems, screen by screen.
private func run(_ screens: [(String, [AuditFinding])]) -> AuditRun {
    let session = AuditSession(variant: "dark")
    for (screen, found) in screens { session.audit(screen: screen) { found } }
    return session.run
}
private struct TimedOut: Error {}

@Suite struct NameTests {
    @Test func namesEachKnownKind() {
        #expect(AuditKind.name(rawValue: 1 << 0) == "contrast")
        #expect(AuditKind.name(rawValue: 1 << 3) == "element description")
        #expect(AuditKind.name(rawValue: 1 << 17) == "text clipped")
        #expect(AuditKind.name(rawValue: 1 << 33) == "parent-child")
    }

    @Test func joinsCombinedKindsInOrder() {
        #expect(AuditKind.name(rawValue: (1 << 2) | (1 << 0)) == "contrast+hit region")
    }

    @Test func keepsUnknownKindsVisible() {
        #expect(AuditKind.name(rawValue: 1 << 40) == "other(\(UInt64(1) << 40))")
        #expect(AuditKind.name(rawValue: (1 << 0) | (1 << 40)) == "contrast+other(\(UInt64(1) << 40))")
        #expect(AuditKind.name(rawValue: 0) == "other(0)")
    }

    @Test func namesElements() {
        #expect(ElementKind.name(rawValue: 9) == "button")
        #expect(ElementKind.name(rawValue: 48) == "text")
        #expect(ElementKind.name(rawValue: 900) == "element 900")
    }
}

@Suite struct LabelStabilizerTests {
    let s = LabelStabilizer.standard

    @Test(arguments: [
        ("Saved at 12:58 PM", "Saved at TIME"), ("Saved at 9:05pm", "Saved at TIME"), ("Starts 17:30", "Starts TIME"), ("Elapsed 1:02:03", "Elapsed TIME"),
        ("9:41\u{202F}AM", "TIME"), ("9 AM", "TIME"), ("Closes 5 p.m.", "Closes TIME"), ("12:58 today", "TIME DAY"),
    ])
    func clockTimes(_ label: String, _ expected: String) { #expect(s.apply(label) == expected) }

    @Test(arguments: [
        ("Dec 7, 2026 at 12:58 PM", "DATE at TIME"), ("December 7, 2026", "DATE"), ("7 Dec 2026", "DATE"), ("Backup 2026-12-07", "Backup DATE"),
        ("Dec 7", "DATE"), ("Mon, Dec 7", "DATE"), ("Monday, December 7", "DATE"), ("December 7", "DATE"), ("Sent Dec 7 at 9:41 AM", "Sent DATE at TIME"),
        ("December 7th", "DATE"), ("7 December", "DATE"), ("Tuesday 8 December 2026", "DATE"), ("12/7/26", "DATE"), ("12/7/2026", "DATE"), ("7.12.2026", "DATE"),
        ("December 2026", "DATE"), ("Dec 7 9:41 AM", "DATE TIME"), ("December 9:41 AM", "December TIME"),
    ])
    func dates(_ label: String, _ expected: String) { #expect(s.apply(label) == expected) }

    @Test(arguments: [
        ("Edited 5 min ago", "Edited AGO"), ("Edited 2 days ago", "Edited AGO"), ("5m ago", "AGO"), ("1 month ago", "AGO"), ("an hour ago", "AGO"),
        ("in 2 days", "LATER"), ("Due in 3 hours", "Due LATER"), ("Yesterday", "DAY"), ("Last seen Monday", "Last seen DAY"), ("Yesterday, 9:41 PM", "DAY, TIME"),
    ])
    func relativeTimes(_ label: String, _ expected: String) { #expect(s.apply(label) == expected) }

    @Test(arguments: [
        "Chapter 12", "Chapter 12, 2024", "Back to writing", "3 notes", "82% charged", "May", "Maynard",
        "Version 1.2.3", "1/2 cup", "Room 9", "Marching band 7", "7 Decorations", "Sundays", "I am here", "3 amps", "Mark 7",
    ])
    func leavesOrdinaryLabelsAlone(_ label: String) { #expect(s.apply(label) == label) }

    @Test func noneChangesNothing() { #expect(LabelStabilizer.none.apply("12:58 PM") == "12:58 PM") }

    @Test func anAppCanAddRules() {
        let own = LabelStabilizer(rules: LabelStabilizer.standard.rules + [.init(#"\d+ steps"#, "STEPS")])
        #expect(own.apply("812 steps at 9:41 AM") == "STEPS at TIME")
    }
}

@Suite struct IssueLineTests {
    @Test func fullLine() {
        let l = IssueLine(variant: "dark", screen: "Settings", finding: finding("contrast", "Contrast nearly passed", 48, "Saved 9:41 AM"), detail: .element)
        #expect(l.text == "dark · Settings: contrast | Contrast nearly passed [text \"Saved TIME\"]")
        #expect(IssueLine(l.text) == l)
    }

    @Test func anIdentifierIsBetterThanALabel() {
        #expect(IssueLine(variant: "v", screen: "S", finding: finding(id: "home.share")).text == "v · S: hit region | Hit area too small [button #home.share]")
    }

    @Test func noElement() {
        #expect(IssueLine(variant: "light", screen: "Home", finding: finding("hit region", "Hit area too small", nil)).text == "light · Home: hit region | Hit area too small")
    }

    @Test func lineBreaksNeverSplitALine() {
        let l = IssueLine(variant: "v", screen: "S\nT", finding: finding("trait", "Line one\nline two", 9, "Two\r\nlines"))
        #expect(l.text == "v · S T: trait | Line one line two [button \"Two lines\"]")
    }

    @Test func detailLevels() {
        func text(_ kind: String, _ detail: IssueLine.Detail) -> String { IssueLine(variant: "dark", screen: "Home", finding: finding(kind, "d", 48, "Done"), detail: detail).text }
        #expect(text("contrast", .description) == "dark · Home: contrast | d")
        #expect(text("contrast", .kind) == "dark · Home: contrast")
        #expect(text("contrast", .elementUnlessContrast) == "dark · Home: contrast | d")
        #expect(text("contrast+hit region", .elementUnlessContrast) == "dark · Home: contrast+hit region | d")
        #expect(text("hit region", .elementUnlessContrast) == "dark · Home: hit region | d [text \"Done\"]")
    }

    @Test func namesHoldingASeparatorStillReadBack() {
        let l = IssueLine(variant: "dark · big: text", screen: "Settings: Account · you", finding: finding("trait", "a: b · c | d", 9, "x: y · z | w"))
        let back = IssueLine(l.text)
        #expect(back == l)
        #expect(back?.screen == l.screen && back?.variant == l.variant)
    }

    @Test func longLabelsAreShortened() {
        let secret = "I told nobody about this and I would rather it did not end up in a file kept with the code."
        let l = IssueLine(variant: "v", screen: "S", finding: finding("text clipped", "Text clipped", 48, secret))
        #expect(!l.text.contains("file"))
        #expect(l.text.contains("I told nobody") && l.text.hasSuffix("…\"]"))
    }

    @Test(arguments: ["", "nonsense", "dark Home: contrast", "dark · Home", " · Home: k", "dark · : k"])
    func otherTextIsNotALine(_ text: String) { #expect(IssueLine(text) == nil) }
}

@Suite struct SessionTests {
    let contrastA = finding("contrast", "Contrast failed", 48, "Total"), contrastB = finding("contrast", "Contrast failed", 48, "Name")
    let small = finding("hit region", "Hit area too small", 9, "Add")

    @Test func countsTheSameProblem() {
        let r = run([("Home", [finding("element description", "No description"), finding("element description", "No description")])])
        #expect(r.found.map { $0.value.count } == [2])
    }

    @Test func aFailedAuditIsTriedAgain() {
        let session = AuditSession(variant: "v", retries: 2)
        var tries = 0, pauses = 0
        let problem = session.audit(screen: "Home", pause: { pauses += 1 }) { tries += 1; if tries < 3 { throw TimedOut() }; return [small] }
        #expect(problem == nil && tries == 3 && pauses == 2)
        #expect(session.run.found.count == 1)
    }

    @Test func aScreenThatCouldNotBeAuditedIsNotChecked() {
        let session = AuditSession(variant: "v", retries: 1)
        var tries = 0
        let problem = session.audit(screen: "Home") { tries += 1; throw TimedOut() }
        #expect(problem != nil && tries == 2)
        #expect(session.run.checked.isEmpty && session.failures.map(\.screen) == ["Home"])
    }

    @Test func aHalfFinishedAttemptLeavesNothingBehind() {
        let session = AuditSession(variant: "v", retries: 1)
        var first = true
        session.audit(screen: "Home") {
            defer { first = false }
            if first { throw TimedOut() }
            return []
        }
        #expect(session.run.checked == ["Home"] && session.run.found.isEmpty)
    }

    @Test func contrastCountsOnlyWhenBothLooksFindIt() {
        let session = AuditSession(variant: "v")
        var looks = [[contrastA, contrastB, small], [contrastA]]
        session.audit(screen: "Home") { looks.removeFirst() }
        #expect(looks.isEmpty)
        let contrast = session.run.found.first { $0.key.isContrast }
        #expect(contrast?.value.count == 1 && contrast?.value.names == ["text \"Total\""])
        // Another problem is never argued away by a second look.
        #expect(session.run.found.contains { $0.key.kind == "hit region" })
    }

    @Test func contrastThatGoesAwayIsDropped() {
        let session = AuditSession(variant: "v")
        var looks = [[contrastA], []]
        session.audit(screen: "Home") { looks.removeFirst() }
        #expect(session.run.found.isEmpty && session.run.checked == ["Home"])
    }

    @Test func withoutContrastOneLookIsEnough() {
        let session = AuditSession(variant: "v")
        var looks = 0
        session.audit(screen: "Home") { looks += 1; return [small] }
        #expect(looks == 1)
    }

    @Test func waitsForAStillScreenBeforeEveryLook() {
        let session = AuditSession(variant: "v")
        var steps: [String] = []
        session.audit(screen: "Home", settle: { steps.append("settle") }) { steps.append("look"); return [contrastA] }
        #expect(steps == ["settle", "look", "settle", "look"])
    }

    @Test func theSameScreenTwiceAddsUp() {
        #expect(run([("Home", [small]), ("Home", [small])]).found.values.map(\.count) == [2])
    }
}

@Suite struct StillWaitTests {
    @Test func returnsOnceThePictureHolds() {
        var pictures: [[UInt8]] = [[0, 0], [90, 0], [200, 0], [200, 0], [200, 0], [9, 9]], slept = 0
        #expect(StillWait.wait(timeout: 4, sample: { pictures.removeFirst() }, sleep: { _ in slept += 1 }))
        #expect(slept == 4)
    }

    @Test func givesUpOnAScreenThatNeverStops() {
        var n: UInt8 = 0
        #expect(!StillWait.wait(timeout: 2, sample: { n &+= 40; return [n] }, sleep: { _ in }))
        #expect(!StillWait.wait(timeout: 2, sample: { nil }, sleep: { _ in }))
    }

    @Test func aBlinkingCursorIsStill() {
        var on = false
        #expect(StillWait.wait(timeout: 2, sample: { on.toggle(); var p = [UInt8](repeating: 0, count: 4608); p[7] = on ? 255 : 0; return p }, sleep: { _ in }))
    }
}

@Suite struct ComparisonTests {
    let small = finding("hit region", "Hit area too small", 9, "Add")
    let unnamed = finding("element description", "No description")

    @Test func aProblemNotOnTheListIsNew() {
        let c = Baseline().compare(run([("Home", [small])]))
        #expect(!c.passed && c.new.map(\.line.text) == ["dark · Home: hit region | Hit area too small [button \"Add\"]"])
    }

    @Test func anAcceptedProblemPasses() throws {
        let c = try Baseline(text: "dark · Home: hit region | Hit area too small [button \"Add\"]").compare(run([("Home", [small])]))
        #expect(c.passed && c.fewer.isEmpty)
    }

    @Test func aSecondProblemCannotHideBehindAnAcceptedOne() throws {
        let c = try Baseline(text: "dark · Home: element description | No description [button \"\"]").compare(run([("Home", [unnamed, unnamed])]))
        #expect(c.new.map(\.accepted) == [1] && c.new.map(\.found) == [2])
    }

    @Test func aFailureNamesTheElementsEvenWhenTheLineDoesNot() {
        let c = Baseline().compare(run([("Home", [finding("contrast", "Contrast failed", 48, "Total", id: "home.total"), finding("contrast", "Contrast failed", nil)])]))
        #expect(c.newProblems.contains("text \"Total\" #home.total") && c.newProblems.contains("no element named"))
        #expect(c.newProblems.contains("(accepted 0, found 2)"))
    }

    @Test func onlyScreensThatWereCheckedCanBeFixed() throws {
        let list = try Baseline(text: "dark · Home: trait | a\ndark · Settings: trait | b\nlight · Home: trait | c\ndarker · Home: trait | d")
        let session = AuditSession(variant: "dark", retries: 0)
        session.audit(screen: "Home") { [] }
        session.audit(screen: "Settings") { throw TimedOut() }
        #expect(list.compare(session.run).fewer.map(\.line.text) == ["dark · Home: trait | a"])
    }

    @Test func fewerThanAcceptedIsReportedExceptForContrast() throws {
        let list = try Baseline(text: "dark · Home: element description | No description [button \"\"] ×3\ndark · Home: contrast | Contrast failed ×3")
        let c = list.compare(run([("Home", [unnamed, finding("contrast", "Contrast failed")])]))
        #expect(c.passed && c.fewer.map(\.line.kind) == ["element description"])
        #expect(list.compare(run([("Home", [])])).fewer.count == 2)
    }

    @Test func theReportSaysWhatWasChecked() throws {
        let c = try Baseline(text: "dark · Home: trait | gone").compare(run([("Home", [small]), ("Settings", [])]))
        let lines = c.report().split(separator: "\n").map(String.init)
        #expect(lines[0] == "Accessibility audit (dark): 1 problem on 2 screens (Home, Settings), 1 new, 1 fixed or fewer.")
        #expect(lines.contains("  dark · Home: hit region | Hit area too small [button \"Add\"]"))
        #expect(lines.contains("  dark · Home: trait | gone"))
    }
}

@Suite struct BaselineFileTests {
    let text = """
        # Accepted for now.
        # Made with: element lines, iOS 26.1

        # The system draws this one.
        dark · Home: contrast | a ×2
        light · Settings: trait | b

        """

    @Test func readsAndWritesTheSameText() throws {
        let b = try Baseline(text: text)
        #expect(b.entries[line("dark · Home: contrast | a")] == .init(count: 2, notes: ["The system draws this one."]))
        #expect(b.header == ["Accepted for now."] && b.madeWith == "element lines, iOS 26.1")
        #expect(b.render() == text)
    }

    @Test func aFileWithoutAHeaderKeepsItsFirstNote() throws {
        let b = try Baseline(text: "# why\ndark · Home: trait | a\n")
        #expect(b.header.isEmpty && b.entries[line("dark · Home: trait | a")]?.notes == ["why"])
        #expect(try Baseline(text: b.render()) == b)
    }

    @Test func notesAfterTheLastProblemStay() throws {
        let b = try Baseline(text: "# h\n\ndark · Home: trait | a\n# the end\n")
        #expect(b.render() == "# h\n\ndark · Home: trait | a\n# the end\n")
    }

    @Test func spacesEmptyLinesAndWindowsLineEndsAreFine() throws {
        let b = try Baseline(text: "\r\n  dark · Home: trait | a  \r\n\r\n\r\ndark · Home: trait | b\r\n")
        #expect(b.entries.count == 2)
    }

    @Test func theSameLineTwiceIsTwo() throws {
        #expect(try Baseline(text: "dark · Home: trait | a\ndark · Home: trait | a ×2").entries.values.map(\.count) == [3])
    }

    @Test func aTypoIsSaidNotSkipped() {
        #expect(throws: Baseline.UnreadableLine(number: 3, text: "dark Home trait")) { try Baseline(text: "# h\n\ndark Home trait") }
    }

    @Test func aMissingFileIsNilAndOtherErrorsAreThrown() throws {
        let folder = FileManager.default.temporaryDirectory
        #expect(try Baseline(contentsOf: folder.appendingPathComponent("no-such-\(UUID().uuidString).txt")) == nil)
        #expect(throws: (any Error).self) { try Baseline(contentsOf: folder) }
    }
}

@Suite struct UpdateTests {
    let small = finding("hit region", "Hit area too small", 9, "Add")
    let contrast = finding("contrast", "Contrast failed", 48, "Total")

    @Test func addsNewLinesAndRemovesFixedOnesOnCheckedScreensOnly() throws {
        let list = try Baseline(text: "dark · Home: trait | fixed\n# keep\ndark · Settings: trait | b\nlight · Home: trait | c")
        let after = list.updated(with: run([("Home", [small])]))
        #expect(after.entries.keys.map(\.text).sorted() == ["dark · Home: hit region | Hit area too small [button \"Add\"]", "dark · Settings: trait | b", "light · Home: trait | c"])
        #expect(after.entries[line("dark · Settings: trait | b")]?.notes == ["keep"])
        #expect(after.compare(run([("Home", [small])])).passed)
    }

    @Test func aContrastCountOnlyGrowsUntilItIsGone() throws {
        let list = try Baseline(text: "# measured by eye\ndark · Home: contrast | Contrast failed ×3\ndark · Home: hit region | Hit area too small [button \"Add\"] ×3")
        let one = list.updated(with: run([("Home", [contrast, small])]))
        #expect(one.entries[line("dark · Home: contrast | Contrast failed")] == .init(count: 3, notes: ["measured by eye"]))
        #expect(one.entries[line("dark · Home: hit region | Hit area too small [button \"Add\"]")]?.count == 1)
        let four = list.updated(with: run([("Home", [contrast, contrast, contrast, contrast])]))
        #expect(four.entries[line("dark · Home: contrast | Contrast failed")]?.count == 4)
        #expect(list.updated(with: run([("Home", [])])).entries.isEmpty)
    }

    @Test func writesTheFileAndMakesOne() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("a11y.txt")
        let first = try Baseline.update(fileAt: url, with: run([("Home", [small])]), madeWith: "m")
        #expect(first.before == nil && first.after.madeWith == "m")
        #expect(try Baseline(contentsOf: url) == first.after)
        #expect(try String(contentsOf: url, encoding: .utf8).hasPrefix("# Accessibility problems that were looked at"))
    }

    @Test func testsRunningAtTheSameTimeDoNotLoseLines() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("a11y.txt"), small = small
        try await withThrowingTaskGroup(of: Void.self) { group in
            for n in 0..<40 { group.addTask { _ = try Baseline.update(fileAt: url, with: run([("Screen \(n)", [small])])) } }
            try await group.waitForAll()
        }
        #expect(try Baseline(contentsOf: url)?.entries.count == 40)
    }

    @Test func aListThatCannotBeReadIsNotOverwritten() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).txt")
        try "half a line".write(to: url, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: url) }
        #expect(throws: Baseline.UnreadableLine.self) { try Baseline.update(fileAt: url, with: run([("Home", [small])])) }
        #expect(try String(contentsOf: url, encoding: .utf8) == "half a line")
    }
}
