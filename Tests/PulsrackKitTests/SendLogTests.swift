import Foundation
import Testing
@testable import PulsrackKit

private func folder() -> URL {
    FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
}

private func record(_ file: String) -> SendRecord {
    SendRecord(object: ElektronSysEx.Object.kit.rawValue, number: 0, backupFile: file, outcome: .verified)
}

@Test func appendKeepsNewestFirst() throws {
    let at = folder()
    try SendLog.append(record("a"), in: at)
    try SendLog.append(record("b"), in: at)
    #expect(SendLog.read(in: at).map(\.backupFile) == ["b", "a"])
}

@Test func keepsAtMost200() throws {
    let at = folder()
    for i in 0..<201 { try SendLog.append(record("\(i)"), in: at) }
    #expect(SendLog.read(in: at).count == 200)
    #expect(SendLog.read(in: at).first?.backupFile == "200")
}

@Test func damagedLogReadsAsEmpty() throws {
    let at = folder()
    try FileManager.default.createDirectory(at: at, withIntermediateDirectories: true)
    try Data("not json".utf8).write(to: at.appending(path: "sends.json"))
    #expect(SendLog.read(in: at).isEmpty)
    try SendLog.append(record("a"), in: at)
    #expect(SendLog.read(in: at).count == 1)
}
