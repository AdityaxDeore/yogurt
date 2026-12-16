import SwiftUI
import YogurtKit

/// Recording a meeting in the room: the words are the screen, arriving as people talk. Pause, Stop and My notes sit
/// in one row at the thumb; Stop saves it as a meeting. Calm like desktop's recording note.
struct RecordView: View {
    enum Tab: String, CaseIterable { case transcript, mine }

    /// called with the new meeting's id after Stop
    let saved: (String) -> Void
    var preview = false
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var recording = RecordingController()
    @State private var pickingLanguage = false
    @State private var tab: Tab = .transcript
    @Environment(\.scenePhase) private var phase
    @FocusState private var typing: Bool
    @State private var screenBottom: CGFloat = 0
    @State private var keyboardUp = false
    @AccessibilityFocusState private var stopFocused: Bool
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 0) {
            top
            if case .failed(let message) = recording.state.phase {
                failed(message)
            } else {
                Group {
                    switch tab {
                    case .transcript: LiveTranscriptView(transcript: recording.transcript, live: recording.state.phase == .recording)
                    case .mine: notes
                    }
                }
                .frame(maxHeight: .infinity)
            }
        }
        .padding(.horizontal, 20)
        .background { backdrop }
        .safeAreaInset(edge: .bottom, spacing: 0) { controls }
        .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.bottom } action: { bottom in
            // The keyboard replaces the home indicator's inset. Keep the same clearance above either edge.
            keyboardUp = CardLayout.keyboardUp(safeAreaBottom: bottom)
            if !typing && !keyboardUp { screenBottom = bottom }
        }
        .sheet(isPresented: $pickingLanguage) {
            SpokenLanguageList(selection: Binding(get: { recording.spokenSelection }, set: { recording.changeLanguage(to: $0) }),
                               hint: S.forThisRecording)
                .safeAreaInset(edge: .top, spacing: 0) { SheetHeader(title: S.spokenLanguage) }
                .presentationDetents([.medium, .large])
        }
        .interactiveDismissDisabled()
        .task {
            #if DEBUG
            if preview {
                recording.startPreview()
                let defaults = UserDefaults.standard
                pickingLanguage = defaults.bool(forKey: "openRecordLanguage")
                if defaults.bool(forKey: "previewRecordNotes") {
                    tab = .mine
                    // Wait for the editor to be on screen before requesting the keyboard.
                    try? await Task.sleep(for: .milliseconds(500))
                    guard !Task.isCancelled else { return }
                    typing = true
                }
                if defaults.bool(forKey: "previewPaused") { recording.pause(); return }
                if defaults.bool(forKey: "previewLongTranscript") {
                    var partial = ""
                    for i in 0..<240 {
                        guard !Task.isCancelled, recording.state.phase == .recording else { break }
                        partial += partial.isEmpty ? "We can review the next part of the plan." : " We can review the next part of the plan."
                        let start = 56_000 + (i / 40) * 40_000
                        let end = 57_000 + i * 1000
                        recording.previewTranscript(partial, startMs: start, endMs: end)
                        try? await Task.sleep(for: .milliseconds(250))
                        if i % 40 == 39 {
                            recording.previewTranscript(partial, startMs: start, endMs: end, isFinal: true)
                            partial = ""
                        }
                    }
                    return
                }
                for phrase in ["Leo said he", "Leo says he can", "Leo said he can review it on"] {
                    guard !Task.isCancelled, recording.state.phase == .recording else { break }
                    recording.previewTranscript(phrase)
                    try? await Task.sleep(for: .milliseconds(750))
                }
                return
            }
            #endif
            if let active = RecordingController.active {
                recording = active
            } else {
                recording = RecordingController.acquire(model: model)
                await recording.start(model: model)
            }
        }
        .onChange(of: phase) { _, now in if now == .active { recording.cameBack() } }
        .onChange(of: recording.savedMeetingID) { _, id in
            guard let id else { return }
            dismiss()
            saved(id)
        }
    }

    // MARK: - Time, language and what is being recorded

    /// The page, with a wash of the accent rising from where Stop is, a little higher and deeper while someone speaks.
    private var backdrop: some View {
        ZStack {
            Theme.bg
            RecordingWash(level: recording.energy, still: recording.state.phase != .recording)
        }
        .ignoresSafeArea()
    }

    private var top: some View {
        VStack(alignment: .leading, spacing: 0) {
            let languageName = SpokenLanguage.name(of: recording.language, in: .current)
            HStack(spacing: 8) {
                HStack(spacing: 7) {
                    Circle().fill(dotColor).frame(width: 7, height: 7)
                        .accessibilityHidden(true)
                    TimelineView(.periodic(from: .now, by: 0.25)) { context in
                        Text(Format.offset(Int(recording.state.elapsed(at: context.date) * 1000)))
                            .font(.footnote.weight(.semibold).monospacedDigit())
                            .foregroundStyle(Theme.ink)
                            .contentTransition(.numericText())
                            .accessibilityLabel(S.recordedTime)
                            .accessibilityValue(Format.offset(Int(recording.state.elapsed(at: context.date) * 1000)))
                    }
                    Button { pickingLanguage = true } label: {
                        HStack(spacing: 4) {
                            Text(languageName)
                            Image(systemName: "chevron.down").font(.caption2)
                        }
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(!recording.state.isLive)
                    .accessibilityLabel(phaseLabel + ", " + S.spokenLanguage)
                    .accessibilityValue(languageName)
                    .accessibilityIdentifier("record-language")
                }
                .font(.footnote)
                .foregroundStyle(Theme.written)
                .padding(.horizontal, 13)
                .background {
                    Capsule().fill(Theme.float).softShadow().padding(.vertical, 6)
                }
                Spacer(minLength: 8)
            }
            Text(phaseLabel)
                .font(.footnote.weight(.medium))
                .foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 18)
            Text(recording.title)
                .font(.title2.weight(.bold))
                .foregroundStyle(Theme.heading)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 2)
                .accessibilityAddTraits(.isHeader)
            if let notice = recording.transcriptNotice {
                Text(notice).font(.footnote).foregroundStyle(Theme.muted).multilineTextAlignment(.leading)
                    .padding(.top, 8)
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 4)
        .padding(.bottom, 12)
        .animation(.easeOut(duration: 0.2), value: recording.transcriptNotice)
    }

    private var dotColor: Color {
        switch recording.state.phase {
        case .recording: Theme.accent
        case .paused: Theme.muted
        default: Theme.line
        }
    }

    private var phaseLabel: String {
        switch recording.state.phase {
        case .idle, .starting: S.starting
        case .recording: S.recording
        case .paused(.byYou): S.paused
        case .paused(.interrupted): S.pausedForCall
        case .stopping, .finished: S.savingRecording
        case .failed: S.stopped
        }
    }

    // MARK: - My notes

    private var notes: some View {
        @Bindable var recording = recording
        return ZStack(alignment: .topLeading) {
            if recording.myNotes.isEmpty {
                Text(S.myNotesWhileRecording)
                    .foregroundStyle(Theme.muted)
                    .padding(.top, 8).padding(.leading, 5)
                    .allowsHitTesting(false)
            }
            TextEditor(text: $recording.myNotes)
                .focused($typing)
                .scrollContentBackground(.hidden)
                .foregroundStyle(Theme.ink)
                .lineSpacing(4)
                .accessibilityLabel(S.myNotes)
                .accessibilityIdentifier("record-my-notes")
        }
        .font(.body)
        .padding(.horizontal, -5)
        .padding(.top, 14)
    }

    private func failed(_ message: String) -> some View {
        VStack(spacing: 18) {
            Text(message).font(.body).foregroundStyle(Theme.ink).multilineTextAlignment(.center)
        }
        .padding(.top, 40)
        .frame(maxHeight: .infinity, alignment: .top)
    }

    // MARK: - Pause, Stop and My notes

    /// smaller, without their names, while the keyboard is up or the text is very large
    private var compact: Bool { typing || typeSize.isAccessibilitySize }
    private var sideSize: CGFloat { compact ? 44 : Theme.Size.largeRoundButton }

    private var controls: some View {
        // Pause and My notes sit in toward Stop, with air above the row; full width when the row is small
        buttons
            .padding(.horizontal, compact ? 20 : 40)
            .padding(.top, compact ? 10 : 22)
            .padding(.bottom, max(12, screenBottom + 8) - (keyboardUp ? 0 : screenBottom))
            .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: recording.state.isLive)
    }

    private var buttons: some View {
        HStack(alignment: .bottom, spacing: 14) {
            switch recording.state.phase {
            case .recording, .paused:
                pauseControl
                stopControl
                let title = tab == .mine ? S.liveTranscript : S.myNotes
                sideControl(title: title, identifier: "record-notes") {
                    RoundIcon(symbol: tab == .mine ? "text.quote" : "pencil", size: sideSize)
                    if !compact { Text(title) }
                } action: {
                    let next: Tab = tab == .mine ? .transcript : .mine
                    withAnimation(.easeOut(duration: 0.18)) { tab = next }
                    typing = next == .mine
                }
            case .stopping, .finished:
                ProgressView().frame(height: 54).frame(maxWidth: .infinity)
            case .idle, .starting:
                Color.clear.frame(height: 54)
            case .failed(let message):
                if message == S.micOff {
                    Button(S.close) { dismiss() }.frame(minHeight: 44)
                    Button { Permission.openSettings() } label: {
                        WholeWords(text: S.openSettings, alignment: .center).multilineTextAlignment(.center)
                    }
                    .buttonStyle(PrimaryButtonStyle())
                } else {
                    Button { dismiss() } label: {
                        WholeWords(text: S.close, alignment: .center).multilineTextAlignment(.center)
                    }
                    .buttonStyle(PrimaryButtonStyle())
                }
            }
        }
    }

    private var pauseControl: some View {
        let paused = recording.state.isPaused
        let title = paused ? S.resume : S.pause
        return sideControl(title: title, identifier: "record-pause") {
            ZStack {
                pauseSymbol("pause.fill", shown: !paused)
                pauseSymbol("play.fill", shown: paused)
            }
            .roundIcon(size: sideSize)
            if !compact { PauseCaption(paused: paused) }
        } action: {
            if recording.state.isPaused { recording.resume() } else { recording.pause() }
        }
        .animation(reduceMotion ? nil : .timingCurve(0.23, 1, 0.32, 1, duration: 0.18), value: paused)
    }

    private func pauseSymbol(_ symbol: String, shown: Bool) -> some View {
        Image(systemName: symbol)
            .scaleEffect(shown || reduceMotion ? 1 : 0.4)
            .blur(radius: shown || reduceMotion ? 0 : 2)
            .opacity(shown ? 1 : 0)
    }

    /// Pause and My notes: a round button with its name under it.
    private func sideControl<Label: View>(title: String, identifier: String, @ViewBuilder label: () -> Label,
                                          action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 7, content: label)
                .font(Theme.Typo.buttonCaption)
                .foregroundStyle(Theme.muted)
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityIdentifier(identifier)
    }

    /// Stop, the main control: a soft purple shape, lit from the top left, with a halo of the same shape that
    /// follows the voice.
    private var stopControl: some View {
        let size: CGFloat = compact ? 56 : Theme.Size.stop
        return Button { Task { await stop() } } label: {
            VStack(spacing: 7) {
                RoundedRectangle(cornerRadius: 7 * size / Theme.Size.stop, style: .continuous)
                    .fill(Theme.onAccent)
                    .frame(width: size * 0.29, height: size * 0.29)
                    .frame(width: size, height: size)
                    .background { StopFace(size: size) }
                    .background {
                        RecordRevealAnchor(available: !pickingLanguage) { stopFocused = true }
                    }
                    .background {
                        StopGlow(level: recording.energy, still: recording.state.phase != .recording)
                            .frame(width: size * 1.4, height: size * 1.4)
                    }
                if !compact {
                    Text(S.stop)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.written)
                }
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(S.stop)
        .accessibilityFocused($stopFocused)
        .accessibilityIdentifier("record-stop")
    }

    private func stop() async {
        typing = false
        #if DEBUG
        if preview { dismiss(); return }
        #endif
        _ = await recording.stop(model: model)
    }
}

