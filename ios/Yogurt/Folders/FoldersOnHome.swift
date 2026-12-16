import SwiftUI
import YogurtKit

/// Home's quiet filter row with folders on the phone, and the place folders are made and looked after: All meetings,
/// each folder with its dot and the Trash when it holds something scroll sideways; at the end of the row, always in
/// reach and never scrolled away, one small button opens the list of folders, where each can be changed and a new one
/// made. Pressing and holding a folder is the shortcut: Change icon, Rename and Delete, as its menu on the computer.
/// Before the first folder exists the row is only "New folder" (with the Trash and All meetings when there is a Trash).
/// With an older Yogurt on the computer, folders can't be made or changed from here, so neither is offered.
struct HomeFolderRow: View {
    let folders: [Folder]
    /// folders can be made, changed and deleted from here
    let canEdit: Bool
    let hasTrash: Bool
    /// the folder whose meetings are showing, if one is
    let selected: String?
    let trashSelected: Bool
    let pickAll: () -> Void
    let pickFolder: (String) -> Void
    let pickTrash: () -> Void
    let manage: () -> Void
    let create: () -> Void
    /// the folder, and whether its name is what is being changed
    let edit: (Folder, Bool) -> Void
    let delete: (Folder) -> Void

    var body: some View {
        HStack(spacing: 0) {
            chips
            // outside the scrolling part, so it is there however many folders there are
            if !folders.isEmpty { manageButton }
        }
        .padding(.leading, -20)
        .padding(.trailing, folders.isEmpty ? -20 : -12)
    }

    private var chips: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 2) {
                // with nothing to choose between, "All meetings" would be a filter of one
                if !folders.isEmpty || hasTrash {
                    chip(S.allMeetings, on: selected == nil && !trashSelected, action: pickAll)
                        .accessibilityIdentifier("home-filter-all")
                }
                ForEach(folders) { folder in
                    chip(folder.name, dot: folder.appearance.color, on: selected == folder.id) { pickFolder(folder.id) }
                        .modifier(FolderEditMenu(on: canEdit, edit: { rename in edit(folder, rename) }, delete: { delete(folder) }))
                        .accessibilityIdentifier("home-filter-\(folder.id)")
                }
                if hasTrash {
                    chip(S.trash, on: trashSelected, action: pickTrash)
                        .accessibilityIdentifier("home-filter-trash")
                }
                // the way to the first folder; after that, folders are made in the list the end button opens
                if folders.isEmpty && canEdit { newButton }
            }
            .padding(.leading, 20)
            .padding(.trailing, folders.isEmpty ? 20 : 8)
        }
        .scrollIndicators(.hidden)
    }

    private func chip(_ name: String, dot: FolderColor? = nil, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                // the name is read first: the dot is quiet, and has its full colour only on the filter showing
                if let dot { FolderDot(color: dot, quiet: !on) }
                Text(name).lineLimit(1)
            }
            // quiet words in a row: only the one showing has a soft neutral fill, and the accent stays with Record
            .font(.footnote.weight(.medium))
            .foregroundStyle(on ? Theme.ink : Theme.muted)
            .padding(.horizontal, 11)
            .frame(minHeight: 30)
            .background(on ? Theme.control : .clear, in: Capsule())
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    /// "New folder", in the row's own quiet words: the way to the first folder and to every one after it.
    private var newButton: some View {
        Button(action: create) {
            HStack(spacing: 5) {
                Image(systemName: "plus")
                    .font(.caption.weight(.semibold))
                    .accessibilityHidden(true)
                Text(S.newFolder).lineLimit(1)
            }
            .font(.footnote.weight(.medium))
            .foregroundStyle(Theme.muted)
            .padding(.horizontal, 11)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("home-new-folder")
    }

    private var manageButton: some View {
        Button(action: manage) {
            // "more about folders": the list, where each can be changed and a new one made
            Image(systemName: "ellipsis")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.muted)
                .frame(minWidth: 44, minHeight: 44)
                .background(Theme.bg)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(S.folders)
        .accessibilityIdentifier("home-folders")
    }
}

/// A folder's long press: Change icon, Rename and Delete, as its menu on the computer. No menu at all while folders
/// can't be changed from here.
struct FolderEditMenu: ViewModifier {
    let on: Bool
    /// true when the name is what is being changed
    let edit: (Bool) -> Void
    let delete: () -> Void

    @ViewBuilder func body(content: Content) -> some View {
        if on {
            content.contextMenu {
                Button { edit(false) } label: { Label(S.changeIcon, systemImage: "paintpalette") }
                Button { edit(true) } label: { Label(S.rename, systemImage: "pencil") }
                Button(role: .destructive) { delete() } label: { Label(S.deleteFolder, systemImage: "trash") }
            }
        } else {
            content
        }
    }
}

