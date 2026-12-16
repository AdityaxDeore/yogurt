import SwiftUI
import YogurtKit

/// The connection as a line of words, standing where "nothing here" would while meetings are still coming: green when synced, a spinner while working, red on a problem.
/// Quick changes are held back (CalmStatus), so it never flickers between labels; each change crossfades.
struct StatusPill: View {
    let status: ConnectionStatus
    let action: () -> Void
    @State private var calm: CalmStatus

    init(status: ConnectionStatus, action: @escaping () -> Void = {}) {
        self.status = status
        self.action = action
        _calm = State(initialValue: CalmStatus(status, at: .now))
    }

    private var shown: ConnectionStatus { calm.shown }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                // both always there, faded in and out, so the dot's colour and the spinner change smoothly
                ZStack {
                    Circle().fill(tone).frame(width: 7, height: 7).opacity(busy ? 0 : 1)
                    ProgressView().controlSize(.mini).tint(Theme.accent).opacity(busy ? 1 : 0)
                }
                .frame(width: 8, height: 8)
                // refreshed every minute so "last synced 2 h ago" stays true
                TimelineView(.periodic(from: .now, by: 60)) { context in
                    line(shown.label(now: context.date))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // Keep brief changes from flickering between connection states.
        .animation(.easeInOut(duration: 0.35), value: shown)
        .onChange(of: status) { _, now in calm.update(now, at: .now) }
        .task(id: calm.nextCheck) {
            guard let at = calm.nextCheck else { return }
            try? await Task.sleep(for: .seconds(max(0, at.timeIntervalSinceNow)))
            guard !Task.isCancelled else { return }
            calm.settle(at: max(at, .now))
        }
        .accessibilityLabel(shown.label)
        .accessibilityHint(S.settings)
        .accessibilityIdentifier("status-pill")
    }

    private func line(_ text: String) -> some View {
        Text(text)
            .font(.footnote)
            .foregroundStyle(isError ? Theme.danger : Theme.muted)
            .contentTransition(.opacity)
    }

    private var busy: Bool { shown.isBusy }

    private var isError: Bool { if case .error = shown { true } else { false } }

    private var tone: Color {
        switch shown {
        case .connected: Theme.live
        case .error: Theme.danger
        default: Theme.muted.opacity(0.7)
        }
    }
}

/// How sync with the computer stands, as one small glyph beside Home's buttons once paired: a tick when up to date, a
/// spinner while syncing (a still glyph with Reduce Motion), and a marked glyph when the computer isn't in reach or
/// something needs attention (red only for a problem, as elsewhere). A tap opens the details.
struct SyncStatusButton: View {
    let status: ConnectionStatus
    let action: () -> Void
    @State private var calm: CalmStatus
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(status: ConnectionStatus, action: @escaping () -> Void) {
        self.status = status
        self.action = action
        _calm = State(initialValue: CalmStatus(status, at: .now))
    }

    private var shown: ConnectionStatus { calm.shown }

    var body: some View {
        Button(action: action) {
            ZStack {
                if shown.isBusy && !reduceMotion {
                    ProgressView().controlSize(.small).tint(Theme.accent)
                } else {
                    // the size and weight of the symbols in the round buttons beside it, at every text size
                    Image(systemName: symbol)
                        .font(.system(size: 18, weight: .medium))
                        .foregroundStyle(tone)
                }
            }
            // as wide as a round button, with the same place to tap
            .frame(width: Theme.Size.roundButton, height: Theme.Size.roundButton)
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(.easeInOut(duration: 0.35), value: shown)
        .onChange(of: status) { _, now in calm.update(now, at: .now) }
        .task(id: calm.nextCheck) {
            guard let at = calm.nextCheck else { return }
            try? await Task.sleep(for: .seconds(max(0, at.timeIntervalSinceNow)))
            guard !Task.isCancelled else { return }
            calm.settle(at: max(at, .now))
        }
        .accessibilityLabel(shown.label)
        .accessibilityHint(S.computer)
        .accessibilityIdentifier("home-sync")
    }

    private var symbol: String {
        if shown.isBusy { return "arrow.triangle.2.circlepath" }
        if case .connected = shown { return "checkmark.circle" }
        return "exclamationmark.arrow.triangle.2.circlepath"
    }

    private var tone: Color {
        if shown.isBusy { return Theme.accent }
        switch shown {
        case .connected: return Theme.muted
        case .error: return Theme.danger
        default: return Theme.ink
        }
    }
}

/// What the sync glyph opens: the computer this iPhone is paired with, how the two stand (connected or not, and when
/// they last synced, in the same words as everywhere else), Sync now, and the way to Settings, where pairing lives.
struct SyncSheet: View {
    /// Settings was asked for: the sheet closes first
    let settings: () -> Void
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var syncing = false

