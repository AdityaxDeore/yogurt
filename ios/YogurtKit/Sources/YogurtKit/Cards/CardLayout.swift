import Foundation

/// The card that short forms, choices and questions open in: a rounded sheet of glass floating over the screen, held
/// in from its edges, resting on the foot of the screen or just above the keyboard. Its measurements and the few
/// rules about where it sits and when a pull puts it away are kept here, away from the drawing, so they can be checked.
public enum CardLayout {
    /// from the screen's edges to the card, and from the keyboard to the card
    public static let inset: CGFloat = 12
    /// the card's corners
    public static let radius: CGFloat = 36
    /// from the card's edge to its fields, rows and buttons
    public static let padding: CGFloat = 16
    /// from the card's edge to its title and the rules under and over what it holds
    public static let titleInset: CGFloat = 20
    /// the title's row
    public static let titleRow: CGFloat = 56
    /// the round close mark in the title's row (its place to tap is the usual 44)
    public static let closeMark: CGFloat = 26
    /// a field, a row to choose and a button
    public static let control: CGFloat = 44
    /// a field's and a row's corners
    public static let controlRadius: CGFloat = 12
    /// between two things in the card
    public static let gap: CGFloat = 14
    /// between the two buttons at the foot, and between two rows to choose from
    public static let buttonGap: CGFloat = 8
    /// how long the card takes to go
    public static let leave: TimeInterval = 0.16

    /// A bottom safe area this deep or deeper is the keyboard; the strip under the Home indicator is far shallower.
    static let keyboardFrom: CGFloat = 100

    /// How far the card stands off the bottom of the room it is given, which ends where the bottom safe area starts.
    /// Above the keyboard: the same gap as at its sides. With no keyboard it rests on the line over the Home
    /// indicator, which is already further from the screen's edge than the gap; on a screen with no such strip it
    /// keeps the gap from the edge itself.
    public static func bottomGap(safeAreaBottom: CGFloat) -> CGFloat {
        if safeAreaBottom >= keyboardFrom { return inset }
        return max(0, inset - max(0, safeAreaBottom))
    }

    /// A pull down on the card lets go: it closes when it was pulled far enough, or was flicked so that it would
    /// have travelled far. Anything less, or a pull upward, and it springs back.
    public static func pullCloses(moved: CGFloat, heading: CGFloat) -> Bool {
        guard moved > 0 else { return false }
        return moved > 90 || heading > 240
    }

    /// How many icons or colours stand in one row of the folder card: eight across, so the 24 icons are three full
    /// rows and the eight colours one row under the same columns; four across at very large text, where eight would
    /// leave each no room.
    public static func swatchColumns(largeText: Bool) -> Int { largeText ? 4 : 8 }
}

/// The pages under Settings that a row with a chevron opens.
public enum SettingsPage: String, Sendable, CaseIterable, Hashable {
    /// the paired computer: how the two stand, Sync now, Unpair
    case computer
    /// the language spoken in meetings
    case language

    /// From a setting's word ("computer", "language"); anything else, or nothing, is no page.
    public init?(setting: String?) {
        guard let page = setting.flatMap({ SettingsPage(rawValue: $0.lowercased()) }) else { return nil }
        self = page
    }
}
