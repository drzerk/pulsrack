import Foundation
import Testing
@testable import PulsrackKit

@Test func oldDataIsCopiedOnceAndLeftAlone() throws {
    let files = FileManager.default
    let root = files.temporaryDirectory.appending(path: "pulsrack-legacy-\(UUID().uuidString)")
    defer { try? files.removeItem(at: root) }
    let old = root.appending(path: "Collider"), new = root.appending(path: "Pulsrack")
    try files.createDirectory(at: old.appending(path: "Backups"), withIntermediateDirectories: true)
    for (name, text) in [("Collider.store", "db"), ("Collider.store-wal", "log"), ("Collider.session.json", "session"), ("agent.sock", "x"), ("Backups/a.syx", "dump")] {
        try Data(text.utf8).write(to: old.appending(path: name))
    }
    #expect(try LegacyData.migrate(from: old, to: new))
    for (name, text) in [("Pulsrack.store", "db"), ("Pulsrack.store-wal", "log"), ("Pulsrack.session.json", "session"), ("Backups/a.syx", "dump")] {
        #expect(try String(contentsOf: new.appending(path: name), encoding: .utf8) == text, "\(name)")
    }
    #expect(!files.fileExists(atPath: new.appending(path: "agent.sock").path))
    #expect(files.fileExists(atPath: old.appending(path: "Collider.store").path))
    // New work must never be overwritten by the old data again.
    try Data("new work".utf8).write(to: new.appending(path: "Pulsrack.store"))
    #expect(try !LegacyData.migrate(from: old, to: new))
    #expect(try String(contentsOf: new.appending(path: "Pulsrack.store"), encoding: .utf8) == "new work")
    #expect(try !LegacyData.migrate(from: root.appending(path: "nothing"), to: root.appending(path: "elsewhere")))
}
