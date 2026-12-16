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

/// A label's words at the text size asked for, wrapping between words and never inside one. When its longest word is
/// wider than the line (very large text, a long language) the label steps down to the largest text size at which
/// every word stays whole, instead of being broken with a hyphen. It takes the whole width it is offered.
struct WholeWords: View {
    let text: String
    var alignment: Alignment = .leading

    var body: some View {
        if WholeWords.breaksAnywhere(text) {
            words
        } else {
            ViewThatFits(in: .horizontal) {
                measured
                measured.dynamicTypeSize(...DynamicTypeSize.accessibility4)
                measured.dynamicTypeSize(...DynamicTypeSize.accessibility3)
                measured.dynamicTypeSize(...DynamicTypeSize.accessibility2)
                measured.dynamicTypeSize(...DynamicTypeSize.accessibility1)
                measured.dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                words.dynamicTypeSize(...DynamicTypeSize.xLarge)
            }
        }
    }

    private var words: some View {
        Text(text)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: alignment)
    }

    /// The words, with each word alone laid out unseen above them: to the layout this is as wide as its longest word,
    /// which is what decides whether a text size can be used. Drawn, it is the words across the whole line.
    private var measured: some View {
        let parts = text.split(whereSeparator: { $0 == " " || $0 == "\n" }).map(String.init)
        return VStack(spacing: 0) {
            ForEach(parts.indices, id: \.self) { k in
                Text(verbatim: parts[k])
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

    private var done: some View {
        Button { dismiss() } label: {
            Text(dismissLabel)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Theme.accent)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
