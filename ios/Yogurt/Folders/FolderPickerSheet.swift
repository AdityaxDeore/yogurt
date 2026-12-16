import SwiftUI
import YogurtKit

/// Which folders a meeting is in, in the card: one list with every folder as a row, the ones it is in ticked, and
/// New folder as its last row. A tap puts it in or takes it out, and is saved as it is made; a meeting can be in more than one, as on the
/// computer. With an older Yogurt on the computer there is no New folder, and one line says the computer needs
/// updating. With many folders the rows scroll under the card's title.
struct FolderPickerSheet: View {
    let meetingId: String
    let close: () -> Void
    @Environment(AppModel.self) private var model
    @State private var creating: FolderDraft?
    /// what the last tap needs said: the change waits for the computer, or it couldn't be saved
    @State private var note: String?
    @ScaledMetric(relativeTo: .body) private var glyphWidth: CGFloat = 24
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let _ = model.revision
        let folders = model.engine.foldersForFiling(in: model.store)
        let chosen = Set(model.phoneFolders(of: meetingId).map(\.id))
        let canEdit = model.canEditFolders
        let needsUpdate = model.engine.takesFolderEdits == false
        ModalCard(title: S.addToFolder, close: close) {
            VStack(alignment: .leading, spacing: CardLayout.buttonGap) {
                if canEdit || !folders.isEmpty {
                    CardGroup {
                        ForEach(Array(folders.enumerated()), id: \.element.id) { index, folder in
                            choice(folder, on: chosen.contains(folder.id), first: index == 0)
                        }
                        if canEdit {
                            CardOption(title: S.newFolder, accent: true, first: folders.isEmpty,
                                       action: { creating = FolderDraft() }) {
                                if !typeSize.isAccessibilitySize {
                                    Image(systemName: "plus")
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(Theme.accent)
                                        .frame(width: glyphWidth)
                                        .accessibilityHidden(true)
                                }
                            }
                            .accessibilityIdentifier("folder-picker-new")
                        }
                    }
                }
                if needsUpdate || note != nil {
                    VStack(alignment: .leading, spacing: 6) {
                        if needsUpdate {
                            Text(S.foldersNeedUpdate).accessibilityIdentifier("folder-picker-need-update")
                        }
                        if let note {
                            Text(note).accessibilityIdentifier("folder-picker-note")
                        }
                    }
                    .font(.footnote)
                    .foregroundStyle(Theme.muted)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 14)
                    .padding(.top, 2)
                }
            }
        }
        // while the card for a new folder is up, this one steps back: one card at a time on the screen
        .opacity(creating == nil ? 1 : 0)
        .animation(.easeOut(duration: 0.15), value: creating == nil)
        .modalCard(item: $creating, dims: false) { draft, done in
            // a folder made from here takes the meeting straight away
            FolderEditView(draft: draft, made: { folder in set(folder, holds: true) }, close: done)
        }
    }

    private func choice(_ folder: Folder, on: Bool, first: Bool) -> some View {
        CardOption(title: folder.name, selected: on, first: first, action: { set(folder, holds: !on) }) {
            // at very large text the name has the row
            if !typeSize.isAccessibilitySize {
                FolderGlyph(appearance: folder.appearance)
                    .frame(width: glyphWidth)
            }
        }
        .accessibilityLabel(folder.name)
        .accessibilityIdentifier("folder-choice-\(folder.id)")
    }

    private func set(_ folder: Folder, holds: Bool) {
        guard model.engine.foldersForFiling(in: model.store).contains(where: { $0.id == folder.id }) else { return }
        do {
            note = try model.setFolder(folder, holds: holds, meeting: meetingId)
        } catch {
            note = S.cantAddToFolder
        }
    }
}
