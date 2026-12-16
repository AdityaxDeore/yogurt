import Foundation

/// A folder as the phone shows it: one the computer sent, or one made on this iPhone.
public struct PhoneFolder: Sendable, Identifiable, Hashable {
    public enum Origin: String, Sendable, Hashable {
        /// it came from the paired computer
        case computer
        /// it was made on this iPhone, and so far lives only here
        case phone
    }

    public var id: String
    public var name: String
    public var createdAt: Date
    public var appearance: FolderAppearance
    public var origin: Origin
    /// the computer's folder, renamed or given another icon or colour on this iPhone
    public var changedHere: Bool

    public init(id: String, name: String, createdAt: Date, appearance: FolderAppearance = .standard, origin: Origin,
                changedHere: Bool = false) {
        self.id = id; self.name = name; self.createdAt = createdAt; self.appearance = appearance
        self.origin = origin; self.changedHere = changedHere
    }

    public var madeHere: Bool { origin == .phone }
}

public enum FolderEditError: Error, Equatable {
    /// folders on the phone are switched off
    case off
    /// the folders file is there but can't be read now (the phone is locked, or a newer version wrote it): nothing is
    /// written over it
    case unreadable
    case blankName
    /// not a folder made on this iPhone
    case unknownFolder
}

/// Every change a person can make to folders. This is the one place sync plugs in later: today the only
/// implementation is `PhoneFolderStore`, which keeps the changes on this iPhone.
public protocol FolderEditing: AnyObject {
    /// A new folder. Throws `blankName` when the name is blank.
    @discardableResult func create(name: String, appearance: FolderAppearance) throws -> PhoneFolder
    /// Save both changes together. Missing values and blank names keep the current field.
    func update(_ folderId: String, name: String?, appearance: FolderAppearance?) throws
    /// Only the folder goes. Its meetings stay where they are.
    func delete(_ folderId: String) throws
    func assign(_ meetingId: String, to folderId: String) throws
    func unassign(_ meetingId: String, from folderId: String) throws
}

public extension FolderEditing {
    func rename(_ folderId: String, to name: String) throws {
        try update(folderId, name: name, appearance: nil)
    }

    func recolour(_ folderId: String, to appearance: FolderAppearance) throws {
        try update(folderId, name: nil, appearance: appearance)
    }
}

/// Folders made and changed on this iPhone, in a small file of their own beside the meetings (never inside them), so
/// the meetings file stays exactly what the computer filled and removing this file removes the feature's data.
///
/// What it keeps:
/// - folders made here, with the meetings put in them;
/// - for the computer's folders: a name, icon or colour given here, and which ones were deleted here. These lie over
///   what the computer sent and never change it.
///
/// Concurrency: not Sendable. Create it on one actor and use it only there, like the Store.
public final class PhoneFolderStore: FolderEditing {
    struct File: Codable, Equatable {
        struct Made: Codable, Equatable {
            var id: String
            var name: String
            /// ms since 1970, as the computer keeps a folder's createdAt
            var createdAt: Double
            var appearance: FolderAppearance
        }

        struct Edit: Codable, Equatable {
            var name: String?
            var appearance: FolderAppearance?
        }

        static let current = 1
        var version = File.current
        /// in the order they were made
        var made: [Made] = []
        /// the computer's folders changed here, by folder id
        var edited: [String: Edit] = [:]
        /// the computer's folders deleted here
        var removed: [String] = []
        /// the meetings in each folder made here, by folder id
        var members: [String: [String]] = [:]

        init() {}

        enum CodingKeys: String, CodingKey { case version, made, edited, removed, members }

