import Foundation
import Testing
@testable import YogurtKit

/// Where the card sits, when a pull puts it away, and how its folder icons and colours are set out.
@Suite struct CardLayoutTests {
    @Test func theCardKeepsItsGapAboveTheKeyboard() {
        #expect(CardLayout.bottomGap(safeAreaBottom: 336) == CardLayout.inset)
        #expect(CardLayout.bottomGap(safeAreaBottom: 291) == CardLayout.inset)
        #expect(CardLayout.bottomGap(safeAreaBottom: 100) == CardLayout.inset)
    }

    @Test func theGapIsFilledInOnlyOverTheKeyboard() {
        #expect(CardLayout.keyboardUp(safeAreaBottom: 336))
        #expect(CardLayout.keyboardUp(safeAreaBottom: 100))
        // the strip under the Home indicator, or none at all, is not the keyboard
        #expect(!CardLayout.keyboardUp(safeAreaBottom: 34))
        #expect(!CardLayout.keyboardUp(safeAreaBottom: 0))
    }

    @Test func aChipAtRestStaysClearOfTheFade() {
        #expect(CardLayout.chipCap(row: 300) == 300 - CardLayout.chipFade)
        // an unmeasured row caps nothing
        #expect(CardLayout.chipCap(row: .infinity) == .infinity)
    }

    @Test func aChipIsNeverNarrowerThanAPlaceToTap() {
        #expect(CardLayout.chipCap(row: 50) == CardLayout.control)
        #expect(CardLayout.chipCap(row: 0) == CardLayout.control)
    }

    /// what a row asks of a cut chip at the ordinary text size: its edge and dot, and about three letters
    private let need = CardLayout.chipName + 24
    /// All meetings and five folders, as they measure at the ordinary text size
    private let six: [CGFloat] = [99, 56, 71, 67, 68, 80]

    /// Where each chip starts and ends once the row has spread them.
    private func spans(_ widths: [CGFloat], spacing: CGFloat, rest: ChipRest) -> [(start: CGFloat, end: CGFloat)] {
        var start: CGFloat = 0
        return widths.map { width in
            let span = (start: start, end: start + width)
            start += width + spacing + rest.spread
            return span
        }
    }

    @Test func chipsThatAllFitAreLeftAsTheyAre() {
        #expect(CardLayout.chipRest(widths: [99, 56, 71], spacing: 2, row: 321, need: need) == ChipRest(spread: 0, fade: 0))
        // to the point
        #expect(CardLayout.chipRest(widths: [100, 100], spacing: 2, row: 202, need: need) == ChipRest(spread: 0, fade: 0))
        #expect(CardLayout.chipRest(widths: [], spacing: 2, row: 321, need: need) == ChipRest(spread: 0, fade: 0))
    }

    @Test func aRowNotYetMeasuredChangesNothing() {
        #expect(CardLayout.chipRest(widths: six, spacing: 2, row: .infinity, need: need) == ChipRest(spread: 0, fade: 0))
        #expect(CardLayout.chipRest(widths: six, spacing: 2, row: 0, need: need) == ChipRest(spread: 0, fade: 0))
    }

    @Test func aCutChipWithTheStartOfItsNameInTheRowFadesOutThere() {
        // the fourth chip starts at 232, so 89 of it is in the row
        let rest = CardLayout.chipRest(widths: [99, 56, 71, 90], spacing: 2, row: 321, need: need)
        #expect(rest == ChipRest(spread: 0, fade: CardLayout.chipFade))
        // scrolled to its end, the last chip stands clear of that fade
        #expect(rest.margin == CardLayout.chipFade)
    }

    @Test func aCutChipWithLessThanThatInTheRowIsNotShown() {
        // the fifth chip starts at 301, so 20 of it is in the row: its edge and its dot, and no letter
        let rest = CardLayout.chipRest(widths: six, spacing: 2, row: 321, need: need)
        #expect(rest.fade == CardLayout.chipEdge)
        #expect(rest.margin == 0)
        let placed = spans(six, spacing: 2, rest: rest)
        // the four chips before it are spread to end the row, and it starts beyond the row
        #expect(abs(placed[3].end - 321) < 0.001)
        #expect(placed[4].start > 321)
        #expect(abs(rest.spread - 22.0 / 3) < 0.001)
    }

    @Test func theLineBetweenShownAndNotShownIsWhatTheRowNeeds() {
        // the second chip starts at 102
        let shown = CardLayout.chipRest(widths: [100, 200], spacing: 2, row: 102 + need, need: need)
        #expect(shown.fade == CardLayout.chipFade)
        let hidden = CardLayout.chipRest(widths: [100, 200], spacing: 2, row: 102 + need - 1, need: need)
        #expect(hidden.fade == CardLayout.chipEdge)
    }

    @Test func afterOneWholeChipTheCutChipIsStillPutOutOfTheRow() {
        // the second chip would start at 152, with 28 in the row: the one whole chip stays at the row's start
        let rest = CardLayout.chipRest(widths: [150, 120], spacing: 2, row: 180, need: need)
        #expect(rest == ChipRest(spread: 30, fade: CardLayout.chipEdge))
        #expect(spans([150, 120], spacing: 2, rest: rest)[1].start > 180)
    }