/// Both labels reserve their space. Only the visible width changes, in time with the symbol.
private struct PauseCaption: View {
    let paused: Bool
    @State private var pauseWidth: CGFloat?
    @State private var resumeWidth: CGFloat?

    var body: some View {
        ZStack {
            Text(S.pause)
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { pauseWidth = $0 }
                .opacity(paused ? 0 : 1)
            Text(S.resume)
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { resumeWidth = $0 }
                .opacity(paused ? 1 : 0)
        }
        .mask { Rectangle().frame(width: paused ? resumeWidth : pauseWidth) }
    }
}

/// Follow the newest words at the foot. Scrolling back removes the fade at the top.
struct LiveTranscriptView: View {
    let transcript: LiveTranscript
    let live: Bool
    @State private var position = ScrollPosition(edge: .bottom)
    @State private var following = true
    @State private var atBottom = true

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if transcript.lines.isEmpty && transcript.volatile.isEmpty {
                    Text(live ? S.listening : S.transcriptWaiting)
                        .font(Theme.Typo.liveLine)
                        .foregroundStyle(Theme.faint)
                        .fixedSize(horizontal: false, vertical: true)
                }
                ForEach(transcript.bubbles(live: live)) { bubble in
                    LiveTranscriptLine(bubble: bubble)
                        .accessibilityIdentifier("record-bubble-\(bubble.id)")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 16).padding(.bottom, 20)
        }
        .scrollPosition($position)
        .defaultScrollAnchor(.bottom, for: .alignment)
        .onScrollGeometryChange(for: Bool.self) { geometry in
            geometry.contentSize.height - geometry.visibleRect.maxY <= 44
        } action: { _, bottom in
            atBottom = bottom
        }
        .onScrollPhaseChange { _, phase, context in
            switch phase {
            case .tracking, .interacting, .decelerating:
                following = false
            case .idle:
                following = context.geometry.contentSize.height - context.geometry.visibleRect.maxY <= 44
                if following { position.scrollTo(edge: .bottom) }
            case .animating: break
            @unknown default: break
            }
        }
        .onScrollGeometryChange(for: CGFloat.self) { $0.contentSize.height } action: { _, _ in
            if following { position.scrollTo(edge: .bottom) }
        }
        .mask {
            LinearGradient(stops: [.init(color: Color.black.opacity(following ? 0 : 1), location: 0),
                                   .init(color: Color.black, location: 0.16)],
                           startPoint: .top, endPoint: .bottom)
        }
        .overlay(alignment: .bottomTrailing) {
            if !following && !atBottom {
                Button {
                    following = true
                    position.scrollTo(edge: .bottom)
                } label: {
                    Label(S.jumpToLatest, systemImage: "arrow.down")
                        .labelStyle(.iconOnly)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Theme.ink)
                        .frame(width: 44, height: 44)
                        .background(Theme.float, in: Circle())
                        .softShadow()
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("record-jump-to-latest")
                .padding(.bottom, 8)
            }
        }
        .scrollIndicators(.hidden)
    }
}

