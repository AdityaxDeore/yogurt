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
                    Image(systemName: symbol)
                        .font(.body)
                        .foregroundStyle(tone)
                }
            }
            .frame(width: 36, height: 44)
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
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: "laptopcomputer")
                        .font(.body)
                        .foregroundStyle(Theme.muted)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 3) {
                        if let name = computerName(status) {
                            Text(name)
                                .font(.headline)
                                .foregroundStyle(Theme.ink)
                        }
                        // refreshed every minute so "last synced 2 h ago" stays true
                        TimelineView(.periodic(from: .now, by: 60)) { context in
                            Text(status.label(now: context.date))
                                .font(.subheadline)
                                .foregroundStyle(isError(status) ? Theme.danger : Theme.muted)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    Spacer(minLength: 0)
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
                    row(S.syncNow, symbol: "arrow.triangle.2.circlepath", busy: syncing)
                }
                .buttonStyle(.plain)
                .disabled(syncing)
                .accessibilityIdentifier("sync-now")

                Button {
                    dismiss()
                    settings()
                } label: {
                    row(S.settings, symbol: "gearshape", busy: false)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("sync-settings")
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .background(Theme.bg)
        .safeAreaInset(edge: .top, spacing: 0) { SheetHeader(title: S.computer) }
        .presentationDetents(typeSize.isAccessibilitySize ? [.large] : [.medium])
    }

    private func row(_ title: String, symbol: String, busy: Bool) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.body)
                .foregroundStyle(Theme.accent)
                .accessibilityHidden(true)
            Text(title)
                .font(.body)
                .foregroundStyle(Theme.ink)
                .multilineTextAlignment(.leading)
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
