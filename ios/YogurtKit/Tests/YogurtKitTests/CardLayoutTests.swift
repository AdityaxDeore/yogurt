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
