import Foundation

// Folders are the computer's, like meetings and notes. A folder made, renamed, given another icon or colour, or
// deleted on the phone is queued for the computer like any other edit. Until the computer has answered, it shows by
// laying the queued changes over what the computer last sent; nothing still waiting is ever written into the
// computer's folders here. Once the computer has answered, the queued change goes and what the computer has shows.

public enum FolderEditError: Error, Equatable {
    case blankName
}

public extension SyncEngineProtocol {
    /// A phone on its own keeps folders locally. Once paired, wait for a positive hello, remembered while offline.
    var canEditFolders: Bool { !status.isPaired || takesFolderEdits == true }

    /// Older computers take membership changes only for folders they already have.
    func foldersForFiling(in store: Store) -> [Folder] {
        store.shownFolders(includingLocal: canEditFolders)
    }
}

public extension Store {
    // MARK: - What to show

    /// The folders to show: the computer's, in its order, with the changes still on their way to it laid over (a new
    /// name or look shows at once, a deleted folder is gone at once), then the folders made here that it doesn't have
    /// yet, in the order they were made. Omit those last folders for actions that need a folder on the computer.
    func shownFolders(includingLocal: Bool = true) -> [Folder] {
        var shown = folders()
        for pending in pendingOps() {
            let op = pending.op
            guard op.kind.isFolderEdit, let id = op.folderId else { continue }
            let index = shown.firstIndex { $0.id == id }
            switch op.kind {
            case .createFolder:
                // one the computer has by now is the computer's
                guard includingLocal, index == nil, let name = op.name else { continue }
                shown.append(Folder(id: id, name: name, createdAt: op.at.map(folderDate) ?? pending.createdAt,
                                    appearance: FolderAppearance(icon: op.icon ?? .folder, color: op.color ?? .default)))
            case .renameFolder:
                if let index, let name = op.name { shown[index].name = name }
            case .setFolderAppearance:
                if let index, let icon = op.icon, let color = op.color { shown[index].appearance = FolderAppearance(icon: icon, color: color) }
            case .deleteFolder:
                if let index { shown.remove(at: index) }
            default:
                break
            }
        }
        return shown
    }

    /// Each meeting's folder ids: the computer's, with meetings put in a folder or taken out here and not yet sent
    /// laid over, so a meeting shows in its folder at once (also in a folder that is itself still waiting to be sent).
    func shownMemberships() -> [String: [String]] {
        var out = memberships()
        for pending in pendingOps() {
            guard let folder = pending.op.folderId else { continue }
            let meeting = pending.op.meetingId
            if pending.op.kind == .addToFolder {
                if out[meeting]?.contains(folder) != true { out[meeting, default: []].append(folder) }
            } else if pending.op.kind == .removeFromFolder {
                out[meeting]?.removeAll { $0 == folder }
            }
        }
        return out
    }

    // MARK: - Changes made here

    /// A new folder: shown at once, and queued for the computer under an id picked here (a lowercase UUID: the
    /// computer takes no other). Two folders may share a name, as on the computer. Throws `blankName` when the name
    /// is blank.
    @discardableResult
    func createFolder(name: String, appearance: FolderAppearance = .standard, at: Date = Date()) throws -> Folder {
        let name = Folder.name(name)
        guard !name.isEmpty else { throw FolderEditError.blankName }
        let id = UUID().uuidString.lowercased()
        try enqueue(PendingOp(.createFolder(id, name: name, appearance: appearance, at: at), createdAt: at))
        return Folder(id: id, name: name, createdAt: folderDate(ms(at)), appearance: appearance)
    }

    /// A new name, a new look, or both, saved together. Each is queued as a change of its own, since the computer
    /// weighs the name and the look separately. A missing value, or a blank name, leaves that part as it is.
    func changeFolder(_ folderId: String, name: String?, appearance: FolderAppearance?, at: Date = Date()) throws {
        let cleaned = Folder.name(name ?? "")
        try db.transaction {
            if !cleaned.isEmpty { try enqueue(PendingOp(.renameFolder(folderId, to: cleaned, at: at), createdAt: at)) }
            if let appearance { try enqueue(PendingOp(.setFolderAppearance(folderId, to: appearance, at: at), createdAt: at)) }
        }
    }

    /// Only the folder goes, here at once and on the computer when the change reaches it. Its meetings stay.
    func deleteFolder(_ folderId: String, at: Date = Date()) throws {
        try enqueue(PendingOp(.deleteFolder(folderId, at: at), createdAt: at))
    }

    // MARK: - The folders file of earlier builds

    /// Earlier builds kept folders made and changed on the phone in a file that never left it. Once, what that file
    /// holds joins the queue for the computer: a folder made here as a new folder with its meetings, and a name or
    /// look given here to one of the computer's folders as that change. Folders that were only hidden here are not
    /// deleted on the computer. Then the file is removed.
    func moveOldFolders(from file: URL) {
        let fm = FileManager.default
        guard fm.fileExists(atPath: file.path) else { return }
        // not readable right now (the phone is locked): left for the next launch
        guard let bytes = try? Data(contentsOf: file) else { return }
        // the file kept no times for changes to the computer's folders: when it was last written is the nearest known
        let written = (try? file.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? Date()
        if let old = try? JSONDecoder().decode(OldFoldersFile.self, from: bytes) {
            do {
                try db.transaction {
                    for made in old.made ?? [] {
                        let name = Folder.name(made.name)
                        guard !made.id.isEmpty, !name.isEmpty else { continue }
                        // the computer takes a new folder's id only in lowercase
                        let id = made.id.lowercased()
                        let at = Date(timeIntervalSince1970: made.createdAt / 1000)
                        try enqueue(PendingOp(.createFolder(id, name: name, appearance: made.appearance ?? .standard, at: at), createdAt: at))
                        // the file lists the meeting added last first; they go in the order they were added
                        for meeting in (old.members?[made.id] ?? []).reversed() {
                            try enqueue(PendingOp(Op(kind: .addToFolder, meetingId: meeting, folderId: id)))
                        }
                    }
                    for (id, edit) in (old.edited ?? [:]).sorted(by: { $0.key < $1.key }) {
                        let name = Folder.name(edit.name ?? "")
                        if !name.isEmpty { try enqueue(PendingOp(.renameFolder(id, to: name, at: written))) }
                        if let appearance = edit.appearance { try enqueue(PendingOp(.setFolderAppearance(id, to: appearance, at: written))) }
                    }
                }
            } catch {
                // nothing was queued: the file stays for the next launch
                return
            }
        }
        try? fm.removeItem(at: file)
    }
}

/// The parts of the old folders file that are moved. Every part may be missing.
private struct OldFoldersFile: Decodable {
    struct Made: Decodable {
        var id: String
        var name: String
        /// ms since 1970
        var createdAt: Double
        var appearance: FolderAppearance?
    }

    struct Edit: Decodable {
        var name: String?
        var appearance: FolderAppearance?
    }

    /// folders made on the phone, in the order they were made
    var made: [Made]?
    /// the computer's folders renamed or given another look on the phone, by folder id
    var edited: [String: Edit]?
    /// the meetings in each folder made on the phone, by folder id
    var members: [String: [String]]?
}

private func folderDate(_ ms: Int64) -> Date { Date(timeIntervalSince1970: Double(ms) / 1000) }
