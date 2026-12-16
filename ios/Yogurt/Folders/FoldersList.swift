import SwiftUI
import YogurtKit

/// Every folder with its icon, name and how many meetings it holds, and New folder at the end. Each can be changed
/// ("…", or press and hold) and deleted (swipe, or press and hold). One quiet line at the foot says folders made or
/// changed here stay on this iPhone for now.
struct FoldersList: View {
    /// A folder was tapped: show its meetings. Without it a tap opens the folder to edit.
    var open: ((String) -> Void)? = nil
    @Environment(AppModel.self) private var model
    @State private var editing: FolderDraft?
    @State private var deleting: PhoneFolder?
    @State private var launched = false
    @ScaledMetric(relativeTo: .body) private var glyphWidth: CGFloat = 28
    @Environment(\.dynamicTypeSize) private var typeSize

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
                        .contextMenu {
                            Button { editing = FolderDraft(folder: folder) } label: { Label(S.changeIcon, systemImage: "paintpalette") }
                            Button { editing = FolderDraft(folder: folder, rename: true) } label: { Label(S.rename, systemImage: "pencil") }
                            Button(role: .destructive) { deleting = folder } label: { Label(S.deleteFolder, systemImage: "trash") }
                        }
                        // asks first, so the row stays where it is until the answer
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button { deleting = folder } label: { Label(S.deleteFolder, systemImage: "trash") }
                                .tint(Theme.danger)
                        }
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
        .modifier(FolderDeleteQuestion(folder: $deleting))
        .onAppear(perform: applyLaunch)
    }

    private func row(_ folder: PhoneFolder, count: Int, stillComing: Bool) -> some View {
        let unknown = count == 0 && stillComing
        let counted = unknown ? "" : S.meetingCount(count)
        let spoken = folder.madeHere ? (unknown ? S.onPhoneOnly : counted + ", " + S.onPhoneOnly) : counted
        let large = typeSize.isAccessibilitySize
        let tap: () -> Void = { if let open { open(folder.id) } else { editing = FolderDraft(folder: folder) } }
        return Group {
            if large {
                // very large text: the name has a line of its own across the whole row, so it breaks between words and
                // not inside one; the icon, the count and the menu sit on a second line under it
                VStack(alignment: .leading, spacing: 4) {
                    Button(action: tap) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(folder.name)
                                .foregroundStyle(Theme.ink)
                                .lineLimit(3)
                                .minimumScaleFactor(0.8)
                            if folder.madeHere {
                                Text(S.onPhoneOnly)
                                    .font(.footnote)
                                    .foregroundStyle(Theme.muted)
                            }
                        }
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
                        FolderGlyph(appearance: folder.appearance)
                        Text(verbatim: unknown ? "" : "\(count)")
                            .font(.subheadline)
                            .monospacedDigit()
                            .foregroundStyle(Theme.muted)
                            .accessibilityHidden(true)
                        Spacer(minLength: 8)
                        if open != nil { editButton(folder) }
                    }
                }
                .padding(.vertical, 4)
            } else {
                HStack(spacing: 4) {
                    Button(action: tap) {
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
                    if open != nil { editButton(folder) }
                }
            }
        }
    }

    /// "…" beside a folder that a tap opens: the way to its name, icon and colour.
    private func editButton(_ folder: PhoneFolder) -> some View {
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
