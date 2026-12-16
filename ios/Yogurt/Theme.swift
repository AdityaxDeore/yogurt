import SwiftUI
import UIKit

/// Desktop Yogurt's tokens (app/src/renderer/src/styles.css, the main window's `:root:not(.widget)` palette and its dark
/// twin), so the phone reads as the same app.
enum Theme {
    static let bg = dynamic(0xFAFAFA, 0x1B1B1D)
    static let chrome = dynamic(0xF3F3F3, 0x242425)
    static let card = dynamic(0xF0F0F1, 0x242426)
    static let float = dynamic(0xFFFFFF, 0x29292B)
    static let ink = dynamic(0x292929, 0xE7E6EB)
    static let muted = dynamic(0x68686D, 0xA7A4AD)
    /// a step quieter than muted: tabs not chosen, small markers
    static let faint = dynamic(0x9B9BA1, 0x77757D)
    static let heading = dynamic(0x292929, 0xE7E6EB)
    /// a meeting's title in a list: full ink in light, a step softer than ink on the dark page, where a column of
    /// bright titles glares
    static let rowInk = dynamic(0x292929, 0xD9D7DE)
    /// the written summary, a step softer than ink
    static let written = dynamic(0x505050, 0xC6C3CC)
    static let line = dynamic(0xE0E0E0, 0x343436)
    static let accent = dynamic(0x6F00FF, 0xB780FF)
    /// the lit top of the Record bar and Stop
    static let accentHi = dynamic(0x9443FF, 0xD2B0FF)
    static let accentSoft = dynamic(0xF1E6FF, 0x2C164A)
    static let onAccent = dynamic(0xFFFFFF, 0x1B1B1D)
    static let control = dynamic(0xECECEC, 0x333335)
    static let rowPressed = dynamic(0xF0F0F1, 0x262628)
    static let live = dynamic(0x416D48, 0xAED4B5)
    static let danger = dynamic(0xB63C4D, 0xF098A5)

    /// Record and Stop: lighter at the top, the accent below.
    static var accentFill: LinearGradient {
        LinearGradient(colors: [accentHi, accent], startPoint: .top, endPoint: .bottom)
    }

    /// How far a line of the live transcript steps back as newer ones arrive: the newest is 0. After three steps a
    /// line is gone, so the newest words stand in clear space (scrolling up shows every line in full ink again).
    /// A line is one line as drawn on the screen, however the words were delivered. Between two whole steps (while a
    /// step is animating) the value is between theirs.
    static func liveLineOpacity(age: Double) -> Double {
        let steps: [Double] = [1, 0.5, 0.28, 0.14, 0]
        if age <= 0 { return 1 }
        if age >= Double(steps.count - 1) { return 0 }
        let below = Int(age)
        let part = age - Double(below)
        return steps[below] + (steps[below + 1] - steps[below]) * part
    }

    enum Radius {
        /// soft boxes, like a note's Next steps
        static let box: CGFloat = 20
        /// small labels, like a folder's name
        static let pill: CGFloat = 8
    }

    enum Size {
        /// round buttons at the top of a screen
        static let roundButton: CGFloat = 40
        /// round buttons at the thumb: Ask, Pause, My notes
        static let largeRoundButton: CGFloat = 52
        static let recordBar: CGFloat = 56
        static let stop: CGFloat = 76
    }

    /// Text styles, so every size follows the person's text size setting.
    enum Typo {
        static var screenTitle: Font { Font.largeTitle.weight(.bold) }
        static var noteTitle: Font { Font.title.weight(.bold) }
        static var dayHeader: Font { Font.footnote.weight(.semibold) }
        static var dayDetail: Font { Font.caption }
        static var rowTitle: Font { Font.body.weight(.medium) }
        static var meta: Font { Font.footnote }
        static var status: Font { Font.caption.weight(.semibold) }
        static var sectionTitle: Font { Font.body.weight(.bold) }
        /// the words as they are heard on the recording screen
        static var liveLine: Font { Font.title3.weight(.medium) }
        static var buttonCaption: Font { Font.caption.weight(.medium) }
    }

    private static func dynamic(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light) })
    }
}

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

