import Foundation
import Testing
@testable import YogurtKit

/// A folders file of its own in a fresh temp folder.
private func tempFoldersURL() -> URL {
    tempStoreURL().deletingLastPathComponent().appendingPathComponent("folders.json")
}

private let fruit = Folder(id: "f1", name: "Fruit", createdAt: Date(timeIntervalSince1970: 0.3))

/// Folders made and changed on the phone, kept beside the meetings and never inside them.
@Suite struct PhoneFoldersTests {
    @Test func aNewFolderHasTheComputersFields() throws {
        let folders = PhoneFolderStore(file: tempFoldersURL())
        let made = try folders.create(name: "  Team \n notes  ", appearance: FolderAppearance(icon: .rocket, color: .teal))

        #expect(made.name == "Team notes")
        #expect(made.appearance == FolderAppearance(icon: .rocket, color: .teal))
        #expect(made.madeHere)
        #expect(!made.changedHere)
        #expect(made.id == made.id.lowercased())
        #expect(folders.folders(over: []) == [made])
        #expect(folders.isMadeHere(made.id))
    }

    @Test func aNewFolderIsPlainUnlessDressed() throws {
        let folders = PhoneFolderStore(file: tempFoldersURL())
        let made = try folders.create(name: "Ideas")
        #expect(made.appearance == .standard)
        #expect(made.appearance.icon == .folder)
        #expect(made.appearance.color == .default)
    }

    @Test func aNameIsOneLineOfAtMost200Units() throws {
        #expect(PhoneFolderStore.name("a\tb\n\nc") == "a b c")
        #expect(PhoneFolderStore.name(String(repeating: "x", count: 300)).utf16.count == 200)
        // an emoji is two units: it is kept whole or left out, never cut in half
        let cut = PhoneFolderStore.name(String(repeating: "x", count: 199) + "🙂")
        #expect(cut == String(repeating: "x", count: 199))
        #expect(PhoneFolderStore.name(" \n ") == "")
    }

    @Test func aBlankNameMakesNoFolder() throws {
        let file = tempFoldersURL()
        let folders = PhoneFolderStore(file: file)
        #expect(throws: FolderEditError.blankName) { try folders.create(name: "   ") }
        #expect(folders.folders(over: []).isEmpty)
        #expect(!FileManager.default.fileExists(atPath: file.path))
    }

    @Test func foldersMadeHereComeAfterTheComputersInTheOrderMade() throws {
        let folders = PhoneFolderStore(file: tempFoldersURL())
        let zebra = try folders.create(name: "Zebra")
        let apple = try folders.create(name: "Apple")
        #expect(folders.folders(over: [fruit]).map(\.id) == ["f1", zebra.id, apple.id])
        #expect(folders.folders(over: [fruit]).map(\.origin) == [.computer, .phone, .phone])
    }

    @Test func renameChangesAFolderMadeHere() throws {
        let folders = PhoneFolderStore(file: tempFoldersURL())
        let made = try folders.create(name: "Ideas")
        try folders.rename(made.id, to: " Better  ideas ")
        #expect(folders.folders(over: []).map(\.name) == ["Better ideas"])
        // a blank name keeps the one it had
        try folders.rename(made.id, to: "  ")
        #expect(folders.folders(over: []).map(\.name) == ["Better ideas"])
    }

    @Test func renamingTheComputersFolderLiesOverItsName() throws {
        let folders = PhoneFolderStore(file: tempFoldersURL())
        try folders.rename("f1", to: "Fruit and veg")
        let shown = try #require(folders.folders(over: [fruit]).first)
        #expect(shown.name == "Fruit and veg")
        #expect(shown.origin == .computer)
        #expect(shown.changedHere)
        #expect(!folders.isMadeHere("f1"))
    }

    @Test func recolourChangesIconAndColour() throws {
        let folders = PhoneFolderStore(file: tempFoldersURL())
        let made = try folders.create(name: "Ideas")
        let look = FolderAppearance(icon: .lightbulb, color: .amber)
        try folders.recolour(made.id, to: look)
        try folders.recolour("f1", to: look)
        let shown = folders.folders(over: [fruit])
        #expect(shown.map(\.appearance) == [look, look])
        // the computer's folder keeps its own name
        #expect(shown.first?.name == "Fruit")
        #expect(shown.first?.changedHere == true)
    }