        /// Every part but the version may be missing.
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            version = try c.decode(Int.self, forKey: .version)
            made = try c.decodeIfPresent([Made].self, forKey: .made) ?? []
            edited = try c.decodeIfPresent([String: Edit].self, forKey: .edited) ?? [:]
            removed = try c.decodeIfPresent([String].self, forKey: .removed) ?? []
            members = try c.decodeIfPresent([String: [String]].self, forKey: .members) ?? [:]
        }
    }

    private enum Loaded { case notYet, yes, failed }

    private let file: URL
    /// false: the file is never read or written, and the computer's folders come back as they are
    public let isOn: Bool
    private var data = File()
    private var loaded = Loaded.notYet

    public init(file: URL, isOn: Bool = true) {
        self.file = file
        self.isOn = isOn
    }

    /// A folder name the way the computer keeps one: one line, trimmed, at most 200 UTF-16 units (cut at a whole
    /// character). Blank is no name.
    public static func name(_ typed: String) -> String {
        let oneLine = typed.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        var out = ""
        for c in oneLine {
            guard out.utf16.count + c.utf16.count <= 200 else { break }
            out.append(c)
        }
        return out.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - Reading

    /// The folders to show: the computer's (in the order given, without those deleted here, under the name and look
    /// given here), then the ones made here, oldest first.
    public func folders(over synced: [Folder]) -> [PhoneFolder] {
        guard ready() else {
            return synced.map { PhoneFolder(id: $0.id, name: $0.name, createdAt: $0.createdAt, origin: .computer) }
        }
        let removed = Set(data.removed)
        var seen = Set<String>()
        var out: [PhoneFolder] = []
        for folder in synced where !removed.contains(folder.id) {
            let edit = data.edited[folder.id]
            seen.insert(folder.id)
            out.append(PhoneFolder(id: folder.id, name: edit?.name ?? folder.name, createdAt: folder.createdAt,
                                   appearance: edit?.appearance ?? .standard, origin: .computer, changedHere: edit != nil))
        }
        // one the computer has by now is the computer's
        for made in data.made where !seen.contains(made.id) {
            out.append(PhoneFolder(id: made.id, name: made.name, createdAt: Date(timeIntervalSince1970: made.createdAt / 1000),
                                   appearance: made.appearance, origin: .phone))
        }
        return out
    }

    public func isMadeHere(_ folderId: String) -> Bool {
        ready() && data.made.contains { $0.id == folderId }
    }

    /// The meetings put in a folder made here, the last one added first.
    public func meetingIds(in folderId: String) -> [String] {
        guard ready() else { return [] }
        return data.members[folderId] ?? []
    }

    /// The folders made here that a meeting is in, oldest folder first.
    public func folderIds(of meetingId: String) -> [String] {
        guard ready() else { return [] }
        return data.made.map(\.id).filter { data.members[$0]?.contains(meetingId) == true }
    }

    /// Every meeting's folders made here in one read, for the list.
    public func memberships() -> [String: [String]] {
        guard ready() else { return [:] }
        var out: [String: [String]] = [:]
        for made in data.made {
            for meeting in data.members[made.id] ?? [] { out[meeting, default: []].append(made.id) }
        }
        return out
    }

    // MARK: - FolderEditing

    @discardableResult
    public func create(name: String, appearance: FolderAppearance = .standard) throws -> PhoneFolder {
        let name = Self.name(name)
        guard !name.isEmpty else { throw FolderEditError.blankName }
        let made = File.Made(id: UUID().uuidString.lowercased(), name: name,
                             createdAt: (Date().timeIntervalSince1970 * 1000).rounded(), appearance: appearance)
        try change { $0.made.append(made) }
        return PhoneFolder(id: made.id, name: made.name, createdAt: Date(timeIntervalSince1970: made.createdAt / 1000),
                           appearance: made.appearance, origin: .phone)
    }

    public func update(_ folderId: String, name: String?, appearance: FolderAppearance?) throws {
        let cleaned = Self.name(name ?? "")
        guard !cleaned.isEmpty || appearance != nil else { return }
        try change { file in
            if let i = file.made.firstIndex(where: { $0.id == folderId }) {
                if !cleaned.isEmpty { file.made[i].name = cleaned }
                if let appearance { file.made[i].appearance = appearance }
            } else {
                var edit = file.edited[folderId] ?? File.Edit()
                if !cleaned.isEmpty { edit.name = cleaned }
                if let appearance { edit.appearance = appearance }
                file.edited[folderId] = edit
            }
        }
    }

    public func delete(_ folderId: String) throws {
        try change { file in
            if let i = file.made.firstIndex(where: { $0.id == folderId }) {
                file.made.remove(at: i)
                file.members[folderId] = nil
            } else {
                // the computer's folder: it stays there, and is no longer shown here
                file.edited[folderId] = nil
                if !file.removed.contains(folderId) { file.removed.append(folderId) }
            }
        }
    }

    public func assign(_ meetingId: String, to folderId: String) throws {
        try change { file in
            guard file.made.contains(where: { $0.id == folderId }) else { throw FolderEditError.unknownFolder }
            var ids = file.members[folderId] ?? []
            guard !ids.contains(meetingId) else { return }
            ids.insert(meetingId, at: 0)
            file.members[folderId] = ids
        }
    }

    public func unassign(_ meetingId: String, from folderId: String) throws {
        try change { file in
            guard var ids = file.members[folderId], let i = ids.firstIndex(of: meetingId) else { return }
            ids.remove(at: i)
            file.members[folderId] = ids.isEmpty ? nil : ids
        }
    }

    // MARK: - The file

    /// Reads the file the first time it is needed, and again after a read that failed. No file yet is an empty start.
    private func ready() -> Bool {
        guard isOn else { return false }
        if loaded == .yes { return true }
        guard FileManager.default.fileExists(atPath: file.path) else {
            data = File()
            loaded = .yes
            return true
        }
        guard let bytes = try? Data(contentsOf: file), let read = try? JSONDecoder().decode(File.self, from: bytes),
              read.version <= File.current else {
            loaded = .failed
            return false
        }
        data = read
        loaded = .yes
        return true
    }

    /// One change, written to the file before it shows: a change that can't be saved isn't made.
    private func change(_ body: (inout File) throws -> Void) throws {
        guard isOn else { throw FolderEditError.off }
        guard ready() else { throw FolderEditError.unreadable }
        var next = data
        try body(&next)
        guard next != data else { return }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let bytes = try encoder.encode(next)
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try bytes.write(to: file, options: Self.writing())
        data = next
    }

    /// Folder names are as private as meeting titles: unreadable while the phone is locked, like the meetings file.
    private static func writing() -> Data.WritingOptions {
        #if os(iOS)
        return [.atomic, .completeFileProtection]
        #else
        return [.atomic]
        #endif
    }
}
