import SwiftUI
import YogurtKit

/// The computer (or connecting one), the spoken language, the permissions, the Face ID lock, and how much the phone
/// keeps: a page in the note's language, one soft box and plain rows of words.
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
        let name = status.computerName
        NavigationStack {
            // A page of words, as a note is: one soft box (the computer), then quiet labels over plain rows, with
            // space doing the grouping. No grouped-list chrome, no rules, no symbols on rows.
            ScrollView {
                VStack(alignment: .leading, spacing: 30) {
                    computer(status, name: name)
                    spokenLanguage
                    // folders on the phone: always a way to the folders list, also before the first folder exists
                    if FolderFeature.isOn {
                        NavigationLink {
                            FoldersList()
                                .navigationTitle(S.folders)
                                .navigationBarTitleDisplayMode(.inline)
                                .toolbar(.visible, for: .navigationBar)
                        } label: { linkRow(S.folders, value: nil) }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("settings-folders")
                    }
                    permissions
                    section(S.privacy, footer: (lockAvailable ? S.faceIDFooter : S.faceIDNeedsPasscode) + " " + S.privacyNote) {
                        Toggle(isOn: $showLockTranscript) {
                            rowTitle(String(localized: "Show transcript on the Lock Screen"))
                        }
                        .tint(Theme.accent)
                        .frame(minHeight: 44)
                        .accessibilityIdentifier("settings-lock-screen-transcript")
                        .onChange(of: showLockTranscript) { _, _ in
                            Task { await RecordingController.active?.refreshActivity() }
                        }
                        Toggle(isOn: $lockWithFaceID) { rowTitle(S.faceIDLock) }
                            .tint(Theme.accent)
                            .frame(minHeight: 44)
                            .disabled(!lockAvailable)
                    }
                    section(S.storage) {
                        valueRow(S.meetingsOnPhone, value: "\(model.store.meetings().count)")
                        valueRow(S.spaceUsed, value: space.map(Format.bytes) ?? "–")
                    }
                    #if DEBUG
                    if model.preview.showingSamples {
                        Text(S.sampleOn)
                            .font(.footnote)
                            .foregroundStyle(Theme.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    #endif
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)
                .padding(.top, 10)
                .padding(.bottom, 40)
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

    // MARK: - The computer: the page's one soft box, first, since Home's button and the Computer sheet lead here

    private func computer(_ status: ConnectionStatus, name: String?) -> some View {
        section(S.computer) {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 3) {
                    if status == .notPaired {
                        Text(S.onPhoneOnly)
                            .font(.headline)
                            .foregroundStyle(Theme.ink)
                        Text(S.connectFooter)
                            .font(.subheadline)
                            .foregroundStyle(Theme.muted)
                    } else {
                        Text(name ?? S.computer)
                            .font(.headline)
                            .foregroundStyle(Theme.ink)
                        TimelineView(.periodic(from: .now, by: 60)) { context in
                            Text(status.label(now: context.date))
                                .font(.subheadline)
                                .foregroundStyle(isError(status) ? Theme.danger : Theme.muted)
                        }
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(.bottom, 8)
                if status == .notPaired {
                    Button { connecting = true } label: { actionWord(S.connectComputer, color: Theme.accent) }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("settings-connect")
                } else {
                    Button {
                        syncing = true
                        Task { await model.engine.syncNow(); syncing = false }
                    } label: {
                        HStack(spacing: 8) {
                            actionWord(S.syncNow, color: Theme.accent)
                            if syncing { ProgressView().controlSize(.small) }
                        }
                    }
                    .buttonStyle(.plain)
                    .disabled(syncing)
                    Button(role: .destructive) { confirmUnpair = true } label: { actionWord(S.unpair, color: Theme.danger) }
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
            .padding(.horizontal, 18)
            .padding(.top, 16)
            .padding(.bottom, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.Radius.box, style: .continuous))
        }
    }

    // MARK: - Parts

    /// A quiet label (as Home's day names), the rows under it, and a line of small print when there is one.
    private func section<Content: View>(_ title: String?, footer: String? = nil, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if let title {
                Text(title)
                    .font(Theme.Typo.dayHeader)
                    .foregroundStyle(Theme.muted)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.bottom, 8)
            }
            content()
            if let footer {
                Text(footer)
                    .font(.footnote)
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 6)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func rowTitle(_ title: String) -> some View {
        Text(title)
            .font(.body)
            .foregroundStyle(Theme.ink)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// Something to do, as a word in the box: Sync now, Unpair, Connect.
    private func actionWord(_ title: String, color: Color) -> some View {
        Text(title)
            .font(.body.weight(.medium))
            .foregroundStyle(color)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
    }

    /// Plain words with what they stand at beside them; under them at very large text, so neither is squeezed.
    private func valueRow(_ title: String, value: String) -> some View {
        Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 2) {
                    rowTitle(title)
                    Text(value).font(.body).foregroundStyle(Theme.muted)
                }
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    rowTitle(title)
                    Spacer(minLength: 12)
                    Text(value)
                        .font(.body)
                        .foregroundStyle(Theme.muted)
                        .multilineTextAlignment(.trailing)
                }
            }
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    /// A row that opens another page: its words, what it stands at, and a small chevron.
    private func linkRow(_ title: String, value: String?) -> some View {
        HStack(alignment: .center, spacing: 12) {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 2) {
                    rowTitle(title)
                    if let value { Text(value).font(.body).foregroundStyle(Theme.muted).multilineTextAlignment(.leading) }
                }
                Spacer(minLength: 8)
            } else {
                rowTitle(title)
                Spacer(minLength: 12)
                if let value {
                    Text(value)
                        .font(.body)
                        .foregroundStyle(Theme.muted)
                        .multilineTextAlignment(.trailing)
                }
            }
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Theme.faint)
                .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(Rectangle())
    }

    private var spokenLanguage: some View {
        let value = Spoken.selectionName(spoken)
        return section(nil, footer: S.spokenFooter) {
            NavigationLink {
                SpokenLanguageList(selection: $spoken)
                    .navigationTitle(S.spokenLanguage)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar(.visible, for: .navigationBar)
            } label: { linkRow(S.spokenLanguage, value: value) }
            .buttonStyle(.plain)
            .accessibilityLabel(S.spokenLanguage)
            .accessibilityValue(value)
            .accessibilityIdentifier("settings-spoken-language")
        }
    }

    private var permissions: some View {
        section(S.permissions, footer: S.permissionsFooter) {
            ForEach(Permission.allCases, id: \.self) { p in
                let a = access[p] ?? p.access
                Group {
                    if typeSize.isAccessibilitySize {
                        VStack(alignment: .leading, spacing: 2) {
                            rowTitle(p.name)
                            permissionState(p, a)
                        }
                    } else {
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            rowTitle(p.name)
                            Spacer(minLength: 12)
                            permissionState(p, a)
                        }
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .accessibilityElement(children: .combine)
                .accessibilityValue(a == .on ? S.accessOn : a == .off ? S.accessOff : a == .restricted ? S.accessRestricted : S.accessNotAsked)
            }
        }
    }

    /// How a permission stands, in a word; a word to press when there is something to do about it.
    @ViewBuilder private func permissionState(_ p: Permission, _ a: Permission.Access) -> some View {
        switch a {
        case .on:
            Text(S.accessOn).foregroundStyle(Theme.muted)
        case .off:
            Button(S.openSettings) { Permission.openSettings() }.foregroundStyle(Theme.accent)
        case .restricted:
            Text(S.accessRestricted).foregroundStyle(Theme.muted)
        case .notAsked:
            Button(S.allow) { Task { _ = await p.request(); recheck() } }.foregroundStyle(Theme.accent)
        }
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