    @Test func failedWriteKeepsBothFieldsUntilRetry() throws {
        let parent = tempFoldersURL()
        let file = parent.appendingPathComponent("folders.json")
        let folders = PhoneFolderStore(file: file)
        let original = folders.folders(over: [fruit])
        let look = FolderAppearance(icon: .star, color: .rose)

        // A regular file in place of the directory prevents the write.
        try Data().write(to: parent)
        #expect(throws: (any Error).self) {
            try folders.update(fruit.id, name: "Ideas", appearance: look)
        }
        #expect(folders.folders(over: [fruit]) == original)

        try FileManager.default.removeItem(at: parent)
        try folders.update(fruit.id, name: "Ideas", appearance: look)
        let saved = try #require(PhoneFolderStore(file: file).folders(over: [fruit]).first)
        #expect(saved.name == "Ideas")
        #expect(saved.appearance == look)
    }

    @Test func assignAndUnassign() throws {
        let folders = PhoneFolderStore(file: tempFoldersURL())
        let ideas = try folders.create(name: "Ideas")
        let team = try folders.create(name: "Team")
        try folders.assign("m1", to: ideas.id)
        try folders.assign("m2", to: ideas.id)
        // twice is once
        try folders.assign("m1", to: ideas.id)
        // a meeting can be in more than one folder
        try folders.assign("m1", to: team.id)

        #expect(folders.meetingIds(in: ideas.id) == ["m2", "m1"])
        #expect(folders.folderIds(of: "m1") == [ideas.id, team.id])
        #expect(folders.memberships() == ["m1": [ideas.id, team.id], "m2": [ideas.id]])

        try folders.unassign("m1", from: ideas.id)
        // one that isn't in it: nothing to do
        try folders.unassign("m9", from: ideas.id)
        #expect(folders.meetingIds(in: ideas.id) == ["m2"])
        #expect(folders.folderIds(of: "m1") == [team.id])
    }

    @Test func onlyAFolderMadeHereTakesMeetingsHere() throws {
        let folders = PhoneFolderStore(file: tempFoldersURL())
        #expect(throws: FolderEditError.unknownFolder) { try folders.assign("m1", to: "f1") }
        #expect(folders.folderIds(of: "m1").isEmpty)
    }

    @Test func deletingAFolderLeavesItsMeetings() throws {
        let store = try Store(url: tempStoreURL())
        try store.apply(changes(pageOne), cursor: 7)
        let folders = PhoneFolderStore(file: tempFoldersURL())
        let ideas = try folders.create(name: "Ideas")
        try folders.assign("m1", to: ideas.id)
        try folders.assign("m2", to: ideas.id)

        try folders.delete(ideas.id)

        #expect(folders.folders(over: store.folders()).map(\.id) == ["f1"])
        #expect(folders.meetingIds(in: ideas.id).isEmpty)
        #expect(folders.folderIds(of: "m1").isEmpty)
        #expect(store.meetings().map(\.id) == ["m2", "m1"])
        #expect(store.notes("m1")?.mine == "buy apples")
    }

    @Test func deletingTheComputersFolderOnlyHidesItHere() throws {
        let store = try Store(url: tempStoreURL())
        try store.apply(changes(pageOne), cursor: 7)
        let folders = PhoneFolderStore(file: tempFoldersURL())
        try folders.rename("f1", to: "Renamed here")

        try folders.delete("f1")

        #expect(folders.folders(over: store.folders()).isEmpty)
        // what the computer sent is untouched
        #expect(store.folders().map(\.name) == ["Fruit"])
        #expect(store.meetings(folder: "f1").map(\.id) == ["m1"])
        #expect(store.meetings().map(\.id) == ["m2", "m1"])
    }

    @Test func everythingComesBackFromTheFile() throws {
        let file = tempFoldersURL()
        let first = PhoneFolderStore(file: file)
        let ideas = try first.create(name: "Ideas", appearance: FolderAppearance(icon: .star, color: .rose))
        let gone = try first.create(name: "Gone")
        try first.assign("m1", to: ideas.id)
        try first.rename("f1", to: "Fruit and veg")
        try first.recolour("f1", to: FolderAppearance(icon: .heart, color: .green))
        try first.delete("f2")
        try first.delete(gone.id)

        let again = PhoneFolderStore(file: file)
        let other = Folder(id: "f2", name: "Hidden here", createdAt: Date(timeIntervalSince1970: 1))
        #expect(again.folders(over: [fruit, other]) == first.folders(over: [fruit, other]))
        let shown = again.folders(over: [fruit, other])
        #expect(shown.map(\.name) == ["Fruit and veg", "Ideas"])
        #expect(shown.map(\.appearance) == [FolderAppearance(icon: .heart, color: .green), FolderAppearance(icon: .star, color: .rose)])
        #expect(shown.last?.createdAt == ideas.createdAt)
        #expect(again.meetingIds(in: ideas.id) == ["m1"])
        #expect(again.folderIds(of: "m1") == [ideas.id])
    }

    @Test func switchedOffNothingIsReadOrWritten() throws {
        let file = tempFoldersURL()
        let on = PhoneFolderStore(file: file)
        let ideas = try on.create(name: "Ideas")
        try on.assign("m1", to: ideas.id)
        try on.rename("f1", to: "Renamed here")
        let before = try Data(contentsOf: file)

        let off = PhoneFolderStore(file: file, isOn: false)
        // the computer's folders as the computer has them, and none made here
        #expect(off.folders(over: [fruit]) == [PhoneFolder(id: "f1", name: "Fruit", createdAt: fruit.createdAt, origin: .computer)])
        #expect(off.folders(over: []).isEmpty)
        #expect(!off.isMadeHere(ideas.id))
        #expect(off.meetingIds(in: ideas.id).isEmpty)
        #expect(off.folderIds(of: "m1").isEmpty)
        #expect(off.memberships().isEmpty)
        #expect(throws: FolderEditError.off) { try off.create(name: "More") }
        #expect(throws: FolderEditError.off) { try off.delete(ideas.id) }
        #expect(throws: FolderEditError.off) { try off.assign("m2", to: ideas.id) }
        #expect(try Data(contentsOf: file) == before)
    }

    @Test func switchedOffWithNoFileMakesNone() throws {
        let file = tempFoldersURL()
        let off = PhoneFolderStore(file: file, isOn: false)
        #expect(off.folders(over: []).isEmpty)
        #expect(throws: FolderEditError.off) { try off.create(name: "More") }
        #expect(!FileManager.default.fileExists(atPath: file.path))
    }

    @Test func aFileItCannotReadIsNeverWrittenOver() throws {
        for unreadable in ["not json", #"{"version":99,"made":[]}"#] {
            let file = tempFoldersURL()
            try Data(unreadable.utf8).write(to: file)
            let folders = PhoneFolderStore(file: file)
            #expect(folders.folders(over: [fruit]).map(\.name) == ["Fruit"])
            #expect(throws: FolderEditError.unreadable) { try folders.create(name: "Ideas") }
            #expect(throws: FolderEditError.unreadable) { try folders.delete("f1") }
            #expect(try Data(contentsOf: file) == Data(unreadable.utf8))
        }
    }

    @Test func anIconOrColourItDoesNotKnowReadsAsPlain() throws {
        let file = tempFoldersURL()
        let json = #"{"version":1,"made":[{"id":"a","name":"Later","createdAt":1000,"appearance":{"icon":"dragon","color":"gold"}}]}"#
        try Data(json.utf8).write(to: file)
        let folders = PhoneFolderStore(file: file)
        let shown = try #require(folders.folders(over: []).first)
        #expect(shown.name == "Later")
        #expect(shown.appearance == .standard)
        #expect(shown.createdAt == Date(timeIntervalSince1970: 1))
    }

    @Test func aFolderTheComputerHasByNowIsShownOnce() throws {
        let folders = PhoneFolderStore(file: tempFoldersURL())
        let made = try folders.create(name: "Ideas")
        let synced = Folder(id: made.id, name: "Ideas", createdAt: made.createdAt)
        #expect(folders.folders(over: [synced]).map(\.origin) == [.computer])
    }

    @Test func theLooksMatchTheComputers() {
        // the names the computer stores (app/src/shared/folderAppearance.ts), in its order
        #expect(FolderIcon.allCases.map(\.rawValue) == [
            "folder", "star", "heart", "flag", "bookmark", "briefcase", "users", "handshake", "message", "video", "calendar",
            "clock", "target", "lightbulb", "rocket", "code", "palette", "megaphone", "graduation", "book", "flask", "coffee",
            "house", "plane",
        ])
        #expect(FolderColor.allCases.map(\.rawValue) == ["default", "violet", "blue", "teal", "green", "amber", "orange", "rose"])
    }
}
