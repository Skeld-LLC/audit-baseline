// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation

/// Waits until a picture stops changing, so the audit does not read a screen in the middle of an animation.
public enum StillWait {
    /// `sample` returns a small picture as bytes, or nil if it could not be taken. The picture is still when three samples in a row, a quarter second
    /// apart, are nearly the same; a blinking cursor does not count as moving. Returns whether it settled before the time ran out.
    @discardableResult
    public static func wait(timeout: TimeInterval, sample: () -> [UInt8]?, sleep: (TimeInterval) -> Void = { Thread.sleep(forTimeInterval: $0) }) -> Bool {
        let step = 0.25
        var last = sample(), same = 0, waited = 0.0
        while waited < timeout {
            sleep(step)
            waited += step
            let now = sample()
            if let a = last, let b = now, difference(a, b) <= 0.0005 { same += 1 } else { same = 0 }
            if same == 2 { return true }
            last = now
        }
        return false
    }

    /// The mean difference between two pictures, 0 (the same) to 1.
    static func difference(_ a: [UInt8], _ b: [UInt8]) -> Double {
        guard a.count == b.count, !a.isEmpty else { return 1 }
        return Double(zip(a, b).reduce(0) { $0 + abs(Int($1.0) - Int($1.1)) }) / Double(a.count) / 255
    }
}
