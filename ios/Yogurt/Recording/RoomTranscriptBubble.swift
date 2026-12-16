import SwiftUI
import YogurtKit

struct RoomTranscriptBubble: View {
    let bubble: RoomBubble
    var marked = false
    var play: (() -> Void)?
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if bubble.showsTime {
                Text(Format.offset(bubble.startMs))
                    .font(.caption.monospacedDigit()).foregroundStyle(Theme.muted)
                    .accessibilityHidden(true)
            }
            if let play {
                Button(action: play) {
                    contents.contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(spoken)
            } else {
                contents
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(spoken)
            }
        }
        .frame(maxWidth: typeSize.isAccessibilitySize ? .infinity : 560, alignment: .leading)
        .padding(.trailing, typeSize.isAccessibilitySize ? 0 : 48)
        .padding(.top, bubble.showsTime && bubble.id != 0 ? 3 : 0)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var spoken: Text {
        let time = Duration.seconds(max(0, bubble.startMs) / 1000).formatted(.units(width: .wide))
        let words = [bubble.text, bubble.liveText].filter { !$0.isEmpty }.joined(separator: " ")
        return Text(verbatim: "\(time), \(words)")
    }

    private var contents: some View {
        Group {
            if bubble.liveText.isEmpty {
                Text(verbatim: bubble.text).textSelection(.enabled)
            } else {
                LiveBubbleText(settled: bubble.text, partial: bubble.liveText)
            }
        }
        .font(.body)
        .foregroundStyle(Theme.ink)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 10).padding(.vertical, 5)
        .frame(minWidth: 44, minHeight: 44, alignment: .leading)
        .background(marked ? Theme.accentSoft : Theme.control, in: RoundedRectangle(cornerRadius: 9))
    }
}

/// One stretch of the live transcript on the recording screen: the words themselves, with no bubble. The newest line
/// on the screen is in full ink and the three above it step back; anything older is not drawn. Lines are counted as
/// they are drawn, so one long stretch that wraps fades the same way as many short ones. Words still being heard are
/// lighter and fade in, as in a bubble.
struct LiveTranscriptLine: View {
    let bubble: RoomBubble
    /// how many drawn lines of newer words sit under this stretch; nil shows every line in full ink (reading back)
    let linesBelow: Int?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let below = linesBelow.map { Double($0) }
        Group {
            if bubble.liveText.isEmpty {
                Text(verbatim: bubble.text)
                    .textRenderer(LiveInk(date: .distantPast, still: true, below: below ?? 0, fades: below != nil))
            } else {
                LiveBubbleText(settled: bubble.text, partial: bubble.liveText, linesBelow: below)
            }
        }
        .font(Theme.Typo.liveLine)
        .tracking(-0.4)
        .foregroundStyle(Theme.ink)
        .lineSpacing(LiveTranscriptLine.lineSpacing)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.5), value: linesBelow)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }

    private var spoken: Text {
        let words = [bubble.text, bubble.liveText].filter { !$0.isEmpty }.joined(separator: " ")
        return Text(verbatim: words)
    }

    static let lineSpacing: CGFloat = 3

    /// One line of this text alone, for measuring how tall a line is at the current text size.
    static var measure: some View {
        Text(verbatim: "Ag")
            .font(Theme.Typo.liveLine)
            .tracking(-0.4)
            .lineLimit(1)
            .fixedSize()
    }

    /// How many lines a stretch of this height holds, given the height of one line.
    static func lines(height: CGFloat, oneLine: CGFloat) -> Int {
        guard oneLine > 0, height > 0 else { return 1 }
        return max(1, Int(((height + lineSpacing) / (oneLine + lineSpacing)).rounded()))
    }
}

private struct LiveBubbleText: View {
    let settled: String
    let partial: String
    /// on the recording screen: drawn lines of newer words under this text (nil: no line steps back)
    var linesBelow: Double? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var arrivals = LiveWordArrivals()

    var body: some View {
        let content = inlineText
        let below = linesBelow
        TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { tick in
            content.textRenderer(LiveInk(date: tick.date, still: reduceMotion, below: below ?? 0, fades: below != nil))
        }
        .onChange(of: partial, initial: true) { _, words in arrivals.update(words, at: .now) }
    }

    private var inlineText: Text {
        // Render this snapshot immediately; onChange retains arrival times for the next update.
        var current = arrivals
        current.update(partial, at: .now)
        var result = Text(verbatim: settled.isEmpty ? "" : settled + " ")
        for word in current.words {
            let fragment = Text(verbatim: word.text).foregroundStyle(Theme.muted).customAttribute(Arrival(date: word.arrived))
            result = Text("\(result)\(fragment)")
        }
        let dots = Text(Image(systemName: "ellipsis")).customAttribute(Dots())
        return Text("\(result) \(dots)")
    }
}

private struct Arrival: TextAttribute { let date: Date }
private struct Dots: TextAttribute {}

/// The inline symbol reserves space for all three dots, including when the words wrap. A word being heard fades in
/// and rises a few points into its place. On the recording screen each drawn line also steps back by how many lines
/// of words are under it, here and in newer text, and a line more than three back is not drawn.
private struct LiveInk: TextRenderer {
    let date: Date
    let still: Bool
    /// drawn lines of newer words under this text
    var below: Double = 0
    /// false: every line in full ink
    var fades = false
    var animatableData: Double {
        get { below }
        set { below = newValue }
    }
    private let fade = UnitCurve.bezier(startControlPoint: .init(x: 0.23, y: 1), endControlPoint: .init(x: 0.32, y: 1))
    /// how far below its place a word starts
    private static let rise: CGFloat = 4
    /// room under the last line for a word that is still rising
    var displayPadding: EdgeInsets { EdgeInsets(top: 0, leading: 0, bottom: LiveInk.rise, trailing: 0) }

    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        // lines holding words, counted from the last: a line with only the dots on it is not a line of words
        var worded: [Bool] = []
        for line in layout {
            var words = false
            for run in line where run[Dots.self] == nil { words = true }
            worded.append(words)
        }
        var under = worded.filter { $0 }.count
        var index = 0
        for line in layout {
            let holdsWords = worded[index]
            index += 1
            if holdsWords { under -= 1 }
            let shown = fades ? Theme.liveLineOpacity(age: below + Double(under)) : 1
            if shown <= 0 { continue }
            for run in line {
                if run[Dots.self] != nil {
                    let rect = run.typographicBounds.rect
                    let diameter = min(4, rect.width / 4.5)
                    for i in 0..<3 {
                        let phase = (date.timeIntervalSinceReferenceDate - Double(i) * 0.2).truncatingRemainder(dividingBy: 1.2)
                        let pulse = max(0, 1 - abs(phase - 0.48) / 0.48)
                        let opacity = still ? 0.6 : 0.3 + 0.7 * UnitCurve.easeInOut.value(at: pulse)
                        let x = rect.midX + CGFloat(i - 1) * 1.75 * diameter
                        let dot = CGRect(x: x - diameter / 2, y: rect.midY - diameter / 2, width: diameter, height: diameter)
                        context.fill(Path(ellipseIn: dot), with: .color(Theme.muted.opacity(opacity * shown)))
                    }
                } else {
                    var ink = context
                    ink.opacity = shown
                    if !still, let arrival = run[Arrival.self] {
                        let progress = min(1, max(0, date.timeIntervalSince(arrival.date) / 0.18))
                        let landed = fade.value(at: progress)
                        ink.opacity = shown * landed
                        ink.translateBy(x: 0, y: LiveInk.rise * CGFloat(1 - landed))
                    }
                    ink.draw(run)
                }
            }
        }
    }
}
