import SwiftUI
import YogurtKit

/// A new folder, or one being changed: its name, icon and colour (the computer's sets), and Delete for one that exists.
/// Deleting asks first, and says the folder is deleted on the computer too and that its meetings stay.
struct FolderEditView: View {
    let draft: FolderDraft
    /// a new folder was made
    let made: (Folder) -> Void
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var appearance: FolderAppearance
    @State private var confirmDelete = false
    @State private var problem: String?
    @FocusState private var nameFocused: Bool
    @Environment(\.dynamicTypeSize) private var typeSize

    init(draft: FolderDraft, made: @escaping (Folder) -> Void = { _ in }) {
        self.draft = draft
        self.made = made
        _name = State(initialValue: draft.folder?.name ?? "")
        _appearance = State(initialValue: draft.folder?.appearance ?? FolderAppearance.standard)
    }

    var body: some View {
        let blank = Folder.name(name).isEmpty
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    nameField
                    heading(S.folderIcon)
                    iconGrid
                    heading(S.folderColor)
                    colorGrid
                    if let problem {
                        Text(problem)
                            .font(.footnote)
                            .foregroundStyle(Theme.danger)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 16)
                            .accessibilityIdentifier("folder-problem")
                    }
                    if draft.folder != nil { deleteButton }
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 32)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Theme.bg)
            .navigationTitle(draft.folder == nil ? S.newFolder : S.folder)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                // The system's own two places for a sheet's buttons, with the system's roles, so each iOS draws them
                // as it draws its own: from iOS 26 a close mark and a tinted tick, before that the words "Cancel" and
                // "Save". Cancel is plain ink; the tick is the screen's one accent and is dimmed until there is a name.
                ToolbarItem(placement: .cancellationAction) {
                    if #available(iOS 26.0, *) {
                        Button(role: .cancel) { dismiss() } label: {
                            Label(S.cancel, systemImage: "xmark")
                        }
                        .tint(Theme.ink)
                        .accessibilityIdentifier("folder-cancel")
                    } else {
                        Button(S.cancel, role: .cancel) { dismiss() }
                            .tint(Theme.ink)
                            .accessibilityIdentifier("folder-cancel")
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if #available(iOS 26.0, *) {
                        Button(role: .confirm) { save() } label: {
                            Label(draft.folder == nil ? S.createFolder : S.save, systemImage: "checkmark")
                        }
                        .disabled(blank)
                        .accessibilityIdentifier("folder-save")
                    } else {
                        Button(S.save) { save() }
                            .fontWeight(.semibold)
                            .disabled(blank)
                            .accessibilityIdentifier("folder-save")
                    }
                }
            }
        }
        .tint(Theme.accent)
        .onAppear(perform: appeared)
    }

    private var nameField: some View {
        HStack(spacing: 10) {
            FolderGlyph(appearance: appearance)
                .font(.body)
            TextField(S.folderName, text: $name)
                .focused($nameFocused)
                .submitLabel(.done)
                .onSubmit { nameFocused = false }
                .foregroundStyle(Theme.ink)
                .accessibilityIdentifier("folder-name")
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 50)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func heading(_ title: String) -> some View {
        Text(title)
            .font(.caption.weight(.semibold))
            .textCase(.uppercase)
            .tracking(0.6)
            .foregroundStyle(Theme.muted)
            .padding(.top, 24)
            .padding(.bottom, 10)
            .accessibilityAddTraits(.isHeader)
    }

    /// A fixed number across, so every row is full: the 24 icons are four rows of six (eight of three at very large
    /// text, where six would not have room), and the eight colours one row (two of four at very large text).
    private func columns(_ count: Int, spacing: CGFloat) -> [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: spacing), count: count)
    }

    private var iconGrid: some View {
        LazyVGrid(columns: columns(typeSize.isAccessibilitySize ? 3 : 6, spacing: 8), spacing: 8) {
            ForEach(FolderIcon.allCases, id: \.self) { icon in
                let on = appearance.icon == icon
                Button { appearance.icon = icon } label: {
                    Image(systemName: FolderStyle.symbol(icon))
                        .font(.body)
                        .foregroundStyle(on ? FolderStyle.ink(appearance.color) : Theme.muted)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(on ? FolderStyle.tint(appearance.color) : Theme.card,
                                    in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay {
                            if on {
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .strokeBorder(FolderStyle.ink(appearance.color), lineWidth: 1.5)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(icon.label)
                .accessibilityAddTraits(on ? .isSelected : [])
                .accessibilityIdentifier("folder-icon-\(icon.rawValue)")
            }
        }
    }

    private var colorGrid: some View {
        LazyVGrid(columns: columns(typeSize.isAccessibilitySize ? 4 : 8, spacing: 0), spacing: 8) {
            ForEach(FolderColor.allCases, id: \.self) { color in
                let on = appearance.color == color
                Button { appearance.color = color } label: {
                    Circle()
                        .fill(FolderStyle.ink(color))
                        .frame(width: 26, height: 26)
                        .padding(6)
                        .overlay {
                            if on { Circle().strokeBorder(FolderStyle.ink(color), lineWidth: 2) }
                        }
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(color.label)
                .accessibilityAddTraits(on ? .isSelected : [])
                .accessibilityIdentifier("folder-color-\(color.rawValue)")
            }
        }
    }

    private var deleteButton: some View {
        Button(role: .destructive) {
            nameFocused = false
            confirmDelete = true
        } label: {
            Text(S.deleteFolder)
                .font(.body.weight(.medium))
                .foregroundStyle(Theme.danger)
                .frame(maxWidth: .infinity, minHeight: 50)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.top, 28)
        .accessibilityIdentifier("folder-delete")
        // asked from the button itself, so the question comes up where the button is, at the foot
        .confirmationDialog(S.deleteFolderTitle(draft.folder?.name ?? ""), isPresented: $confirmDelete, titleVisibility: .visible) {
            Button(S.deleteFolder, role: .destructive) { delete() }
            Button(S.cancel, role: .cancel) {}
        } message: {
            Text(model.deleteFolderBody)
        }
    }

    private func appeared() {
        // a new folder, and one being renamed, start with the keyboard up, on the name
        if draft.folder == nil || draft.rename { nameFocused = true }
        #if DEBUG
        // for captures: `-confirmDeleteFolder YES` with `-editFolder <id>` shows the question
        if draft.folder != nil, UserDefaults.standard.bool(forKey: "confirmDeleteFolder") {
            Task {
                try? await Task.sleep(for: .milliseconds(700))
                confirmDelete = true
            }
        }
        #endif
    }

    private func save() {
        do {
            if let folder = draft.folder {
                try model.saveFolder(folder, name: name, appearance: appearance)
            } else {
                let folder = try model.createFolder(name: name, appearance: appearance)
                made(folder)
            }
            dismiss()
        } catch {
            if let folder = draft.folder {
                problem = Folder.name(name) != folder.name ? S.cantRenameFolder : S.cantChangeFolderIcon
            } else {
                problem = S.cantCreateFolder
            }
        }
    }

    private func delete() {
        guard let folder = draft.folder else { return }
        do {
            try model.deleteFolder(folder)
            dismiss()
        } catch {
            problem = S.cantDeleteFolder
        }
    }
}