/// A meeting row's quiet line with its folders at the end: "9:05 AM · 3 min · ● Team", each dot in the folder's colour.
/// Only for a row that names its folders (`RowFolders.inline`); with none to name it is the plain line.
@MainActor
enum FolderMeta {
    static func text(_ meta: String, folders: [Folder]) -> Text {
        guard !folders.isEmpty else { return Text(meta) }
        var line = AttributedString(meta)
        var spoken = meta
        // two by name, the rest as a count, as on the computer
        for folder in folders.prefix(2) {
            line += AttributedString(" · ")
            var dot = AttributedString("●\u{00A0}")
            dot.foregroundColor = FolderStyle.ink(folder.appearance.color)
            line += dot
            line += AttributedString(folder.name)
            spoken += ", " + folder.name
        }
        if folders.count > 2 {
            let more = " +" + String(folders.count - 2)
            line += AttributedString(more)
            spoken += more
        }
        // VoiceOver reads the names, not the dots
        return Text(line).accessibilityLabel(Text(spoken))
    }
}

/// Under a note's title with folders on the phone: each folder the note is in as a pill in its colour, or a quiet
/// "Add to folder" when it is in none. A tap on any of them opens the folder picker.
struct NoteFolderPills: View {
    let meetingId: String
    let pick: () -> Void
    @Environment(AppModel.self) private var model

    var body: some View {
        let _ = model.revision
        let folders = model.phoneFolders(of: meetingId)
        if folders.isEmpty {
            Button(action: pick) {
                HStack(spacing: 6) {
                    Image(systemName: "folder").font(.caption2).accessibilityHidden(true)
                    Text(S.addToFolder).lineLimit(2)
                }
                .font(.caption.weight(.medium))
                .foregroundStyle(Theme.muted)
                .padding(.horizontal, 9)
                .padding(.vertical, 3)
                .frame(minHeight: 24)
                .overlay(RoundedRectangle(cornerRadius: Theme.Radius.pill, style: .continuous).strokeBorder(Theme.line))
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            // a full-height place to tap, without pushing the lines around it apart
            .padding(.vertical, -10)
            .accessibilityIdentifier("note-add-to-folder")
        } else {
            ForEach(folders) { folder in
                let spoken = S.folder + ", " + folder.name
                Button(action: pick) {
                    FolderPill(folder: folder)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.vertical, -10)
                .accessibilityLabel(spoken)
                .accessibilityIdentifier("note-folder-\(folder.id)")
            }
        }
    }
}

/// A Home row's long press with folders on the phone: Add to folder. With them off, or for a meeting in the Trash, the
/// row has no menu at all.
struct FolderRowMenu: ViewModifier {
    let on: Bool
    let pick: () -> Void

    @ViewBuilder func body(content: Content) -> some View {
        if FolderFeature.isOn && on {
            content.contextMenu {
                Button(action: pick) { Label(S.addToFolder, systemImage: "folder") }
            }
        } else {
            content
        }
    }
}

/// The meeting a row's long press picked folders for.
struct FolderPick: Identifiable {
    let id = UUID()
    let meetingId: String
}

/// Home's folder sheets: the picker for one meeting, the folders list, the editor for a new folder or one the row's
/// menu picked, and the question before a folder is deleted. None opens with folders off.
struct HomeFolderSheets: ViewModifier {
    @Binding var picking: FolderPick?
    @Binding var showFolders: Bool
    @Binding var editing: FolderDraft?
    @Binding var deleting: Folder?
    /// a folder was tapped in the list: show its meetings
    let open: (String) -> Void

    func body(content: Content) -> some View {
        content
            .sheet(item: $picking) { pick in FolderPickerSheet(meetingId: pick.meetingId) }
            .sheet(isPresented: $showFolders) { FoldersSheet(open: open) }
            .sheet(item: $editing) { draft in FolderEditView(draft: draft) }
            .modifier(FolderDeleteQuestion(folder: $deleting))
    }
}

/// Asks before a folder is deleted, in the edit screen's own words: it says the folder is deleted on the computer too
/// (when one is paired) and that its meetings stay.
struct FolderDeleteQuestion: ViewModifier {
    @Binding var folder: Folder?
    @Environment(AppModel.self) private var model
    @State private var failed = false

    /// up while there is a folder to ask about
    private var asking: Binding<Bool> {
        Binding(get: { folder != nil }, set: { on in if !on { folder = nil } })
    }

    func body(content: Content) -> some View {
        content
            .confirmationDialog(folder.map { S.deleteFolderTitle($0.name) } ?? "", isPresented: asking,
                                titleVisibility: .visible, presenting: folder) { picked in
                Button(S.deleteFolder, role: .destructive) {
                    do { try model.deleteFolder(picked) } catch { failed = true }
                }
                Button(S.cancel, role: .cancel) {}
            } message: { _ in
                Text(model.deleteFolderBody)
            }
            .alert(S.cantDeleteFolder, isPresented: $failed) {
                Button(S.done, role: .cancel) {}
            }
    }
}
