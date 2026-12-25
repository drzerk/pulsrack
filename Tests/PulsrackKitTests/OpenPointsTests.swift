import Foundation
import Testing
@testable import PulsrackKit

private func folder() throws -> URL {
    let at = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: at, withIntermediateDirectories: true)
    return at
}

private func record(_ file: String, _ outcome: VerifiedWrite.Outcome) -> SendRecord {
    SendRecord(object: 0, number: 0, backupFile: file, outcome: outcome)
}

@Test func whatWasSeenSurvivesARestart() throws {
    let at = try folder()
    SeenStore.remember([1, 2], for: "kit", in: at)
    SeenStore.remember([], for: "pattern", in: at)
    #expect(SeenStore.seen("kit", in: at) == [1, 2])
    #expect(SeenStore.seen("pattern", in: at) == [])
    SeenStore.remember(nil, for: "kit", in: at)
    #expect(SeenStore.seen("kit", in: at) == nil)
}

@Test func unknownContentAsks() {
    let current = ElektronSysEx.Dump(object: .kit, isWorking: true, number: 0, raw: [1])
    let next = ElektronSysEx.Dump(object: .kit, isWorking: true, number: 0, raw: [2])
    #expect(VerifiedWrite.changedSinceSeen(current, next: next, seen: []))
}

@Test func undoSkipsSendsThatLeftNothingBehind() {
    let records = [record("failed", .sendFailed), record("restored", .restored), record("good", .verified)]
    #expect(SendLog.lastToUndo(records)?.backupFile == "good")
    #expect(SendLog.lastToUndo([record("x", .notRestored)])?.backupFile == "x")
    #expect(SendLog.lastToUndo([record("x", .restored)]) == nil)
}

@Test func aDamagedLogIsSetAsideNotOverwritten() throws {
    let at = try folder()
    try Data("not json".utf8).write(to: at.appending(path: "sends.json"))
    try SendLog.append(record("a", .verified), in: at)
    let aside = try FileManager.default.contentsOfDirectory(atPath: at.path).filter { $0.hasPrefix("sends-damaged-") }
    #expect(aside.count == 1)
    #expect(try Data(contentsOf: at.appending(path: aside[0])) == Data("not json".utf8))
}

@Test func aLateSoundAnswerOnlyMatchesItsTrack() {
    let track2 = ElektronSysEx.Dump(object: .sound, isWorking: true, number: 1, raw: [])
    #expect(!track2.answers(.sound, isWorking: true, number: 0))
    #expect(track2.answers(.sound, isWorking: true, number: 1))
    let kit = ElektronSysEx.Dump(object: .kit, isWorking: true, number: 7, raw: [])
    #expect(kit.answers(.kit, isWorking: true, number: 0))
}
