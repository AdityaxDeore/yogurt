import SwiftUI
import YogurtKit

// The recording screen's own lit shape and live words, at their normal size. The copy explains them to VoiceOver.
enum OnboardingArtKind { case microphone, speech }

struct OnboardingArt: View {
    let kind: OnboardingArtKind

    var body: some View {
        Group {
            switch kind {
            case .microphone: MicArt()
            case .speech: SpeechArt()
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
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

/// The speech step: two lines arriving word by word, set as the live words are on the recording screen. The newest
/// line is in full ink and the one before it steps back. With Reduce Motion both lines are simply there.
private struct SpeechArt: View {
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var text = ["", ""]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            line(example: S.artLine1, text: text[0], newest: !still && text[1].isEmpty)
            line(example: S.artLine2, text: text[1], newest: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(still ? nil : .easeOut(duration: 0.5), value: text[1].isEmpty)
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
    }

    private func line(example: String, text: String, newest: Bool) -> some View {
        // Reserve each finished line so wrapping words cannot move the other line or the example's centre.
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
