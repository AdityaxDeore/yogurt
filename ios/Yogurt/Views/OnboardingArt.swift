import SwiftUI
import YogurtKit

// Every step after the first has a picture made of the app's own parts: the lit shape (microphone), a small recording
// screen (speech), this iPhone and the computer (computer) and a small Home (ready). The copy explains them to
// VoiceOver.
enum OnboardingArtKind: Equatable {
    case microphone, speech
    /// the connected computer's name; nil before one is connected
    case computer(String?)
    case ready
}

struct OnboardingArt: View {
    let kind: OnboardingArtKind

    var body: some View {
        Group {
            switch kind {
            case .microphone: MicArt()
            case .speech: SpeechArt()
            case .computer(let name): LinkArt(name: name)
            case .ready: ReadyArt()
            }
        }
        // pictures, not text to read: they keep their proportions when the text size goes up
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A small picture of one of the app's screens: a floating sheet with the screen's own parts in it.
private struct MiniScreen<Content: View>: View {
    private let height: CGFloat
    private let content: Content

    init(height: CGFloat = 300, @ViewBuilder content: () -> Content) {
        self.height = height
        self.content = content()
    }

    var body: some View {
        let outline = RoundedRectangle(cornerRadius: 32, style: .continuous)
        content
            .frame(maxWidth: 300)
            .frame(height: height)
            .background(Theme.float, in: outline)
            .clipShape(outline)
            .overlay { outline.stroke(Theme.line, lineWidth: 1) }
            .softShadow()
    }
}

/// The recording screen's wash, for the first screen: the accent rising from the foot, breathing slowly as if someone
/// were talking quietly. Still with Reduce Motion, and away from the screen (the wash itself sees to both).
struct OnboardingWash: View {
    @State private var level = SpeechWave.Sample()

    var body: some View {
        RecordingWash(level: { level }, still: false)
            .task {
                do {
                    while !Task.isCancelled {
                        for sample in OnboardingSpeechLevels.phrase() {
                            try Task.checkCancellation()
                            // quieter than a voice at the microphone: the wash only breathes
                            level = .init(db: sample.level * 36 - 60, at: Date().timeIntervalSinceReferenceDate)
                            try await Task.sleep(for: .milliseconds(sample.milliseconds))
                        }
                    }
                } catch is CancellationError { return }
                catch { level = .init() }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// The microphone step: the recording screen's lit shape with its halo, which swells as if someone were speaking.
/// Still with Reduce Motion (the halo itself sees to that).
private struct MicArt: View {
    @State private var level = SpeechWave.Sample()
    private let size: CGFloat = 112

    var body: some View {
        Image(systemName: "mic.fill")
            .font(.system(size: 36, weight: .medium))
            .foregroundStyle(Theme.onAccent)
            .frame(width: size, height: size)
            .background { StopFace(size: size) }
            .background {
                StopGlow(level: { level }, still: false)
                    .frame(width: size * 1.4, height: size * 1.4)
            }
            .frame(width: size * 1.4, height: size * 1.4)
            .task {
                do {
                    while !Task.isCancelled {
                        for sample in OnboardingSpeechLevels.phrase() {
                            try Task.checkCancellation()
                            level = .init(db: sample.level * 60 - 60, at: Date().timeIntervalSinceReferenceDate)
                            try await Task.sleep(for: .milliseconds(sample.milliseconds))
                        }
                    }
                } catch is CancellationError { return }
                catch { level = .init() }
            }
    }
}

/// The speech step: a small recording screen. Two lines arrive word by word, set as the live words are there (the
/// newest in full ink, the one before it stepped back), over the wash and above the lit shape with its halo, which
/// move as if someone were speaking. With Reduce Motion both lines are simply there and nothing moves.
private struct SpeechArt: View {
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var text = ["", ""]
    @State private var level = SpeechWave.Sample()
    private let stop: CGFloat = 60

    var body: some View {
        MiniScreen {
            VStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 12) {
                    line(example: S.artLine1, text: text[0], newest: !still && text[1].isEmpty)
                    line(example: S.artLine2, text: text[1], newest: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .animation(still ? nil : .easeOut(duration: 0.5), value: text[1].isEmpty)
                Spacer(minLength: 12)
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(Theme.onAccent)
                    .frame(width: stop * 0.29, height: stop * 0.29)
                    .frame(width: stop, height: stop)
                    .background { StopFace(size: stop) }
                    .background {
                        StopGlow(level: { level }, still: false)
                            .frame(width: stop * 1.4, height: stop * 1.4)
                    }
                    .frame(width: stop * 1.4, height: stop * 1.4)
            }
            .padding(.horizontal, 22)
            .padding(.top, 24)
            .padding(.bottom, 14)
            .background { RecordingWash(level: { level }, still: false) }
        }
        .task(id: still) {
            text = ["", ""]
            guard !still else { return }
            do {
                try await Task.sleep(for: .milliseconds(600))
                for (row, example) in [S.artLine1, S.artLine2].enumerated() {
                    for prefix in OnboardingTranscript.prefixes(example) {
                        try Task.checkCancellation()
                        text[row] = prefix
                        try await Task.sleep(for: .milliseconds(320))
                    }
                    try await Task.sleep(for: .milliseconds(800))
                }
            } catch is CancellationError { return }
            catch { text = [S.artLine1, S.artLine2] }
        }
        .task {
            do {
                while !Task.isCancelled {
                    for sample in OnboardingSpeechLevels.phrase() {
                        try Task.checkCancellation()
                        level = .init(db: sample.level * 60 - 60, at: Date().timeIntervalSinceReferenceDate)
                        try await Task.sleep(for: .milliseconds(sample.milliseconds))
                    }
                }
            } catch is CancellationError { return }
            catch { level = .init() }
        }
    }

    private func line(example: String, text: String, newest: Bool) -> some View {
        // Reserve each finished line so wrapping words cannot move the other line or the shape under them.
        words(example)
            .hidden()
            .overlay(alignment: .topLeading) {
                words(still ? example : text)
                    .opacity(Theme.liveLineOpacity(age: newest ? 0 : 1))
            }
    }

    private func words(_ text: String) -> some View {
        Text(verbatim: text)
            .font(Theme.Typo.liveLine)
            .tracking(-0.4)
            .foregroundStyle(Theme.ink)
            .lineSpacing(3)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The computer step: this iPhone and the computer side by side, each in the app's soft shape with its name under it.
/// Before they are connected the computer is only an outline, with the two ways things will travel between them.
/// Once they are, the computer is lit as Record is, with a green tick and its own name, and dots run from one to the
/// other. With Reduce Motion the dots are simply there.
private struct LinkArt: View {
    let name: String?
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var beat = 0
    private let size: CGFloat = 104

    private var linked: Bool { name != nil }

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            device("iphone", label: S.askThisPhone, lit: false, there: true)
            between
                .frame(width: 44, height: size)
            device("laptopcomputer", label: name ?? S.computer, lit: linked, there: linked)
        }
        .animation(.easeOut(duration: 0.35), value: linked)
        .task(id: linked && !still) {
            beat = 0
            guard linked, !still else { return }
            do {
                while !Task.isCancelled {
                    try await Task.sleep(for: .milliseconds(420))
                    // three dots in turn, then a rest
                    beat = (beat + 1) % 4
                }
            } catch { return }
        }
    }

    @ViewBuilder private var between: some View {
        if linked {
            HStack(spacing: 7) {
                ForEach(0..<3, id: \.self) { k in
                    Circle()
                        .fill(Theme.accent)
                        .frame(width: 7, height: 7)
                        .opacity(still ? 0.8 : beat == k ? 1 : 0.3)
                }
            }
            .animation(still ? nil : .easeInOut(duration: 0.3), value: beat)
        } else {
            Image(systemName: "arrow.left.arrow.right")
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(Theme.faint)
        }
    }

    private func device(_ symbol: String, label: String, lit: Bool, there: Bool) -> some View {
        VStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 36, weight: .regular))
                .foregroundStyle(lit ? Theme.onAccent : there ? Theme.ink : Theme.faint)
                .frame(width: size, height: size)
                .background { shape(lit: lit, there: there) }
                .overlay(alignment: .bottomTrailing) {
                    if lit {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 26, weight: .semibold))
                            .foregroundStyle(Theme.live)
                            .background(Theme.bg, in: Circle())
                            .offset(x: 2, y: 2)
                            .transition(.opacity)
                    }
                }
            Text(label)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(there ? Theme.written : Theme.muted)
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .frame(width: size + 20)
        }
    }