    @Test func aRowTooNarrowForItsFirstChipMovesNothing() {
        #expect(CardLayout.chipRest(widths: [60, 60], spacing: 2, row: 44, need: need) == ChipRest(spread: 0, fade: CardLayout.chipEdge))
    }

    @Test func aCutChipIsNeverShownByLessThanTheFadeCovers() {
        // whatever is asked for, a chip wholly under the fade would be a smudge: 23 in the row, then 32
        #expect(CardLayout.chipRest(widths: [100, 100], spacing: 2, row: 125, need: 10).fade == CardLayout.chipEdge)
        #expect(CardLayout.chipRest(widths: [100, 100], spacing: 2, row: 134, need: 10).fade == CardLayout.chipFade)
    }

    @Test func atRestNoNameIsUnderTheFadeAndNoRoomIsLeftOver() {
        for row in stride(from: CGFloat(120), through: 460, by: 1) {
            let rest = CardLayout.chipRest(widths: six, spacing: 2, row: row, need: need)
            let placed = spans(six, spacing: 2, rest: rest)
            let whole = placed.filter { $0.end <= row + 0.5 }
            #expect(rest.spread >= 0)
            if rest.fade == 0 {
                // everything fits
                #expect(whole.count == six.count)
            } else if rest.fade == CardLayout.chipFade {
                // the cut chip is under the fade with enough in the row to read, and the chip before it is clear of it
                #expect(whole.count < six.count)
                #expect(row - placed[whole.count].start >= need)
                if let last = whole.last { #expect(last.end <= row - CardLayout.chipFade) }
            } else {
                // nothing of the cut chip is in the row, and with two chips or more the last whole one ends the row
                #expect(rest.fade == CardLayout.chipEdge)
                #expect(whole.count < six.count)
                #expect(whole.isEmpty || placed[whole.count].start > row)
                if whole.count > 1, let last = whole.last { #expect(abs(last.end - row) < 0.001) }
            }
        }
    }

    @Test func theShortFadeStaysInsideAChipsOwnEdge() {
        // a chip's name starts 11 in from its edge
        #expect(CardLayout.chipEdge < 11)
        #expect(ChipRest(spread: 0, fade: CardLayout.chipEdge).margin == 0)
    }

    @Test func aButtonIsDrawnNoTallerThanItsPlaceToTap() {
        #expect(CardLayout.button <= CardLayout.control)
    }

    @Test func withNoKeyboardTheCardRestsOverTheHomeIndicator() {
        // the strip under the Home indicator is already deeper than the gap
        #expect(CardLayout.bottomGap(safeAreaBottom: 34) == 0)
        #expect(CardLayout.bottomGap(safeAreaBottom: 21) == 0)
    }

    @Test func onAScreenWithNoStripTheCardKeepsItsGapFromTheEdge() {
        #expect(CardLayout.bottomGap(safeAreaBottom: 0) == CardLayout.inset)
        // a shallow strip counts toward the gap, and a negative inset is no strip at all
        #expect(CardLayout.bottomGap(safeAreaBottom: 5) == CardLayout.inset - 5)
        #expect(CardLayout.bottomGap(safeAreaBottom: -3) == CardLayout.inset)
    }

    @Test func theCardNeverStandsFurtherOffThanItsGap() {
        for bottom in stride(from: CGFloat(0), through: 400, by: 7) {
            let gap = CardLayout.bottomGap(safeAreaBottom: bottom)
            #expect(gap >= 0 && gap <= CardLayout.inset)
        }
    }

    @Test func aLongPullClosesTheCard() {
        #expect(CardLayout.pullCloses(moved: 91, heading: 91))
        #expect(CardLayout.pullCloses(moved: 200, heading: 180))
    }

    @Test func aShortFlickClosesTheCard() {
        #expect(CardLayout.pullCloses(moved: 30, heading: 320))
    }

    @Test func aSmallPullSpringsBack() {
        #expect(!CardLayout.pullCloses(moved: 40, heading: 120))
        #expect(!CardLayout.pullCloses(moved: 90, heading: 240))
    }

    @Test func aPullUpwardNeverClosesTheCard() {
        #expect(!CardLayout.pullCloses(moved: 0, heading: 500))
        #expect(!CardLayout.pullCloses(moved: -120, heading: -400))
        #expect(!CardLayout.pullCloses(moved: -5, heading: 300))
    }

    @Test func everyRowOfIconsAndColoursIsFull() {
        for largeText in [false, true] {
            let across = CardLayout.swatchColumns(largeText: largeText)
            #expect(FolderIcon.allCases.count % across == 0)
            #expect(FolderColor.allCases.count % across == 0)
        }
    }

    @Test func theColoursAreOneRowAtOrdinaryTextSizes() {
        #expect(CardLayout.swatchColumns(largeText: false) == FolderColor.allCases.count)
    }

    @Test func aSettingsPageIsReadByItsWord() {
        #expect(SettingsPage(setting: "computer") == .computer)
        #expect(SettingsPage(setting: "language") == .language)
        #expect(SettingsPage(setting: "Computer") == .computer)
    }

    @Test func anUnknownWordIsNoSettingsPage() {
        #expect(SettingsPage(setting: nil) == nil)
        #expect(SettingsPage(setting: "") == nil)
        #expect(SettingsPage(setting: "storage") == nil)
    }
}
