import Foundation
import MusicCore
import Testing
@testable import Library

@Suite struct StarterSongsTests {
    /// The app's own files, from the checkout this test was built in.
    static let bundled: [URL] = {
        let root = URL(filePath: #filePath).appending(path: "../../../../Resources/Songs").standardizedFileURL
        return ((try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.pathExtension == "musicxml" }
    }()

    /// Every piece added after the first three is playable on a Launchkey Mini as it is
    /// switched on, with both hands and nothing rearranged.
    @Test func laterPiecesFitTwentyFiveKeys() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("midiot-tests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = SongStore(root: folder)
        let small = StarterSongs.toImport(from: Self.bundled, offered: StarterSongs.firstSet, library: [])
        #expect(small.count == 8)
        for url in small {
            let entry = try store.importFile(at: url)
            let loaded = try store.load(entry)
            #expect(loaded.song.notes.allSatisfy { KeyboardRange.twentyFiveKeys.contains($0.pitch) }, "\(entry.title)")
            #expect(Set(loaded.song.notes.map(\.hand)) == [.left, .right], "\(entry.title)")
            #expect(loaded.song.notes.allSatisfy { $0.finger != nil }, "\(entry.title)")
            // The hands never share a key.
            let left = loaded.song.notes.filter { $0.hand == .left }.map(\.pitch).max()!
            let right = loaded.song.notes.filter { $0.hand == .right }.map(\.pitch).min()!
            #expect(left < right, "\(entry.title)")
            #expect(!loaded.pages.isEmpty, "\(entry.title)")
        }
    }

    @Test func eachPieceIsOfferedOnce() {
        let files = ["A", "B", "C"].map { URL(filePath: "/songs/\($0).musicxml") }
        func titles(offered: [String], library: [SongEntry] = []) -> [String] {
            StarterSongs.toImport(from: files, offered: offered, library: library).map(StarterSongs.title)
        }
        #expect(titles(offered: []) == ["C", "B", "A"])
        // Offered before and since deleted: not copied again.
        #expect(titles(offered: ["A", "B"]) == ["C"])
        let own = SongEntry(
            id: UUID(), title: "C", addedAt: Date(), format: .midi, fileName: "C.mid",
            noteCount: 1, lowestPitch: 60, highestPitch: 60, durationSeconds: 1
        )
        #expect(titles(offered: ["A"], library: [own]) == ["B"])
    }
}
