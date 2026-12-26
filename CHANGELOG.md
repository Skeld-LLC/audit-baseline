# Changelog

0.2.1 is the first public version. The versions before it were never public and can't be downloaded. Their entries stay because the reasons behind the code are in them.

## 0.2.1 (Dec 26, 2026)

- The first public version, under the Mozilla Public License 2.0.
- The code is the same as in 0.2.0, apart from the license notice at the top of each file and one spelling in a comment. No test was removed. One made-up name in the test data was replaced.
- README: what Apple's audit can't see, found in the first app that uses the package.
- README: what the package does not do, how to run the tests, and the license.
- README: the comparison with AccessibilitySnapshot was wrong about tap areas. It can draw them.

## 0.2.0 (Dec 22, 2026)

Fixes from a code review and a design review of 0.1.0. No app used 0.1.0, so the list's format and the calls changed freely. A 0.1.0 list has to be made again.

- **New problems can't hide.** Problems are counted (`×2`). In 0.1.0 a second unnamed button, or any further contrast problem on a screen, passed as the accepted one.
- **Nothing to forget.** `AuditRecorder(self, …)` reports by itself when the test is torn down. A test that never called `finish(in:)` used to pass whatever it found. A recorder that checked no screen fails.
- **No false "fixed".** Only screens whose audit finished in a run are compared and updated. A run of one screen, or one where the audit timed out, used to call every other screen's lines gone.
- **Contrast is looked at twice**, after waiting for a still screen, and counts only if both looks find it.
- Failure messages name every element, also for contrast. Lines name elements in words and by their identifier: `[button #settings.done]`, not `[9 "Done"]`.
- The test writes the list itself with `AUDIT_BASELINE_UPDATE=1`. `scripts/audit-baseline.sh` is gone, and with it the lost notes, the lost third look and the update after a failed build.
- Notes above a line stay with it. A line that can't be read is an error. A missing list says where it was looked for. The list says which line detail and system made it.
- Label rules: dates without a year, number-only dates, "9 AM", "5m ago", "in 2 days", "Yesterday". "Chapter 12, 2024" is no longer a date, and "12:58 today" keeps its space.
- Long labels are cut at 60 letters.
- README: the dark mode example works on an iPhone, Xcode 16, how to install, made-up data.

## 0.1.0 (Dec 12, 2026)
- Apple's accessibility audit in UI tests (`performAccessibilityAudit`), failing only on issues not in a reviewed baseline file.
- A failed audit is retried twice; issue keys can be coarser for issues that flicker between runs (`IssueKey.Detail`).
- Contrast lines leave out the element by default (`.elementUnlessContrast`): in 5 stability runs on six screens of a real app, 19 of 43 element-level lines changed between runs, all of them contrast.
- README: how it differs from AccessibilitySnapshot, and the stability measurements.
