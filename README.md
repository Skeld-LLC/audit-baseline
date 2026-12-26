# AuditBaseline

A Swift package that runs Apple's accessibility audit over the screens of an iOS or macOS app in your UI tests, and fails only on new problems.

Apple's `performAccessibilityAudit` fails a test on any problem it finds. An app that never ran it can have many at once: six screens of the first app we tried had more than fifty, and some of them came and went from run to run. Then it is tempting to switch the audit off. AuditBaseline lets you keep it on:

- Every problem the audit finds is recorded, not just the first.
- Problems you have looked at and accepted for now go in a plain text list, one per line, kept with the code and reviewed like code.
- The test fails only on a problem that is not in the list. Problems are counted, so a second one of a kind can't hide behind an accepted one.
- Lines that are no longer found are reported, so the list shrinks as you fix things.
- Labels with times and dates are rewritten (`TIME`, `DATE`), so the same problem keeps the same line tomorrow.
- Launch setups (light, dark, largest text) have their own lines, and nothing is said about a screen that a run did not check.

## What it does not do

- It checks only the screens that your test opens.
- It finds what Apple's audit finds, and nothing more. A passing audit is not proof: see "What the audit can't see". It does not replace trying the app with VoiceOver.
- It does not insist on a reason. The list has room for a note above each line, and a line without one is accepted.
- The rules for times and dates know English only. You can add your own.
- It has been tried with iPhone apps in the simulator. How it does with a Mac app has not been measured.

## Requirements

iOS 17 or macOS 14, Xcode 16 or later. It uses no other packages.

## Install

In Xcode: File, Add Package Dependencies, then `https://github.com/Skeld-LLC/audit-baseline`. Add the `AuditBaselineXCTest` product to your UI test target only.

In a `Package.swift`:

```swift
.package(url: "https://github.com/Skeld-LLC/audit-baseline", exact: "0.2.1")
```

The `AuditBaseline` product is the list logic alone: pure Swift with no XCTest, also on Linux.

## Use

```swift
import AuditBaselineXCTest
import XCTest

final class AccessibilityAuditTests: XCTestCase {
    @MainActor
    func testDark() {
        let recorder = AuditRecorder(self, variant: "dark", list: AuditRecorder.list(next: #filePath, named: "a11y_baseline.txt"))
        let app = XCUIApplication()
        app.launchArguments = ["-myAppAppearance", "dark", "-myAppDemoData"]     // your app's own switches
        app.launch()
        XCTAssertTrue(app.buttons["Settings"].waitForExistence(timeout: 8))
        recorder.audit(app, screen: "Home")

        app.buttons["Settings"].tap()
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 5))
        recorder.audit(app, screen: "Settings")
    }
}
```

There is nothing to call at the end. The recorder reports when the test is torn down, and the test fails there with the full list if anything is new.

- **Dark mode.** `-AppleInterfaceStyle Dark` works on the Mac and does nothing on an iPhone. Give the app a launch argument of its own that sets the look, and check in the test that the look is the one you named. Otherwise "dark" quietly audits light.
- **Use made-up data.** The list holds the first 60 letters of a label. Run the audit on demo content, never on a real person's.
- **Give elements identifiers.** A line names an element by its accessibility identifier when it has one. Identifiers stay the same when the words change or are translated. A SwiftUI button that is only a symbol can report the symbol's name (`#star.fill`) when you give it none, and then its line changes with the icon.
- **A fresh launch per screen** is the most reliable. A keyboard or a half-closed sheet left over from one screen can hide problems on the next.

## The list

```
# Accessibility problems that were looked at and accepted for now, one per line. ×2 means two of the same.
# Made with: detail elementUnlessContrast, iOS 26.1

dark · Settings: hit region | Hit area is too small [button #settings.done]
# The system draws these; measured 7 to 1 on a screenshot, Dec 7.
light · Home: contrast | Contrast failed ×2
light · Home: element description | Element has no description [button ""]
```

Each line is `variant · screen: kind | description [element]`. A note above a line belongs to it and stays with it. Say there why the problem was accepted. The package does not check that you did. A line that can't be read fails the test, so a typo never drops a problem silently.

To make or refresh the list, run the tests with `AUDIT_BASELINE_UPDATE=1`. In Xcode, set it under the scheme's Test environment variables. From the command line, `xcodebuild` passes on variables that start with `TEST_RUNNER_`:

```bash
TEST_RUNNER_AUDIT_BASELINE_UPDATE=1 xcodebuild test -project MyApp.xcodeproj -scheme MyAppUITests \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' -only-testing:MyAppUITests/AccessibilityAuditTests
```

Only lines of screens that the run really checked change, and tests that run at the same time wait for each other. Review the change before committing it. Never add a line to hide a real problem: the list is known debt, not a mute button.

