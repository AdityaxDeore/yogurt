import SwiftUI
import YogurtKit

/// The computer (or connecting one), the spoken language, the permissions, the Face ID lock, and how much the phone
/// keeps. Every group is a named soft card of even rows: a small symbol in a grey tile, the row's words, then what it
/// stands at, its switch or its chevron in one column at the right. The computer leads, as the page's one larger card.
/// The accent is kept for the one thing to do next (the words "Connect to your computer", before one is connected)
/// and for what is switched on; tiles, rows and the small buttons in rows are neutral, nothing is a filled block of
/// the accent, and green, grey and red say how things stand.
struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @AppStorage("lockWithFaceID") private var lockWithFaceID = false
    @AppStorage(RecordingActivityState.transcriptSetting) private var showLockTranscript = true
    /// empty: the iPhone's language
    @AppStorage(SpokenLanguage.defaultsKey) private var spoken = ""
    @State private var confirmUnpair = false
    @State private var syncing = false
    @State private var connecting = false
    @State private var space: Int64?
    @State private var access: [Permission: Permission.Access] = [:]
    @State private var lockAvailable = LockController.available
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let revision = model.revision
        let status = model.engine.status
        // the name also when the status is a sentence about a problem, which has no name in it
        let name = status.computerName ?? model.pairedComputerName
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    computer(status, name: name)
                    // folders are made and looked after on Home, where they are used: there is no row for them here,
                    // and the card is named for the one thing it sets, the language of the transcript
                    section(S.transcript, footer: S.spokenFooter) {
                        spokenLanguage
                    }
                    section(S.permissions, footer: S.permissionsFooter) {
                        ForEach(Permission.allCases, id: \.self) { p in
                            if p != Permission.allCases.first { rule }
                            permissionRow(p)
                        }
                    }
                    section(S.privacy, footer: (lockAvailable ? S.faceIDFooter : S.faceIDNeedsPasscode) + " " + S.privacyNote) {
                        Toggle(isOn: $showLockTranscript) {
                            rowLabel(String(localized: "Show transcript on the Lock Screen"), symbol: "text.bubble")
                        }
                        .tint(Theme.accent)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .frame(minHeight: rowHeight)
                        .accessibilityIdentifier("settings-lock-screen-transcript")
                        .onChange(of: showLockTranscript) { _, _ in
                            Task { await RecordingController.active?.refreshActivity() }
                        }
                        rule
                        Toggle(isOn: $lockWithFaceID) { rowLabel(S.faceIDLock, symbol: "faceid") }
                            .tint(Theme.accent)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 8)
                            .frame(minHeight: rowHeight)
                            .disabled(!lockAvailable)
                    }
                    section(S.storage) {
                        valueRow(S.meetingsOnPhone, symbol: "doc.text", value: "\(model.store.meetings().count)")
                        rule
                        valueRow(S.spaceUsed, symbol: "internaldrive", value: space.map(Format.bytes) ?? "–")
                    }
                    #if DEBUG
                    if model.preview.showingSamples {
                        Text(S.sampleOn)
                            .font(.footnote)
                            .foregroundStyle(Theme.muted)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 16)
                    }
                    #endif
                    about
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 32)
            }
            .background(Theme.bg)
            .tint(Theme.accent)
            .navigationTitle(S.settings)
            .toolbar(.hidden, for: .navigationBar)
            .safeAreaInset(edge: .top, spacing: 0) { SheetHeader(title: S.settings) }
            .sheet(isPresented: $connecting) { ConnectSheet() }
        }
        // the folder walk reads every file's size, so it runs off the main thread
        .task(id: revision) {
            let folder = model.storeFolder
            space = await Task.detached(priority: .utility) { Library.spaceUsed(in: folder) }.value
        }
        .onAppear(perform: recheck)
        .onChange(of: phase) { _, now in if now == .active { recheck() } }
    }

    // MARK: - The computer: the page's larger card, first, since Home's button and the Computer sheet lead here

    private func computer(_ status: ConnectionStatus, name: String?) -> some View {
        section(S.computer) {
            HStack(alignment: .center, spacing: 14) {
                if !typeSize.isAccessibilitySize {
                    // a neutral tile, as every row's; the mark on it says how the two stand, as Home's button does
                    IconTile(symbol: status == .notPaired ? "iphone" : "laptopcomputer", size: 44)
                        .overlay(alignment: .bottomTrailing) {
                            if let mark = mark(status) {
                                Image(systemName: mark.symbol)
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(mark.color)
                                    .background(Theme.card, in: Circle())
                                    .offset(x: 5, y: 5)
                                    .accessibilityHidden(true)
                            }
                        }
                }
                VStack(alignment: .leading, spacing: 3) {
                    if status == .notPaired {
                        Text(S.onPhoneOnly)
                            .font(.headline)
                            .foregroundStyle(Theme.ink)
                        Text(S.connectFooter)
                            .font(.footnote)
                            .foregroundStyle(Theme.muted)
                    } else {
                        Text(name ?? S.computer)
                            .font(.headline)
                            .foregroundStyle(Theme.ink)
                        TimelineView(.periodic(from: .now, by: 60)) { context in
                            Group {
                                if typeSize.isAccessibilitySize {
                                    // each part on its own line, every word whole
                                    StatusLines(text: status.label(now: context.date))
                                } else {
                                    Text(status.label(now: context.date))
                                }
                            }
                            .font(.footnote)
                            .foregroundStyle(isError(status) ? Theme.danger : Theme.muted)
                        }
                    }
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(16)
            if status == .notPaired {
                rule
                // the one thing to do here, and the page's one touch of the accent besides a switch that is on:
                // a row of words, as a settings action is, not a filled block
                Button { connecting = true } label: {
                    rowFrame {
                        HStack(alignment: .center, spacing: 12) {
                            // before the space beside them, so at very large text the words have the whole row
                            rowLabel(S.connectComputer, symbol: "link", color: Theme.accent).layoutPriority(1)
                            Spacer(minLength: 8)
                            Image(systemName: "chevron.right")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(Theme.faint)
                                .accessibilityHidden(true)
                        }
                    }
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("settings-connect")
            } else {
                rule
                Button {
                    syncing = true
                    Task { await model.engine.syncNow(); syncing = false }
                } label: {
                    rowFrame {
                        HStack(spacing: 12) {
                            rowLabel(S.syncNow, symbol: "arrow.triangle.2.circlepath").layoutPriority(1)
                            Spacer(minLength: 8)
                            if syncing { ProgressView().controlSize(.small) }
                        }
                    }
                }
                .buttonStyle(.plain)
                .disabled(syncing)
                rule
                Button(role: .destructive) { confirmUnpair = true } label: {
                    rowFrame { rowLabel(S.unpair, symbol: "minus.circle", color: Theme.danger) }
                }
                .buttonStyle(.plain)
                // asked from the button itself, so the question comes up where the button is
                .confirmationDialog(name.map(S.unpairTitle) ?? S.unpairTitleNoName, isPresented: $confirmUnpair, titleVisibility: .visible) {
                    Button(S.unpair, role: .destructive) { model.engine.unpair(); AskSession.shared.clear(); dismiss() }
                    Button(S.cancel, role: .cancel) {}
                } message: {
                    let unsent = model.store.unsentEdits()
                    Text(unsent > 0 ? S.unpairBody + "\n\n" + S.unpairUnsent(unsent) : S.unpairBody)
                }
            }
        }
    }

    /// The small mark on the computer's tile: none before one is connected or while the two are busy.
    private func mark(_ status: ConnectionStatus) -> (symbol: String, color: Color)? {
        if status.isBusy { return nil }
        switch status {
        case .notPaired: return nil
        case .connected: return ("checkmark.circle.fill", Theme.live)
        case .error: return ("exclamationmark.circle.fill", Theme.danger)
        default: return ("minus.circle.fill", Theme.muted)
        }
    }

    // MARK: - Parts

    private let rowHeight: CGFloat = 54

    /// A group: its name, its rows in one soft card with a thin rule between them, and a line of small print when
    /// there is one. The name and the small print start where the rows' words do.
    private func section<Content: View>(_ title: String, footer: String? = nil, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Theme.muted)
                .accessibilityAddTraits(.isHeader)
                .padding(.horizontal, 16)
                .padding(.bottom, 8)
            VStack(alignment: .leading, spacing: 0) { content() }
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.Radius.box, style: .continuous))
            if let footer {
                Text(footer)
                    .font(.footnote)
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The thin rule between two rows of a card, starting where the rows' words do.
    private var rule: some View {
        Rectangle()
            .fill(Theme.line)
            .frame(height: 1)
            .padding(.leading, typeSize.isAccessibilitySize ? 16 : 58)
            .accessibilityHidden(true)
    }

    /// The room every row has: the same height, and the same edges as the rows above and below it.
    private func rowFrame<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content()
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: rowHeight, alignment: .leading)
            .contentShape(Rectangle())
    }

    /// A row's words after its small symbol. At very large text the symbol steps aside and the words take the width.
    private func rowLabel(_ title: String, symbol: String, color: Color = Theme.ink) -> some View {
        HStack(alignment: .center, spacing: 12) {
            if typeSize.isAccessibilitySize {
                // no tile, and the words have the row: they wrap between words and never inside one
                WholeWords(text: title)
                    .font(.body)
                    .foregroundStyle(color)
                    .multilineTextAlignment(.leading)
            } else {
                IconTile(symbol: symbol)
                Text(title)
                    .font(.body)
                    .foregroundStyle(color)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func valueText(_ value: String) -> some View {
        Text(value)
            .font(.body)
            .foregroundStyle(Theme.muted)
            .lineLimit(1)
    }

    /// Words with what they stand at in the column at the right; under them at very large text, so neither is squeezed.
    private func valueRow(_ title: String, symbol: String, value: String) -> some View {
        rowFrame {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 2) {
                    rowLabel(title, symbol: symbol)
                    Text(value).font(.body).foregroundStyle(Theme.muted)
                }
            } else {
                HStack(alignment: .center, spacing: 12) {
                    rowLabel(title, symbol: symbol).layoutPriority(1)
                    valueText(value)
                        .monospacedDigit()
                        .minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    /// A row that opens another page: its words, what it stands at, and a small chevron, the last two in the column at
    /// the right. What it stands at stays on one line: in full when there is room, else in its shorter form.
    private func linkRow(_ title: String, symbol: String, value: String?, short: String? = nil) -> some View {
        rowFrame {
            HStack(alignment: .center, spacing: 12) {
                if typeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: 2) {
                        rowLabel(title, symbol: symbol)
                        if let value { Text(value).font(.body).foregroundStyle(Theme.muted).multilineTextAlignment(.leading) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    rowLabel(title, symbol: symbol).layoutPriority(1)
                    if let value {
                        ViewThatFits(in: .horizontal) {
                            valueText(value).fixedSize()
                            valueText(short ?? value).minimumScaleFactor(0.8)
                        }
                        .frame(maxWidth: .infinity, alignment: .trailing)
                    } else {
                        Spacer(minLength: 0)
                    }
                }
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.faint)
                    .accessibilityHidden(true)
            }
        }
    }

    private var spokenLanguage: some View {
        let value = Spoken.selectionName(spoken)
        // "Same as iPhone (English)" is longer than the row has room for on most iPhones: the language alone then
        let short = spoken.isEmpty ? SpokenLanguage.name(of: .current, in: .current) : nil
        return NavigationLink {
            SpokenLanguageList(selection: $spoken)
                .navigationTitle(S.spokenLanguage)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar(.visible, for: .navigationBar)
        } label: { linkRow(S.spokenLanguage, symbol: "waveform.and.mic", value: value, short: short) }
        .buttonStyle(.plain)
        .accessibilityLabel(S.spokenLanguage)
        .accessibilityValue(value)
        .accessibilityIdentifier("settings-spoken-language")
    }

    private func permissionRow(_ p: Permission) -> some View {
        let a = access[p] ?? p.access
        return rowFrame {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 4) {
                    rowLabel(p.name, symbol: p.symbol)
                    permissionState(p, a)
                }
            } else {
                HStack(alignment: .center, spacing: 12) {
                    rowLabel(p.name, symbol: p.symbol).layoutPriority(1)
                    permissionState(p, a)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(a == .on ? S.accessOn : a == .off ? S.accessOff : a == .restricted ? S.accessRestricted : S.accessNotAsked)
    }

    /// How a permission stands: a green tick and a word when it is on, a small button when there is something to do
    /// about it, plain words when nothing can be done here.
    @ViewBuilder private func permissionState(_ p: Permission, _ a: Permission.Access) -> some View {
        switch a {
        case .on:
            HStack(spacing: 6) {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(Theme.live)
                    .accessibilityHidden(true)
                Text(S.accessOn).foregroundStyle(Theme.muted)
            }
            .font(.body)
        case .off:
            Button { Permission.openSettings() } label: { pill(S.openSettings) }.buttonStyle(.plain)
        case .restricted:
            Text(S.accessRestricted)
                .font(.subheadline)
                .foregroundStyle(Theme.muted)
                .multilineTextAlignment(typeSize.isAccessibilitySize ? .leading : .trailing)
        case .notAsked:
            Button { Task { _ = await p.request(); recheck() } } label: { pill(S.allow) }.buttonStyle(.plain)
        }
    }

    /// A small button in a row: plain words on a neutral pill with a thin edge. Not the accent: a row's own button is
    /// never the screen's main thing to do.
    private func pill(_ title: String) -> some View {
        Group {
            if typeSize.isAccessibilitySize {
                // one line, never broken inside a word: the largest text size at which it fits the row
                ViewThatFits(in: .horizontal) {
                    Text(title).lineLimit(1).fixedSize()
                    Text(title).lineLimit(1).fixedSize().dynamicTypeSize(...DynamicTypeSize.accessibility4)
                    Text(title).lineLimit(1).fixedSize().dynamicTypeSize(...DynamicTypeSize.accessibility3)
                    Text(title).lineLimit(1).fixedSize().dynamicTypeSize(...DynamicTypeSize.accessibility2)
                    Text(title).lineLimit(1).fixedSize().dynamicTypeSize(...DynamicTypeSize.accessibility1)
                    Text(title).lineLimit(1).fixedSize().dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    Text(title).lineLimit(1).minimumScaleFactor(0.6).dynamicTypeSize(...DynamicTypeSize.xLarge)
                }
            } else {
                Text(title).multilineTextAlignment(.center)
            }
        }
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(Theme.ink)
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .frame(minHeight: 32)
        .background(Theme.float, in: Capsule())
        .overlay { Capsule().strokeBorder(Theme.line, lineWidth: 1) }
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }

    /// The foot of the page: the app's name as it is drawn everywhere, and which version this is.
    private var about: some View {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        return VStack(spacing: 6) {
            Image("BrandLockup")
                .resizable()
                .scaledToFit()
                .frame(width: 84)
                .opacity(0.5)
            Text(verbatim: version)
                .font(.caption)
                .foregroundStyle(Theme.faint)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "Yogurt " + version))
    }

    /// Permissions and the passcode can change in the Settings app while Yogurt is open.
    private func recheck() {
        access = Dictionary(uniqueKeysWithValues: Permission.allCases.map { ($0, $0.access) })
        lockAvailable = LockController.available
        // the passcode was removed: the lock can't work, so the switch says so instead of showing On
        if !lockAvailable { lockWithFaceID = false }
    }

    private func isError(_ s: ConnectionStatus) -> Bool { if case .error = s { true } else { false } }
}

/// A row's small symbol in its grey tile; the computer's is the same tile, larger.
private struct IconTile: View {
    let symbol: String
    var size: CGFloat = 30

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.5, weight: .medium))
            .foregroundStyle(Theme.written)
            .frame(width: size, height: size)
            .background(Theme.control, in: RoundedRectangle(cornerRadius: size * 0.3, style: .continuous))
            .accessibilityHidden(true)
    }
}
