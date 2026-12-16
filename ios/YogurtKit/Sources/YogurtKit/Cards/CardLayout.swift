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
    public static let closeMark: CGFloat = 24
    /// the place to tap that a button has, whatever is drawn of it
    public static let control: CGFloat = 44
    /// a button's capsule as it is drawn
    public static let button: CGFloat = 40
    /// a field to type in
    public static let field: CGFloat = 40
    /// a field's corners
    public static let controlRadius: CGFloat = 12
    /// one row in a list of things to choose from
    public static let row: CGFloat = 46
    /// the corners of a list of rows
    public static let groupRadius: CGFloat = 16
    /// how far the end of a row of chips fades out over the chip that is cut there
    public static let chipFade: CGFloat = 32
    /// how far the end of a row of chips fades out where no cut chip shows: less than a chip's own edge, so it never
    /// reaches a name
    public static let chipEdge: CGFloat = 10
    /// from a chip's leading edge to the first letter of its name, past its dot
    public static let chipName: CGFloat = 23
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
        if keyboardUp(safeAreaBottom: safeAreaBottom) { return inset }
        return max(0, inset - max(0, safeAreaBottom))
    }

    /// Whether the bottom safe area is the keyboard's. Then the gap under the card is filled in plain, so no line of
    /// the screen behind shows cut off between the card and the keyboard.
    public static func keyboardUp(safeAreaBottom: CGFloat) -> Bool {
        safeAreaBottom >= keyboardFrom
    }

    /// The widest a chip may be in a row this wide: the row less the fade at its end, so a chip at rest is never
    /// partly faded, and never narrower than a place to tap.
    public static func chipCap(row: CGFloat) -> CGFloat {
        max(control, row - chipFade)
    }

    /// How a row of chips stands while it rests at its start, given each chip's width in order, the space between
    /// two chips, the row's width and `need`: how much of a chip has to be inside the row for it to be worth showing
    /// (its edge, its dot and the first letters of its name; never less than the fade).
    ///
    /// - Every chip fits: nothing is added and nothing fades.
    /// - The first chip that does not fit has at least `need` inside the row: it is drawn, cut by the row's end and
    ///   fading out under the full fade, so the row reads as going on.
    /// - It has less than that inside the row: none of it shows. The room it leaves is shared out between the chips
    ///   before it, so the last of them ends where the row ends and the cut chip starts beyond it; only the row's
    ///   very edge fades. Nothing is left that reads as a chip gone missing, or as a dot with no name. (With one
    ///   chip before it there is nothing to share the room between: that chip stays where it is, and the cut chip
    ///   is still put beyond the row's end.)
    public static func chipRest(widths: [CGFloat], spacing: CGFloat, row: CGFloat, need: CGFloat) -> ChipRest {
        guard row.isFinite, row > 0 else { return ChipRest(spread: 0, fade: 0) }
        let need = max(need, chipFade)
        // where the chip in hand starts
        var start: CGFloat = 0
        for (index, width) in widths.enumerated() {
            let end = start + width
            if end > row + 0.5 {
                if row - start >= need { return ChipRest(spread: 0, fade: chipFade) }
                // not even the first chip fits: there is nothing to move
                guard index > 0 else { return ChipRest(spread: 0, fade: chipEdge) }
                // the room after the last whole chip, shared between the gaps before it; added to every gap, it
                // puts this chip beyond the row's end
                let left = max(0, row - (start - spacing))
                return ChipRest(spread: left / CGFloat(max(1, index - 1)), fade: chipEdge)
            }
            start = end + spacing
        }
        return ChipRest(spread: 0, fade: 0)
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

/// How a row of chips stands while it rests at its start: see `CardLayout.chipRest`.
public struct ChipRest: Equatable, Sendable {
    /// added to the space between every two chips
    public let spread: CGFloat
    /// how far the row's end fades out
    public let fade: CGFloat

    public init(spread: CGFloat, fade: CGFloat) {
        self.spread = spread
        self.fade = fade
    }

    /// Kept clear after the last chip, so that it stands out of the fade when the row is scrolled to its end. The
    /// short fade at the row's edge stays inside a chip's own edge and needs none.
    public var margin: CGFloat { fade > CardLayout.chipEdge ? fade : 0 }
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
