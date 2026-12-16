import SwiftUI
import YogurtKit

/// Every folder with its icon, name and how many meetings it holds, and New folder at the end. One quiet line at the
/// foot says folders made or changed here stay on this iPhone for now.
struct FoldersList: View {
    /// A folder was tapped: show its meetings. Without it (in Settings) a tap opens the folder to edit.
    var open: ((String) -> Void)? = nil
    @Environment(AppModel.self) private var model
    @State private var editing: FolderDraft?
    @State private var launched = false
    @ScaledMetric(relativeTo: .body) private var glyphWidth: CGFloat = 28

    var body: some View {
        let _ = model.revision
        let folders = model.phoneFolders()
        let counts = model.folderCounts()
        // meetings still coming from the computer: a folder with none yet shows no count, not "0"
        let stillComing = model.engine.status.meetingsStillComing(holdsMeetings: true)
        List {
            Section {
                ForEach(folders) { folder in
                    row(folder, count: counts[folder.id] ?? 0, stillComing: stillComing)
                }
                Button { editing = FolderDraft() } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "plus")
                            .frame(width: glyphWidth)
                            .accessibilityHidden(true)
                        Text(S.newFolder)
                        Spacer(minLength: 0)
                    }
                    .foregroundStyle(Theme.accent)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("folders-new")
            } footer: {
                Text(S.foldersStayHere)
                    .accessibilityIdentifier("folders-stay-here")
            }
            .listRowBackground(Theme.card)
        }
        .listStyle(.insetGrouped)
        .environment(\.defaultMinListRowHeight, 50)
        .scrollContentBackground(.hidden)
        .background(Theme.bg)
        .tint(Theme.accent)
        .sheet(item: $editing) { draft in FolderEditView(draft: draft) }
        .onAppear(perform: applyLaunch)
    }

    private func row(_ folder: PhoneFolder, count: Int, stillComing: Bool) -> some View {
        let unknown = count == 0 && stillComing
        let counted = unknown ? "" : S.meetingCount(count)
        let spoken = folder.madeHere ? (unknown ? S.onPhoneOnly : counted + ", " + S.onPhoneOnly) : counted
        return HStack(spacing: 4) {
            Button {
                if let open { open(folder.id) } else { editing = FolderDraft(folder: folder) }
            } label: {
                HStack(spacing: 12) {
                    FolderGlyph(appearance: folder.appearance)
                        .frame(width: glyphWidth)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(folder.name)
                            .foregroundStyle(Theme.ink)
                        if folder.madeHere {
                            Text(S.onPhoneOnly)
                                .font(.footnote)
                                .foregroundStyle(Theme.muted)
                        }
                    }
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    Text(verbatim: unknown ? "" : "\(count)")
                        .font(.subheadline)
                        .monospacedDigit()
                        .foregroundStyle(Theme.muted)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(folder.name)
            .accessibilityValue(spoken)
            .accessibilityIdentifier("folder-row-\(folder.id)")
            if open != nil {
                Button { editing = FolderDraft(folder: folder) } label: {
                    Image(systemName: "ellipsis")
                        .foregroundStyle(Theme.muted)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(S.more)
                .accessibilityValue(folder.name)
                .accessibilityIdentifier("folder-edit-\(folder.id)")
            }
        }
    }

    /// DEBUG launch arguments for captures: `-newFolder YES` opens the editor empty, `-editFolder <id>` on that folder.
    private func applyLaunch() {
        #if DEBUG
        guard !launched else { return }
        launched = true
        let d = UserDefaults.standard
        var draft: FolderDraft?
        if d.bool(forKey: "newFolder") { draft = FolderDraft() }
        if let id = d.string(forKey: "editFolder"), let folder = model.phoneFolders().first(where: { $0.id == id }) {
            draft = FolderDraft(folder: folder)
        }
        guard let draft else { return }
        // once this list's own sheet has finished opening
        Task {
            try? await Task.sleep(for: .milliseconds(700))
            editing = draft
        }
        #endif
    }
}

/// The folders list as a sheet over Home. Tapping a folder closes it and shows that folder's meetings.
struct FoldersSheet: View {
    let open: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            FoldersList(open: { id in
                dismiss()
                open(id)
            })
            .navigationTitle(S.folders)
            .toolbar(.hidden, for: .navigationBar)
            .safeAreaInset(edge: .top, spacing: 0) { SheetHeader(title: S.folders) }
        }
    }
}