/// A full-width purple button, like desktop's primary buttons.
struct PrimaryButtonStyle: ButtonStyle {
    var background: Color = Theme.accent
    var foreground: Color = Theme.onAccent
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .foregroundStyle(enabled ? foreground : Theme.accent)
            .padding(.horizontal, 22)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(enabled ? background : Theme.accentSoft, in: Capsule())
            .opacity(configuration.isPressed ? 0.85 : 1)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// The wide purple Record bar at the foot of Home.
struct RecordBarStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(Theme.onAccent)
            .padding(.horizontal, 22)
            .frame(maxWidth: .infinity, minHeight: Theme.Size.recordBar)
            .background(Theme.accentFill, in: Capsule())
            .shadow(color: Theme.accent.opacity(0.3), radius: 10, y: 8)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// A label's or a title's words at the text size asked for, wrapping between words and never inside one. When its
/// longest word is wider than the line (very large text, a long language) it steps down to the largest text size at
/// which every word stays whole, and no further: the longest word alone decides the size, however many lines the
/// words then take. It takes the whole width it is offered.
///
/// At very large text iOS hyphenates wrapped text to fill its lines, also when every word would fit. So at those
/// sizes the words are set one by one in lines (`WordFlow`), where the only place a line can end is between two
/// words. At ordinary sizes it is plain text, as it always was.
///
/// `paragraph` is for running text: it stays plain text (the system may hyphenate it), but still steps down when a
/// word with its punctuation is wider than the line, so no word is cut between two letters and no comma is left to
/// start a line.
struct WholeWords: View {
    let text: String
    var alignment: Alignment = .leading
    var paragraph = false
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if WholeWords.breaksAnywhere(text) {
            words
        } else {
            ViewThatFits(in: .horizontal) {
                sized
                sized.dynamicTypeSize(...DynamicTypeSize.accessibility4)
                sized.dynamicTypeSize(...DynamicTypeSize.accessibility3)
                sized.dynamicTypeSize(...DynamicTypeSize.accessibility2)
                sized.dynamicTypeSize(...DynamicTypeSize.accessibility1)
                sized.dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                words.dynamicTypeSize(...DynamicTypeSize.xLarge)
            }
        }
    }

    private var words: some View {
        Text(text)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: alignment)
    }

    /// One form of the label at whatever text size it is given. To the layout it is as wide as its longest word,
    /// which is what decides whether that size can be used.
    @ViewBuilder private var sized: some View {
        if typeSize.isAccessibilitySize && !paragraph {
            flowed
        } else {
            measured
        }
    }

    private var parts: [String] {
        text.split(whereSeparator: { $0 == " " || $0 == "\n" }).map(String.init)
    }

    /// The words set one by one in lines. VoiceOver reads them as the one label they are.
    private var flowed: some View {
        let list = parts
        return WordFlow(centered: alignment == .center) {
            // never seen: the difference in their widths is the space between two words
            Text(verbatim: "n n").hidden()
            Text(verbatim: "nn").hidden()
            ForEach(list.indices, id: \.self) { k in
                Text(verbatim: list[k])
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: text))
        .frame(maxWidth: .infinity, alignment: alignment)
    }

    /// Plain text, with each word alone laid out unseen above it: to the layout this is as wide as its longest word.
    /// Drawn, it is the words across the whole line.
    private var measured: some View {
        let list = parts
        return VStack(spacing: 0) {
            ForEach(list.indices, id: \.self) { k in
                Text(verbatim: list[k])
                    .lineLimit(1)
                    .fixedSize()
                    .frame(height: 0)
                    .hidden()
            }
            Text(text)
                .fixedSize(horizontal: false, vertical: true)
                .frame(minWidth: 0, idealWidth: 0, maxWidth: .infinity, alignment: alignment)
        }
    }

    /// Thai, Chinese, Japanese and Korean wrap between characters and are never hyphenated: nothing to guard.
    private static func breaksAnywhere(_ text: String) -> Bool {
        text.unicodeScalars.contains { scalar in
            (scalar.value >= 0x0E00 && scalar.value <= 0x0E7F) || scalar.value >= 0x2E80
        }
    }
}

/// Words in lines: every subview after the first two is one word, and a new line starts when the next word does not
/// fit, so a line can only end between two words. Asked how wide it would like to be, it answers with its widest
/// word. The first two subviews are never seen: "n n" and "nn", whose difference in width is the space between two
/// words in the font in use.
private struct WordFlow: Layout {
    var centered = false

    private struct Line {
        var words: [Int] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let room = lineWidth(proposal, subviews)
        let lines = wrap(subviews, sizes: measure(subviews, room: room), room: room, gap: gap(subviews))
        var width: CGFloat = 0
        var height: CGFloat = 0
        for line in lines {
            width = max(width, line.width)
            height += line.height
        }
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let room = bounds.width
        let sizes = measure(subviews, room: room)
        let space = gap(subviews)
        let lines = wrap(subviews, sizes: sizes, room: room, gap: space)
        // the two that are only measured still need a place
        for k in subviews.indices.prefix(2) {
            subviews[k].place(at: bounds.origin, anchor: .topLeading, proposal: .unspecified)
        }
        var y = bounds.minY
        for line in lines {
            var x = bounds.minX + (centered ? max(bounds.width - line.width, 0) / 2 : 0)
            for k in line.words {
                let size = sizes[k]
                subviews[k].place(at: CGPoint(x: x, y: y), anchor: .topLeading,
                                  proposal: ProposedViewSize(width: size.width, height: size.height))
                x += size.width + space
            }
            y += line.height
        }
    }

    /// The width a line may have: what is offered, or with nothing offered the widest word.
    private func lineWidth(_ proposal: ProposedViewSize, _ subviews: Subviews) -> CGFloat {
        if let offered = proposal.width { return offered }
        var widest: CGFloat = 0
        for k in subviews.indices.dropFirst(2) {
            widest = max(widest, subviews[k].sizeThatFits(.unspecified).width)
        }
        return widest
    }