/// Stop's outline: a circle pulled a little out of true, so it reads as a soft drop and not a badge.
struct StopBlob: Shape {
    func path(in rect: CGRect) -> Path { StopOutline.path(in: rect) }
}

/// The outline itself, apart from the shape so the halo's canvas can draw it too.
enum StopOutline {
    /// Four quarter curves that meet off-centre: the top at 58% across, the right side at 56% down, the bottom at 45%
    /// across and the left side at 48% down.
    static func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        let top = CGPoint(x: rect.minX + 0.58 * w, y: rect.minY)
        let right = CGPoint(x: rect.maxX, y: rect.minY + 0.56 * h)
        let bottom = CGPoint(x: rect.minX + 0.45 * w, y: rect.maxY)
        let left = CGPoint(x: rect.minX, y: rect.minY + 0.48 * h)
        // how far a control point sits from its end of a quarter curve, for a round corner
        let k: CGFloat = 0.5523
        var path = Path()
        path.move(to: left)
        path.addCurve(to: top,
                      control1: CGPoint(x: left.x, y: left.y - k * (left.y - rect.minY)),
                      control2: CGPoint(x: top.x - k * (top.x - rect.minX), y: top.y))
        path.addCurve(to: right,
                      control1: CGPoint(x: top.x + k * (rect.maxX - top.x), y: top.y),
                      control2: CGPoint(x: right.x, y: right.y - k * (right.y - rect.minY)))
        path.addCurve(to: bottom,
                      control1: CGPoint(x: right.x, y: right.y + k * (rect.maxY - right.y)),
                      control2: CGPoint(x: bottom.x + k * (rect.maxX - bottom.x), y: bottom.y))
        path.addCurve(to: left,
                      control1: CGPoint(x: bottom.x - k * (bottom.x - rect.minX), y: bottom.y),
                      control2: CGPoint(x: left.x, y: left.y + k * (rect.maxY - left.y)))
        path.closeSubpath()
        return path
    }
}