- **A Mac app's UI tests** run in a sandbox that can usually read the project but not write to it. The test then fails with the path of an updated copy, and the copy is attached to the test. They also need the Mac's permission to control the app (System Settings, Privacy & Security); the first run may stop at that question.
- **On a real iPhone and in Xcode Cloud** the test can't see the project's files. If it finds a problem, it will also say that no list was found. Run the audit in a simulator on a Mac that has the project, or add the list to the test target's resources and pass that address as `list:`.

## Contrast

The audit reads contrast from a picture of the screen, so it is less steady than the rest. Three things keep that out of your way:

- Before each look the recorder waits until the screen has stopped moving (`stillTimeout`, 4 seconds at most).
- A screen with contrast problems is looked at twice (`contrastLooks`), and only what both looks find counts. Every other kind of problem counts at once.
- A contrast line leaves out the element, because the audit names different ones from run to run. The failure message still names the elements, from the look that found the fewest. When the list is updated, a contrast count goes up but not down until the problem is gone.

Measured on Dec 12, 2026 with version 0.1.0 (one look): five runs over six screens of a real app, dark mode, demo data, one iPhone 17 Pro simulator, iOS 26. Every run found 53 or 54 problems.

| `detail:` | Distinct lines over 5 runs | In every run | Came and went |
|---|---|---|---|
| `.element` | 43 | 24 | 19, all contrast |
| `.description` | 16 | 16 | 0 |
| `.kind` | 15 | 15 | 0 |

Hence the default, `.elementUnlessContrast`.

Checked on Dec 22, 2026 with version 0.2.0, in a small test app on an iPhone 17 simulator (iOS 26.3) on a busy Mac, one run each: a small button, a button without a name and pale text were each caught and passed once they were in the list. One more small button, and one more pale text, failed. A light list did not hide the same problem in dark mode, and a run of one screen said nothing about the other. A screen took about 4 seconds, and 7 to 8 when contrast problems asked for the second look. When a second pale text appears, the message names both, because a contrast line does not say which one was accepted.

In the first real app that uses it (Dec 23, 2026: 19 tests, run in dark and in light, on an iPhone 17 Pro simulator) four whole runs gave the same result: nothing new. On an iPhone SE simulator one unnamed "Potentially inaccessible text" came in 2 of 5 runs of one test.

Not measured: how steady 0.2.0 is over many runs with accepted contrast lines, or a Mac app.

## What the audit can't see

A passing audit is not proof. Checked on Dec 23, 2026 in a real SwiftUI app with faults made on purpose (iPhone 17 Pro simulator, iOS 26.3):

- **A small button inside a `List` or `Form`** with the `.plain` or `.borderless` style. iOS gives its frame as the whole row, though only the words take the tap, so neither the audit nor a test that reads frames can tell. Outside a list the same button is caught. Give such a button a minimum height of 44 points and a `contentShape`.
- **Pale text, when your filter drops problems with no element.** The audit names the same text on one look and not on the next. A filter for `issue.element == nil` then drops it. Measure such text from a screenshot instead.

## More settings

- `audit(_:screen:ignore:)` takes a filter for a problem the app can't fix, such as a system control. Prefer the list, which is visible in review.
- `retries:` tries again when the audit itself fails, twice by default, because it can time out on a busy machine. A screen it could not run on fails the test and does not count as checked.
- `stabilizer:` holds the rules that rewrite labels. They know English dates and times. Add your own, with `import AuditBaseline`: `LabelStabilizer(rules: LabelStabilizer.standard.rules + [.init(#"\d+ steps"#, "STEPS")])`.
- `finish()` reports before the test ends and returns the result, for a test that wants to look at it.
- A problem or element type that a later Xcode adds shows as `other(<value>)` or `element <value>` instead of being lost.

## How it differs from AccessibilitySnapshot

[AccessibilitySnapshot](https://github.com/cashapp/AccessibilitySnapshot) (looked at on Dec 26, 2026) takes pictures of a view together with what VoiceOver would read, in unit tests, and fails when a picture changes. It can also draw the areas that take a tap. It does not run Apple's audit, so it does not say if contrast, hit areas, Dynamic Type or clipped text pass Apple's checks. AuditBaseline runs Apple's audit in UI tests over the real app and keeps those findings as a reviewed list. One answers "did what VoiceOver reads change?", the other "does the screen pass Apple's checks, apart from the debts we know about?". They work well side by side.

## Tests

`swift test`, on a Mac or on Linux, runs the tests of the list logic: comparing, counting, the label rules, reading and writing the list, and the second look at contrast. `.github/workflows/test.yml` runs them on Linux where GitHub Actions is turned on.

`AuditBaselineXCTest`, the thin layer that calls Apple's audit, needs Xcode. On Linux it builds as an empty module. No test in this repository runs the audit itself, because that needs an app. The section on contrast says what was tried in apps.

What changed between versions is in [CHANGELOG.md](CHANGELOG.md).

## License

Copyright Skeld LLC.

This package is under the Mozilla Public License 2.0. The full text is in [LICENSE](LICENSE). Nothing from other projects is copied into it. The audit it runs is Apple's and part of Xcode. AuditBaseline is not an Apple product.