    var body: some View {
        let status = model.engine.status
        let large = typeSize.isAccessibilitySize
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                if large {
                    // very large text: the title has a line of its own across the sheet (Done is over it), so it
                    // breaks between words and not inside one
                    Text(S.computer)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Theme.heading)
                        .lineLimit(3)
                        .minimumScaleFactor(0.8)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                }
                Group {
                    if large {
                        // the name, then how things stand, each across the whole box; the symbol sits over them
                        VStack(alignment: .leading, spacing: 6) {
                            Image(systemName: "laptopcomputer")
                                .font(.body)
                                .foregroundStyle(Theme.muted)
                                .accessibilityHidden(true)
                            details(status, large: true)
                        }
                    } else {
                        HStack(alignment: .top, spacing: 12) {
                            Image(systemName: "laptopcomputer")
                                .font(.body)
                                .foregroundStyle(Theme.muted)
                                .accessibilityHidden(true)
                            details(status, large: false)
                            Spacer(minLength: 0)
                        }
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("sync-status")

                Button {
                    syncing = true
                    Task {
                        await model.engine.syncNow()
                        syncing = false
                    }
                } label: {
                    row(S.syncNow, symbol: "arrow.triangle.2.circlepath", busy: syncing, large: large)
                }
                .buttonStyle(.plain)
                .disabled(syncing)
                .accessibilityIdentifier("sync-now")

                Button {
                    dismiss()
                    settings()
                } label: {
                    row(S.settings, symbol: "gearshape", busy: false, large: large)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("sync-settings")
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .background(Theme.bg)
        .safeAreaInset(edge: .top, spacing: 0) {
            if large {
                HStack {
                    Spacer(minLength: 0)
                    Button { dismiss() } label: {
                        Text(S.done)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(Theme.accent)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .background(Theme.bg)
            } else {
                SheetHeader(title: S.computer)
            }
        }
        // at very large text the sheet is full height, and scrolls if it still needs to
        .presentationDetents(large ? [.large] : [.medium])
    }

    /// The computer's name and how things stand. At very large text each has the whole width, breaks between words,
    /// and shrinks a little before a single long word would have to break.
    private func details(_ status: ConnectionStatus, large: Bool) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            if let name = computerName(status) {
                Text(name)
                    .font(.headline)
                    .foregroundStyle(Theme.ink)
                    .lineLimit(large ? 3 : nil)
                    .minimumScaleFactor(large ? 0.8 : 1)
                    .fixedSize(horizontal: false, vertical: true)
            }
            // refreshed every minute so "last synced 2 h ago" stays true
            TimelineView(.periodic(from: .now, by: 60)) { context in
                Text(status.label(now: context.date))
                    .font(.subheadline)
                    .foregroundStyle(isError(status) ? Theme.danger : Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .multilineTextAlignment(.leading)
    }

    private func row(_ title: String, symbol: String, busy: Bool, large: Bool) -> some View {
        HStack(spacing: 12) {
            // at very large text the words have the whole row
            if !large {
                Image(systemName: symbol)
                    .font(.body)
                    .foregroundStyle(Theme.accent)
                    .accessibilityHidden(true)
            }
            Text(title)
                .font(.body)
                .foregroundStyle(large ? Theme.accent : Theme.ink)
                .multilineTextAlignment(.leading)
                .lineLimit(large ? 3 : nil)
                .minimumScaleFactor(large ? 0.8 : 1)
            Spacer(minLength: 8)
            if busy { ProgressView().controlSize(.small) }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .contentShape(Rectangle())
    }

    private func computerName(_ status: ConnectionStatus) -> String? {
        switch status {
        case .connecting(let name): return name
        case .connected(let name, _): return name
        case .offline(let name, _): return name
        case .notPaired, .searching, .error: return nil
        }
    }

    private func isError(_ status: ConnectionStatus) -> Bool {
        if case .error = status { return true }
        return false
    }
}

#Preview {
    VStack(alignment: .leading, spacing: 12) {
        StatusPill(status: .connected("MacBook", syncing: nil))
        StatusPill(status: .connected("MacBook", syncing: 12))
        StatusPill(status: .offline("MacBook", lastSync: .now.addingTimeInterval(-7200)))
        StatusPill(status: .searching)
        StatusPill(status: .notPaired)
        StatusPill(status: .error("This computer doesn't recognise this iPhone any more. Pair again."))
    }
    .padding()
}