    private func gap(_ subviews: Subviews) -> CGFloat {
        guard subviews.count >= 2 else { return 0 }
        let apart = subviews[0].sizeThatFits(.unspecified).width
        let together = subviews[1].sizeThatFits(.unspecified).width
        return max(apart - together, 0)
    }

    /// Each subview's size on one line; a word wider than the line even alone gets the line, and breaks inside it.
    private func measure(_ subviews: Subviews, room: CGFloat) -> [CGSize] {
        var sizes: [CGSize] = []
        for k in subviews.indices {
            let whole = subviews[k].sizeThatFits(.unspecified)
            if whole.width > room + 0.5 {
                sizes.append(subviews[k].sizeThatFits(ProposedViewSize(width: room, height: nil)))
            } else {
                sizes.append(whole)
            }
        }
        return sizes
    }

    private func wrap(_ subviews: Subviews, sizes: [CGSize], room: CGFloat, gap: CGFloat) -> [Line] {
        var lines: [Line] = []
        var line = Line()
        for k in subviews.indices.dropFirst(2) {
            let size = sizes[k]
            if !line.words.isEmpty && line.width + gap + size.width > room + 0.5 {
                lines.append(line)
                line = Line()
            }
            line.width += (line.words.isEmpty ? 0 : gap) + size.width
            line.height = max(line.height, size.height)
            line.words.append(k)
        }
        if !line.words.isEmpty { lines.append(line) }
        return lines
    }
}

/// How things stand, as a sentence whose parts are joined by a middle dot ("Connected to MacBook · Synced just now"):
/// on one line when it fits; else each part on a line of its own with no dot, wrapping between words and never inside
/// one. For very large text; at ordinary sizes the sentence is set as plain text.
struct StatusLines: View {
    let text: String

    var body: some View {
        let parts = text.components(separatedBy: " · ")
        ViewThatFits(in: .horizontal) {
            Text(text).lineLimit(1).fixedSize()
            VStack(alignment: .leading, spacing: 2) {
                ForEach(parts.indices, id: \.self) { k in
                    WholeWords(text: parts[k])
                }
            }
        }
    }
}

/// One symbol on a round floating surface: the look of the search, settings and Ask buttons.
struct RoundIcon: View {
    let symbol: String
    var size: CGFloat = Theme.Size.roundButton

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size > 44 ? 21 : 18, weight: .medium))
            .foregroundStyle(Theme.ink)
            .frame(width: size, height: size)
            .background(Theme.float, in: Circle())
            .softShadow()
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
    }
}

/// A round floating button with one symbol; VoiceOver reads the label.
struct RoundIconButton: View {
    let symbol: String
    let label: String
    var size: CGFloat = Theme.Size.roundButton
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            RoundIcon(symbol: symbol, size: size)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

extension View {
    /// The soft lift under floating buttons and bars.
    func softShadow() -> some View {
        shadow(color: Color.black.opacity(0.05), radius: 1, x: 0, y: 1)
            .shadow(color: Color.black.opacity(0.07), radius: 9, x: 0, y: 6)
    }
}

/// A list row that darkens a little while pressed, the phone's version of desktop's row hover.
struct RowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(Rectangle())
            .background(configuration.isPressed ? Theme.rowPressed : .clear, in: RoundedRectangle(cornerRadius: 10))
    }
}

/// One equal-width choice in the meeting and recording tab rows.
struct MeetingTabStyle: ButtonStyle {
    let selected: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(selected ? .semibold : .regular))
            .foregroundStyle(selected ? Theme.ink : Theme.muted)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 6)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(selected ? Theme.float : .clear, in: RoundedRectangle(cornerRadius: 11))
            .contentShape(Rectangle())
    }
}

/// One choice in a note's Summary, Transcript and My notes switch: plain words, in one weight whether chosen or not,
/// so choosing one never changes a width. The note draws the line under the one showing.
struct UnderlineTabStyle: ButtonStyle {
    let selected: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(selected ? Theme.ink : Theme.muted)
            .multilineTextAlignment(.leading)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

/// An inline sheet heading that can wrap at larger text sizes. At very large text a title that does not fit on one
/// line beside the button gets a line of its own under it, across the sheet, with every word whole.
struct SheetHeader: View {
    let title: String
    var dismissLabel = S.done
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 12) {
                        Text(title)
                            .font(.body.weight(.semibold))
                            .foregroundStyle(Theme.heading)
                            .lineLimit(1)
                            .fixedSize()
                            .accessibilityAddTraits(.isHeader)
                        Spacer(minLength: 0)
                        done
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(spacing: 0) {
                            Spacer(minLength: 0)
                            done
                        }
                        WholeWords(text: title)
                            .font(.body.weight(.semibold))
                            .foregroundStyle(Theme.heading)
                            .accessibilityAddTraits(.isHeader)
                    }
                }
            } else {
                HStack(spacing: 12) {
                    Text(title)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Theme.heading)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityAddTraits(.isHeader)
                    done.layoutPriority(1)
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 4)
        .background(Theme.bg)
    }

    /// The way out of a sheet, in plain ink: closing is never the screen's one thing to do, so it is not the accent.
    private var done: some View {
        Button { dismiss() } label: {
            Text(dismissLabel)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Theme.ink)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