/// Stop's face: the accent, lighter where the light falls at the top left and a little deeper at the foot, with a thin
/// bright rim along the top and its own colour in the shadow under it.
struct StopFace: View {
    let size: CGFloat

    var body: some View {
        StopBlob()
            .fill(RadialGradient(colors: [Theme.accentHi, Theme.accent],
                                 center: UnitPoint(x: 0.3, y: 0.18), startRadius: 0, endRadius: size * 0.68))
            .overlay {
                StopBlob()
                    .fill(LinearGradient(stops: [.init(color: Color.black.opacity(0), location: 0.62),
                                                 .init(color: Color.black.opacity(0.16), location: 1)],
                                         startPoint: .top, endPoint: .bottom))
            }
            .overlay {
                StopBlob()
                    .stroke(LinearGradient(stops: [.init(color: Color.white.opacity(0.34), location: 0),
                                                   .init(color: Color.white.opacity(0), location: 0.42)],
                                           startPoint: .top, endPoint: .bottom),
                            lineWidth: 1.5)
            }
            .frame(width: size, height: size)
            .shadow(color: Theme.accent.opacity(0.34), radius: 9, x: 0, y: 9)
            .accessibilityHidden(true)
    }
}

/// The wash behind the recording screen: the accent rising from the foot in a wide, low dome. It reaches a little
/// higher and deepens a little while someone speaks, read from the same level as Stop's halo. Still while paused, away
/// from the screen, or with Reduce Motion.
struct RecordingWash: View {
    /// read each frame, so the level never goes through the view's state
    let level: (Date, Bool) -> Double
    let still: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var phase

