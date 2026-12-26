// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if os(iOS) || os(macOS)      // Apple's audit exists only there; elsewhere (Linux tests) this product is empty
import AuditBaseline
import CoreGraphics
import Foundation
import XCTest

/// Runs Apple's accessibility audit on each screen a UI test visits and fails the test, when it ends, on problems that are not in the list of accepted ones.
///
///     let recorder = AuditRecorder(self, variant: "dark", list: AuditRecorder.list(next: #filePath, named: "a11y_baseline.txt"))
///     app.launch()
///     recorder.audit(app, screen: "Home")
///
/// There is nothing to call at the end: the recorder reports when the test is torn down.
@available(iOS 17.0, macOS 14.0, *)
@MainActor
public final class AuditRecorder {
    public let list: URL
    /// Write what was found to the list instead of failing on it. On when the test runs with AUDIT_BASELINE_UPDATE=1.
    public var updatesList: Bool
    public var auditTypes: XCUIAccessibilityAuditType
    /// How long to wait for a screen to stop moving before each look. 0 does not wait.
    public var stillTimeout: TimeInterval
    /// The rest of the settings (label rules, line detail, retries, looks at contrast) and what was found so far.
    public let session: AuditSession

    private weak var testCase: XCTestCase?
    private let file: StaticString
    private let line: UInt
    private var last: (run: AuditRun, result: Comparison)?

    /// `variant` names the launch setup: "light", "dark", "largest text". Each has its own lines in the list.
    public init(
        _ testCase: XCTestCase,
        variant: String,
        list: URL,
        updatesList: Bool = ProcessInfo.processInfo.environment["AUDIT_BASELINE_UPDATE"] == "1",
        auditTypes: XCUIAccessibilityAuditType = .all,
        stabilizer: LabelStabilizer = .standard,
        detail: IssueLine.Detail = .elementUnlessContrast,
        retries: Int = 2,
        contrastLooks: Int = 2,
        stillTimeout: TimeInterval = 4,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        self.testCase = testCase
        self.list = list
        self.updatesList = updatesList
        self.auditTypes = auditTypes
        self.stillTimeout = stillTimeout
        self.file = file
        self.line = line
        session = AuditSession(variant: variant, stabilizer: stabilizer, detail: detail, retries: retries, contrastLooks: contrastLooks)
        testCase.addTeardownBlock { @MainActor in self.finish() }
    }

    /// The list beside the test's source file: pass #filePath.
    public nonisolated static func list(next filePath: StaticString, named name: String) -> URL {
        URL(fileURLWithPath: "\(filePath)").deletingLastPathComponent().appendingPathComponent(name)
    }

    /// Audits what is on screen now. `ignore` can leave out a problem the app cannot fix (return true). Use it sparingly and prefer the list, which is
    /// visible in review.
    public func audit(
        _ app: XCUIApplication,
        screen: String,
        ignore: ((XCUIAccessibilityAuditIssue) -> Bool)? = nil,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let problem = session.audit(
            screen: screen,
            settle: { if stillTimeout > 0 { StillWait.wait(timeout: stillTimeout, sample: Self.thumbnail) } },
            pause: { Thread.sleep(forTimeInterval: 2) },
            look: {
                var found: [AuditFinding] = []
                try app.performAccessibilityAudit(for: auditTypes) { issue in
                    if ignore?(issue) == true { return true }
                    let element = issue.element
                    found.append(AuditFinding(
                        kind: AuditKind.name(rawValue: issue.auditType.rawValue),
                        description: issue.compactDescription,
                        elementType: element.map { UInt($0.elementType.rawValue) },
                        label: element?.label ?? "",
                        identifier: element?.identifier ?? ""
                    ))
                    return true     // handled here: the test fails at the end, with the whole list
                }
                return found
            }
        )
        if let problem {
            XCTFail("The accessibility audit could not run on \(screen): \(problem)", file: file, line: line)
        }
    }

