import SwiftUI
import YogurtKit

/// Which folders a meeting is in: every folder, the ones it is in checked, and New folder at the end. A tap puts it
/// in or takes it out; a meeting can be in more than one, as on the computer. With an older Yogurt on the computer
/// there is no New folder, and one line says the computer needs updating.
struct FolderPickerSheet: View {
    let meetingId: String
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var creating: FolderDraft?
    /// what the last tap needs said: the change waits for the computer, or it couldn't be saved
    @State private var note: String?
    @ScaledMetric(relativeTo: .body) private var glyphWidth: CGFloat = 28

    var body: some View {
        let _ = model.revision
        let folders = model.phoneFolders()
        let chosen = Set(model.phoneFolders(of: meetingId).map(\.id))
        let canEdit = model.canEditFolders
        NavigationStack {
            List {
                Section {
                    ForEach(folders) { folder in
                        choice(folder, on: chosen.contains(folder.id))
                    }
                    if canEdit {
                        Button { creating = FolderDraft() } label: {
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
                        .accessibilityIdentifier("folder-picker-new")
                    }
                } footer: {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(S.manyFolders)
                        if !canEdit {
                            Text(S.foldersNeedUpdate).accessibilityIdentifier("folder-picker-need-update")
                        }
                        if let note {
                            Text(note).accessibilityIdentifier("folder-picker-note")
                        }
                    }
                }
                .listRowBackground(Theme.card)
            }
            .listStyle(.insetGrouped)
            .environment(\.defaultMinListRowHeight, 50)
            .scrollContentBackground(.hidden)
            .background(Theme.bg)
            .navigationTitle(S.addToFolder)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    // closing the sheet, not committing anything (each tap above is already saved): plain ink
                    Button(S.done) { dismiss() }
                        .tint(Theme.ink)
                }
            }
            .sheet(item: $creating) { draft in
                // a folder made from here takes the meeting straight away
                FolderEditView(draft: draft) { folder in set(folder, holds: true) }
            }
        }
        .tint(Theme.accent)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func choice(_ folder: Folder, on: Bool) -> some View {
        Button { set(folder, holds: !on) } label: {
            HStack(spacing: 12) {
                FolderGlyph(appearance: folder.appearance)
                    .frame(width: glyphWidth)
                Text(folder.name)
                    .foregroundStyle(Theme.ink)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                Image(systemName: "checkmark")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Theme.accent)
                    .opacity(on ? 1 : 0)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(folder.name)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("folder-choice-\(folder.id)")
    }

    private func set(_ folder: Folder, holds: Bool) {
        do {
            note = try model.setFolder(folder, holds: holds, meeting: meetingId)
        } catch {
            note = S.cantAddToFolder
        }
    }
}