    var body: some View {
        let resting = still || reduceMotion || phase != .active
        TimelineView(.animation(paused: resting)) { context in
            let energy = reduceMotion ? 0.3 : level(context.date, resting)
            Canvas { ctx, size in
                // a circle wider than the screen, squashed to the height the wash reaches
                let radius = max(size.width * 0.8, 1)
                let rise = size.height * CGFloat(0.42 + 0.07 * energy)
                let shade = GraphicsContext.Shading.radialGradient(
                    Gradient(colors: [Theme.accent.opacity(0.11 + 0.07 * energy), Theme.accent.opacity(0)]),
                    center: CGPoint(x: 0, y: 0), startRadius: 0, endRadius: radius)
                var dome = ctx
                dome.translateBy(x: size.width / 2, y: size.height)
                dome.scaleBy(x: 1, y: rise / radius)
                dome.fill(Path(ellipseIn: CGRect(x: -radius, y: -radius, width: radius * 2, height: radius * 2)), with: shade)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A halo behind Stop, in Stop's own shape, that swells a little with the voice, read from the same level as the
/// meter. Still while paused, away from the screen, or with Reduce Motion.
struct StopGlow: View {
    /// read each frame, so the level never goes through the view's state
    let level: (Date, Bool) -> Double
    let still: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var phase

    var body: some View {
        let resting = still || reduceMotion || phase != .active
        TimelineView(.animation(paused: resting)) { context in
            let energy = reduceMotion ? 0.3 : level(context.date, resting)
            Canvas { ctx, size in
                // the canvas is 1.4 times Stop, so the halo has room to grow
                let base = min(size.width, size.height) / 1.4
                let diameter = base * CGFloat(1.1 + 0.2 * energy)
                let halo = CGRect(x: (size.width - diameter) / 2, y: (size.height - diameter) / 2, width: diameter, height: diameter)
                ctx.fill(StopOutline.path(in: halo), with: .color(Theme.accent.opacity(0.12 + 0.14 * energy)))
                // a second, wider and fainter ring, so the halo falls away softly instead of ending at an edge
                let outer = halo.insetBy(dx: -diameter * 0.03, dy: -diameter * 0.03)
                ctx.fill(StopOutline.path(in: outer), with: .color(Theme.accent.opacity(0.05 + 0.07 * energy)))
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

#if DEBUG
extension LiveTranscript {
    static var roomPreview: Self {
        var transcript = Self()
        for (ms, text) in [(0, "So the plan is to ship the beta on Thursday."),
                           (5400, "Maya, can you write the post by Wednesday?"),
                           (12_500, "Yes, I'll send a draft tomorrow morning."),
                           (49_000, "Great. And the pricing page needs the new tiers.")] {
            transcript.update(text, startMs: ms, endMs: ms + 5000, isFinal: true)
        }
        return transcript
    }
}
#endif