    /// Reports now instead of at the end of the test, for a test that wants to look at the result. Called again with nothing new, it reports nothing twice.
    @discardableResult
    public func finish() -> Comparison {
        let run = session.run
        if let last, last.run == run { return last.result }
        let result = report(run)
        last = (run, result)
        return result
    }

    private func report(_ run: AuditRun) -> Comparison {
        if run.checked.isEmpty, session.failures.isEmpty {
            XCTFail("The accessibility audit (\(run.variant)) checked no screen: call audit(_:screen:) for each.", file: file, line: line)
        }
        let system = ProcessInfo.processInfo.operatingSystemVersion
        #if os(macOS)
        let name = "macOS"
        #else
        let name = "iOS"
        #endif
        let madeWith = "detail \(session.detail.rawValue), \(name) \(system.majorVersion).\(system.minorVersion)"

        var accepted: Baseline?
        do {
            accepted = try Baseline(contentsOf: list)
        } catch {
            XCTFail("Could not read the list of accepted problems at \(list.path): \(error)", file: file, line: line)
            return (accepted ?? Baseline()).compare(run)
        }
        let result = (accepted ?? Baseline()).compare(run)
        let text = result.report()
        print(text)
        attach(text, named: "Accessibility audit (\(run.variant))")

        if updatesList {
            update(with: run, madeWith: madeWith)
        } else if !result.passed {
            var message = "\(result.new.count) new accessibility \(result.new.count == 1 ? "problem" : "problems") (\(run.variant)):\n\(result.newProblems)"
            if accepted == nil {
                message += "\nNo list of accepted problems was found at \(list.path). Check the path, or make the list with AUDIT_BASELINE_UPDATE=1."
            } else if let before = accepted?.madeWith, before != madeWith {
                message += "\nThe list was made with \(before); this run used \(madeWith). That alone can change lines."
            }
            XCTFail(message, file: file, line: line)
        }
        return result
    }

    /// Copies of lists that this process could not write in place, so that a second test adds to the first one's copy.
    private static var copies: [URL: URL] = [:]

    private func update(with run: AuditRun, madeWith: String) {
        do {
            try Baseline.update(fileAt: list, with: run, madeWith: madeWith)
            print("Updated \(list.path). Review the change before committing it.")
        } catch let writeError {
            // A Mac app's UI tests run in a sandbox that may read the project but not write to it.
            do {
                let copy = try Self.copies[list] ?? {
                    let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString)-\(list.lastPathComponent)")
                    try (Baseline(contentsOf: list) ?? Baseline()).render().write(to: url, atomically: true, encoding: .utf8)
                    Self.copies[list] = url
                    return url
                }()
                let after = try Baseline.update(fileAt: copy, with: run, madeWith: madeWith).after
                attach(after.render(), named: list.lastPathComponent)
                XCTFail("This test may not write \(list.path) (\(writeError.localizedDescription)). The updated list is at \(copy.path) and attached to the "
                    + "test. Copy it over the old one and review the change.", file: file, line: line)
            } catch {
                XCTFail("Could not update the list at \(list.path): \(writeError)", file: file, line: line)
            }
        }
    }

    private func attach(_ text: String, named name: String) {
        let attachment = XCTAttachment(string: text)
        attachment.name = name
        attachment.lifetime = .keepAlways
        testCase?.add(attachment)
    }

    /// The screen in 24 × 48 dots, or nil if there is no picture of it.
    private static func thumbnail() -> [UInt8]? {
        #if os(macOS)
        let image = XCUIScreen.main.screenshot().image.cgImage(forProposedRect: nil, context: nil, hints: nil)
        #else
        let image = XCUIScreen.main.screenshot().image.cgImage
        #endif
        guard let image else { return nil }
        let width = 24, height = 48
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        let drawn = bytes.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(
                data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return false }
            context.interpolationQuality = .medium
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        return drawn ? bytes : nil
    }
}
#endif
