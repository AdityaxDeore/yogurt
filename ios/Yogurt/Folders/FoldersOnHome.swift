import SwiftUI
import YogurtKit

/// Home's quiet filter row with folders on the phone: All meetings, each folder with its dot, the Trash when it holds
/// something, and one small button at the end that opens the folders list.
struct HomeFolderRow: View {
    let folders: [PhoneFolder]
    let hasTrash: Bool
    /// the folder whose meetings are showing, if one is
    let selected: String?
    let trashSelected: Bool
    let pickAll: () -> Void
    let pickFolder: (String) -> Void
    let pickTrash: () -> Void
    let manage: () -> Void

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                chip(S.allMeetings, on: selected == nil && !trashSelected, action: pickAll)
                    .accessibilityIdentifier("home-filter-all")
                ForEach(folders) { folder in
                    chip(folder.name, dot: folder.appearance.color, on: selected == folder.id) { pickFolder(folder.id) }
                        .accessibilityIdentifier("home-filter-\(folder.id)")
                }
                if hasTrash {
                    chip(S.trash, on: trashSelected, action: pickTrash)
                        .accessibilityIdentifier("home-filter-trash")
                }
                if !folders.isEmpty { manageButton }
            }
            .padding(.horizontal, 20)
        }
        .scrollIndicators(.hidden)
        .padding(.horizontal, -20)
    }

    private func chip(_ name: String, dot: FolderColor? = nil, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let dot { FolderDot(color: dot) }
                Text(name).lineLimit(1)
            }
            .font(.subheadline.weight(.medium))
            .foregroundStyle(on ? Theme.accent : Theme.written)
            .padding(.horizontal, 13)
            .frame(minHeight: 32)
            .background(on ? Theme.accentSoft : Theme.card, in: Capsule())
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private var manageButton: some View {
        Button(action: manage) {
            Image(systemName: "folder")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Theme.muted)
                .frame(minWidth: 32, minHeight: 32)
                .background(Theme.card, in: Circle())
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(S.folders)
        .accessibilityIdentifier("home-folders")
    }
}

/// A meeting row's quiet line with its folders at the end: "9:05 AM · 3 min · ● Team", each dot in the folder's colour.
@MainActor
enum FolderMeta {
    static func text(_ meta: String, folders: [PhoneFolder]) -> Text {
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

/// Home's two folder sheets: the picker for one meeting, and the folders list. Neither opens with folders off.
struct HomeFolderSheets: ViewModifier {
    @Binding var picking: FolderPick?
    @Binding var showFolders: Bool
    /// a folder was tapped in the list: show its meetings
    let open: (String) -> Void

    func body(content: Content) -> some View {
        content
            .sheet(item: $picking) { pick in FolderPickerSheet(meetingId: pick.meetingId) }
            .sheet(isPresented: $showFolders) { FoldersSheet(open: open) }
    }
}
