import SwiftUI
import YogurtKit

/// Every folder with its icon, name and how many meetings it holds, and New folder at the end. Each can be changed
/// ("…", or press and hold) and deleted (swipe, or press and hold). The rows are set as the card's are: each icon on a
/// small tile of its own colour, and the names in the card's medium weight. With an older Yogurt on the computer none
/// of that is offered, and one quiet line at the foot says the computer needs updating. The same place says when a
/// change made here is waiting for the computer.
struct FoldersList: View {
    let open: (String) -> Void
    @Environment(AppModel.self) private var model
    @State private var editing: FolderDraft?
    @State private var deleting: Folder?
    @State private var launched = false
    /// the small tile a folder's icon stands on
    @ScaledMetric(relativeTo: .body) private var tile: CGFloat = 30
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let _ = model.revision
        let folders = model.phoneFolders()
        let counts = model.folderCounts()
        // meetings still coming from the computer: a folder with none yet shows no count, not "0"
        let stillComing = model.engine.status.meetingsStillComing(holdsMeetings: true)
        // an older Yogurt on the computer can't take folders made or changed here: they are only listed
        let canEdit = model.canEditFolders
        let waiting = canEdit && model.folderChangesWait
        List {
            Section {
                ForEach(folders) { folder in
                    row(folder, count: counts[folder.id] ?? 0, stillComing: stillComing, canEdit: canEdit)
                        .modifier(FolderEditMenu(on: canEdit, edit: { rename in editing = FolderDraft(folder: folder, rename: rename) },
                                                 delete: { deleting = folder }))
                        // asks first, so the row stays where it is until the answer
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            if canEdit {
                                Button { deleting = folder } label: { Label(S.deleteFolder, systemImage: "trash") }
                                    .tint(Theme.danger)
                            }
                        }
                }
                if canEdit {
                    Button { editing = FolderDraft() } label: {
                        HStack(spacing: 12) {
                            if !typeSize.isAccessibilitySize {
                                Image(systemName: "plus")
                                    .font(.subheadline.weight(.semibold))
                                    .frame(width: tile, height: tile)
                                    .background(Theme.accentSoft, in: RoundedRectangle(cornerRadius: tile * 0.3, style: .continuous))
                                    .accessibilityHidden(true)
                            }
                            Text(S.newFolder)
                                .font(.body.weight(.medium))
                                .multilineTextAlignment(.leading)
                            Spacer(minLength: 0)
                        }
                        .foregroundStyle(Theme.accent)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("folders-new")
                }
            } footer: {
                if !canEdit {
                    Text(S.foldersNeedUpdate)
                        .accessibilityIdentifier("folders-need-update")
                } else if waiting {
                    // as under a meeting's notes: the change is kept here and goes when the two next connect
                    Text(S.changeQueued)
                        .accessibilityIdentifier("folders-waiting")
                }
            }
            .listRowBackground(Theme.card)
        }
        .listStyle(.insetGrouped)
        .environment(\.defaultMinListRowHeight, 52)
        .scrollContentBackground(.hidden)
        .background(Theme.bg)
        .tint(Theme.accent)
        .modalCard(item: $editing) { draft, close in FolderEditView(draft: draft, close: close) }
        .modifier(FolderDeleteQuestion(folder: $deleting))
        .onAppear(perform: applyLaunch)
    }

    private func row(_ folder: Folder, count: Int, stillComing: Bool, canEdit: Bool) -> some View {
        let unknown = count == 0 && stillComing
        let spoken = unknown ? "" : S.meetingCount(count)
        let large = typeSize.isAccessibilitySize
        let tap: () -> Void = { open(folder.id) }
        return Group {
            if large {
                // very large text: the name has a line of its own across the whole row, so it breaks between words and
                // not inside one; the icon, the count and the menu sit on a second line under it
                VStack(alignment: .leading, spacing: 4) {
                    Button(action: tap) {
                        Text(folder.name)
                            .font(.body.weight(.medium))
                            .foregroundStyle(Theme.ink)
                            .lineLimit(3)
                            .minimumScaleFactor(0.8)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(folder.name)
                    .accessibilityValue(spoken)
                    .accessibilityIdentifier("folder-row-\(folder.id)")
                    HStack(spacing: 12) {
                        glyph(folder)
                        Text(verbatim: unknown ? "" : "\(count)")
                            .font(.subheadline)
                            .monospacedDigit()
                            .foregroundStyle(Theme.muted)
                            .accessibilityHidden(true)
                        Spacer(minLength: 8)
                        if canEdit { editButton(folder) }
                    }
                    .frame(minHeight: 44)
                }
                .padding(.vertical, 4)
            } else {
                HStack(spacing: 4) {
                    Button(action: tap) {
                        HStack(spacing: 12) {
                            glyph(folder)
                            Text(folder.name)
                                .font(.body.weight(.medium))
                                .foregroundStyle(Theme.ink)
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
                    if canEdit { editButton(folder) }
                }
            }
        }
    }

    /// A folder's icon on a small tile of its own colour, as the card shows the one picked.
    private func glyph(_ folder: Folder) -> some View {
        FolderGlyph(appearance: folder.appearance)
            .font(.subheadline)
            .frame(width: tile, height: tile)
            .background(FolderStyle.tint(folder.appearance.color),
                        in: RoundedRectangle(cornerRadius: tile * 0.3, style: .continuous))
    }

    /// "…" beside a folder that a tap opens: the way to its name, icon and colour.
    private func editButton(_ folder: Folder) -> some View {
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

    /// DEBUG launch arguments for captures: `-newFolder YES` opens the editor empty, `-editFolder <id>` on that folder.
    private func applyLaunch() {
        #if DEBUG
        guard !launched else { return }
        launched = true
        let d = UserDefaults.standard
        var draft: FolderDraft?
        guard model.canEditFolders else { return }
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
