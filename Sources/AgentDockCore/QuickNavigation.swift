import Foundation

/// One row of the ⌘J quick-navigation list.
public struct QuickNavEntry<Item> {
    /// Position in the list (0-based). Also the position in the tab bar.
    public let index: Int
    public let item: Item

    public init(index: Int, item: Item) {
        self.index = index
        self.item = item
    }

    /// 1…9 for the first nine rows, nil after that.
    public var shortcutDigit: Int? { QuickNavShortcuts.digit(forIndex: index) }

    /// "⌘1" … "⌘9", or nil (no shortcut) from the tenth row on.
    public var shortcutLabel: String? { QuickNavShortcuts.label(forIndex: index) }
}

extension QuickNavEntry: Equatable where Item: Equatable {}

/// ⌘1–⌘9 assignment. The list order is the order sessions were opened (the tab bar order),
/// so a session keeps its number while statuses change; only opening or closing a session
/// earlier in the list renumbers it.
public enum QuickNavShortcuts {
    /// How many rows get a number shortcut.
    public static let numberedCount = 9

    /// Rows in display order. The order of `items` is kept as is.
    public static func entries<Item>(for items: [Item]) -> [QuickNavEntry<Item>] {
        items.enumerated().map { QuickNavEntry(index: $0.offset, item: $0.element) }
    }

    /// 0 -> 1, …, 8 -> 9; nil for negative indices and from 9 on.
    public static func digit(forIndex index: Int) -> Int? {
        (0..<numberedCount).contains(index) ? index + 1 : nil
    }

    public static func label(forIndex index: Int) -> String? {
        digit(forIndex: index).map { "⌘\($0)" }
    }

    /// 1 -> 0, …, 9 -> 8; nil for anything else (including 0).
    public static func index(forDigit digit: Int) -> Int? {
        (1...numberedCount).contains(digit) ? digit - 1 : nil
    }

    /// The list index for ⌘`digit`, or nil when there is no session at that position.
    public static func index(forDigit digit: Int, itemCount: Int) -> Int? {
        guard let index = index(forDigit: digit), index < itemCount else { return nil }
        return index
    }

    /// macOS virtual key codes of the main-row digit keys 1–9 (`kVK_ANSI_1` … `kVK_ANSI_9`).
    /// Used when the key doesn't produce a digit without Shift (e.g. AZERTY layouts).
    public static let digitKeyCodes: [UInt16: Int] = [
        18: 1, 19: 2, 20: 3, 21: 4, 23: 5, 22: 6, 26: 7, 28: 8, 25: 9
    ]

    /// The digit 1…9 for a key press: from its characters (ignoring modifiers) when they are a
    /// single digit, otherwise from the key's position on the main row. Nil for other keys.
    public static func digit(forKeyCharacters characters: String?, keyCode: UInt16) -> Int? {
        if let characters, characters.count == 1, let value = Int(characters) {
            return (1...numberedCount).contains(value) ? value : nil
        }
        return digitKeyCodes[keyCode]
    }
}

/// Keyboard highlight movement in the quick-navigation list.
public enum QuickNavSelection {
    /// The row highlighted when the list opens: the selected session's row if any, else the first.
    public static func initialIndex(selectedIndex: Int?, count: Int) -> Int? {
        guard count > 0 else { return nil }
        if let selectedIndex, (0..<count).contains(selectedIndex) {
            return selectedIndex
        }
        return 0
    }

    /// Moves by `delta` rows, wrapping around at both ends. Nil when the list is empty.
    public static func moved(from index: Int?, by delta: Int, count: Int) -> Int? {
        guard count > 0 else { return nil }
        guard let index else { return delta >= 0 ? 0 : count - 1 }
        let raw = (index + delta) % count
        return raw < 0 ? raw + count : raw
    }

    /// Keeps a highlight valid after the list changed size (e.g. a session was closed).
    public static func clamped(_ index: Int?, count: Int) -> Int? {
        guard count > 0 else { return nil }
        guard let index else { return 0 }
        return min(max(index, 0), count - 1)
    }
}