    @ViewBuilder private func shape(lit: Bool, there: Bool) -> some View {
        if lit {
            StopFace(size: size)
        } else if there {
            StopBlob().fill(Theme.card)
        } else {
            StopBlob().stroke(Theme.faint, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [4, 6]))
        }
    }
}

/// The last step: a small Home. Today's meetings arrive one after another, set as Home sets them, over the Record bar
/// at the foot. With Reduce Motion they are simply there.
private struct ReadyArt: View {
    private struct Row: Sendable {
        let title: String
        let meta: String
    }

    @Environment(\.accessibilityReduceMotion) private var still
    @State private var shown = 0

    /// Words the app already has in every language, with times set the way Home sets them.
    private var rows: [Row] {
        let day = Calendar.current.startOfDay(for: Date())
        func meta(_ hour: Double, _ minutes: Int) -> String {
            Format.time(day.addingTimeInterval(hour * 3600)) + " · " + S.minutes(minutes)
        }
        return [Row(title: S.meeting, meta: meta(9.5, 45)),
                Row(title: S.voiceNote, meta: meta(11.25, 3)),
                Row(title: S.personalNotes, meta: meta(14, 20))]
    }

    var body: some View {
        let list = rows
        let count = list.count
        MiniScreen(height: 310) {
            VStack(alignment: .leading, spacing: 0) {
                Text(S.today)
                    .font(Theme.Typo.dayHeader)
                    .foregroundStyle(Theme.muted)
                    .padding(.bottom, 4)
                ForEach(0..<list.count, id: \.self) { k in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(list[k].title)
                            .font(Theme.Typo.rowTitle)
                            .foregroundStyle(Theme.rowInk)
                            .lineLimit(1)
                        Text(list[k].meta)
                            .font(Theme.Typo.meta)
                            .foregroundStyle(Theme.muted)
                            .lineLimit(1)
                    }
                    .padding(.vertical, 9)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .opacity(k < shown ? 1 : 0)
                    .offset(y: k < shown ? 0 : 10)
                }
                Spacer(minLength: 10)
                HStack(spacing: 8) {
                    RecordingMark(size: 20, ink: Theme.onAccent)
                    Text(S.record)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.onAccent)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(Theme.accentFill, in: Capsule())
                .shadow(color: Theme.accent.opacity(0.3), radius: 8, x: 0, y: 6)
            }
            .padding(.horizontal, 20)
            .padding(.top, 22)
            .padding(.bottom, 18)
        }
        .animation(still ? nil : .easeOut(duration: 0.4), value: shown)
        .task(id: still) {
            shown = still ? count : 0
            guard !still else { return }
            do {
                try await Task.sleep(for: .milliseconds(500))
                for k in 1...count {
                    try Task.checkCancellation()
                    shown = k
                    try await Task.sleep(for: .milliseconds(380))
                }
            } catch { return }
        }
    }
}

/// Use the recording transcript's word boundaries, including languages without spaces.
enum OnboardingTranscript {
    static func prefixes(_ text: String) -> [String] {
        var arrivals = LiveWordArrivals()
        arrivals.update(text, at: .distantPast)
        var prefix = ""
        return arrivals.words.map { prefix += $0.text; return prefix }
    }
}

/// Uneven syllables at 4–6 Hz, separated by word gaps and a longer breath between phrases.
enum OnboardingSpeechLevels {
    static func phrase() -> [(level: Double, milliseconds: Int)] {
        var samples: [(level: Double, milliseconds: Int)] = []
        for _ in 0..<Int.random(in: 3...6) {
            for _ in 0..<Int.random(in: 1...4) {
                let beat = Int.random(in: 170...250)
                let attack = Int.random(in: 65...105)
                samples.append((Double.random(in: 0.3...1), attack))
                samples.append((Double.random(in: 0.01...0.09), beat - attack))
            }
            samples.append((0, Int.random(in: 130...280)))
        }
        samples.append((0, Int.random(in: 650...1_400)))
        return samples
    }
}
