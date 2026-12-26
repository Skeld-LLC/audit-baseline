// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// Names for element types, read from the raw value so this works without XCTest and does not change with the language Xcode runs in.
/// The values are from XCUIAutomation's XCUIElementTypes.h (Xcode 16 and later).
public enum ElementKind {
    static let names: [UInt: String] = [
        1: "other", 2: "application", 3: "group", 4: "window", 5: "sheet", 6: "drawer", 7: "alert", 8: "dialog", 9: "button", 10: "radio button",
        11: "radio group", 12: "checkbox", 13: "disclosure triangle", 14: "pop-up button", 15: "combo box", 16: "menu button", 17: "toolbar button",
        18: "popover", 19: "keyboard", 20: "key", 21: "navigation bar", 22: "tab bar", 23: "tab group", 24: "toolbar", 25: "status bar", 26: "table",
        27: "table row", 28: "table column", 29: "outline", 30: "outline row", 31: "browser", 32: "collection", 33: "slider", 34: "page indicator",
        35: "progress indicator", 36: "activity indicator", 37: "segmented control", 38: "picker", 39: "picker wheel", 40: "switch", 41: "toggle",
        42: "link", 43: "image", 44: "icon", 45: "search field", 46: "scroll view", 47: "scroll bar", 48: "text", 49: "text field",
        50: "secure text field", 51: "date picker", 52: "text view", 53: "menu", 54: "menu item", 55: "menu bar", 56: "menu bar item", 57: "map",
        58: "web view", 59: "increment arrow", 60: "decrement arrow", 61: "timeline", 62: "rating indicator", 63: "value indicator", 64: "split group",
        65: "splitter", 66: "relevance indicator", 67: "color well", 68: "help tag", 69: "matte", 70: "dock item", 71: "ruler", 72: "ruler marker",
        73: "grid", 74: "level indicator", 75: "cell", 76: "layout area", 77: "layout item", 78: "handle", 79: "stepper", 80: "tab", 81: "touch bar",
        82: "status item",
    ]

    /// "button", or "element 90" for a type this version does not know.
    public static func name(rawValue: UInt) -> String { names[rawValue] ?? "element \(rawValue)" }
}
