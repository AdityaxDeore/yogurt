import Foundation
import YogurtKit

/// The one switch for folders made and edited on the phone. They are not synced with the computer yet, so:
/// - a release build has them off, always;
/// - a debug build has them on, and can be launched with `-phoneFolders NO` to see the app without them.
/// Off, no folder screen exists, the folders file is never opened, and every screen is what it was before.
enum FolderFeature {
    static let defaultsKey = "phoneFolders"

    static let isOn: Bool = {
        #if DEBUG
        if UserDefaults.standard.object(forKey: defaultsKey) != nil { return UserDefaults.standard.bool(forKey: defaultsKey) }
        return true
        #else
        return false
        #endif
    }()
}

/// The folders of one meetings library (the real one, or the samples), read from the Store the computer fills and
/// the phone's own folders file beside it.
@MainActor
final class FolderBook {
    static let fileName = "folders.json"
    private static var books: [String: FolderBook] = [:]

    /// One per library folder, kept for the life of the process.
    static func at(_ library: URL) -> FolderBook {
        let key = library.standardizedFileURL.path
        if let book = books[key] { return book }
        let book = FolderBook(library: library)
        books[key] = book
        return book
    }

    let local: PhoneFolderStore
    /// Where every change to a folder goes. Today that is the file on this iPhone; sync takes its place here.
    var changes: any FolderEditing { local }

    private init(library: URL) {
        local = PhoneFolderStore(file: library.appending(path: Self.fileName), isOn: FolderFeature.isOn)
    }
}

/// Folders as the screens ask for them. Every read is empty with the feature off.
extension AppModel {
    private var folderBook: FolderBook { FolderBook.at(storeFolder) }

    /// Every folder to show: the computer's, then the ones made here.
    func phoneFolders() -> [PhoneFolder] {
        guard FolderFeature.isOn else { return [] }
        return folderBook.local.folders(over: store.folders())
    }

    /// The folders one meeting is in, in the order `phoneFolders` lists them.
    func phoneFolders(of meetingId: String) -> [PhoneFolder] {
        guard FolderFeature.isOn else { return [] }
        let ids = folderMemberships()[meetingId] ?? []
        return phoneFolders().filter { ids.contains($0.id) }
    }

    /// Every meeting's folders in a few reads, for the list.
    func phoneFoldersByMeeting() -> [String: [PhoneFolder]] {
        guard FolderFeature.isOn else { return [:] }
        let folders = phoneFolders()
        var out: [String: [PhoneFolder]] = [:]
        for (meeting, ids) in folderMemberships() {
            let shown = folders.filter { ids.contains($0.id) }
            if !shown.isEmpty { out[meeting] = shown }
        }
        return out
    }

    /// Home's list: every meeting, the Trash, or one folder's meetings, newest first.
    func meetings(inFolder folderId: String?, trashed: Bool) -> [Meeting] {
        guard FolderFeature.isOn, let folderId else { return store.meetings(folder: folderId, trashed: trashed) }
        let members = folderMemberships()
        return store.meetings(trashed: trashed).filter { members[$0.id]?.contains(folderId) == true }
    }

    /// How many meetings each folder holds, not counting the Trash (as the computer counts them).
    func folderCounts() -> [String: Int] {
        guard FolderFeature.isOn else { return [:] }
        let active = Set(store.meetings().map(\.id))
        var out: [String: Int] = [:]
        for (meeting, ids) in folderMemberships() where active.contains(meeting) {
            for id in ids { out[id, default: 0] += 1 }
        }
        return out
    }

    /// Each meeting's folder ids: the computer's (with changes still on their way to it laid over, so a meeting put in
    /// a folder shows there at once), then the folders made here.
    private func folderMemberships() -> [String: [String]] {
        var out = store.memberships()
        for pending in store.pendingOps() {
            guard let folder = pending.op.folderId else { continue }
            let meeting = pending.op.meetingId
            if pending.op.kind == .addToFolder {
                if out[meeting]?.contains(folder) != true { out[meeting, default: []].append(folder) }
            } else if pending.op.kind == .removeFromFolder {
                out[meeting]?.removeAll { $0 == folder }
            }
        }
        for (meeting, made) in folderBook.local.memberships() { out[meeting, default: []].append(contentsOf: made) }
        return out
    }

    func createFolder(name: String, appearance: FolderAppearance) throws -> PhoneFolder {
        let made = try folderBook.changes.create(name: name, appearance: appearance)
        edited()
        return made
    }

    /// The name and look from the edit screen, saved over what the folder had.
    func saveFolder(_ folder: PhoneFolder, name: String, appearance: FolderAppearance) throws {
        if PhoneFolderStore.name(name) != folder.name { try folderBook.changes.rename(folder.id, to: name) }
        if appearance != folder.appearance { try folderBook.changes.recolour(folder.id, to: appearance) }
        edited()
    }

    func deleteFolder(_ folder: PhoneFolder) throws {
        try folderBook.changes.delete(folder.id)
        edited()
    }

    /// Puts a meeting in a folder or takes it out. The computer's folders already take this from the phone, so that
    /// goes to the computer as it always has (the text says when it has to wait); a folder made here keeps it on this
    /// iPhone.
    @discardableResult
    func setFolder(_ folder: PhoneFolder, holds: Bool, meeting meetingId: String) throws -> String? {
        if !folder.madeHere {
            return try send(Op(kind: holds ? .addToFolder : .removeFromFolder, meetingId: meetingId, folderId: folder.id))
        }
        if holds {
            try folderBook.changes.assign(meetingId, to: folder.id)
        } else {
            try folderBook.changes.unassign(meetingId, from: folder.id)
        }
        edited()
        return nil
    }

    #if DEBUG
    /// For captures (`-seedPhoneFolders YES`), made once: "Ideas" with the newest meeting in it, and "Later", empty.
    func seedPhoneFolders() {
        guard FolderFeature.isOn, UserDefaults.standard.bool(forKey: "seedPhoneFolders"),
              !phoneFolders().contains(where: { $0.madeHere }) else { return }
        guard let ideas = try? folderBook.changes.create(name: "Ideas", appearance: FolderAppearance(icon: .lightbulb, color: .rose))
        else { return }
        if let newest = store.meetings().first { try? folderBook.changes.assign(newest.id, to: ideas.id) }
        _ = try? folderBook.changes.create(name: "Later", appearance: FolderAppearance(icon: .clock, color: .teal))
        edited()
    }
    #endif
}
