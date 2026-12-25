import Foundation

/// One send to a device, with the file that holds what was there before.
public struct SendRecord: Codable, Identifiable, Sendable {
    public var id: UUID
    public var date: Date
    public var object: UInt8
    public var number: UInt8
    public var backupFile: String
    public var outcome: VerifiedWrite.Outcome

    public init(id: UUID = UUID(), date: Date = .now, object: UInt8, number: UInt8, backupFile: String, outcome: VerifiedWrite.Outcome) {
        self.id = id
        self.date = date
        self.object = object
        self.number = number
        self.backupFile = backupFile
        self.outcome = outcome
    }
}

/// `sends.json` beside the backup files, newest first.
public enum SendLog {
    private static func file(_ folder: URL) -> URL { folder.appending(path: "sends.json") }

    /// Empty when there is no log or it cannot be read.
    public static func read(in folder: URL) -> [SendRecord] {
        (try? JSONDecoder().decode([SendRecord].self, from: Data(contentsOf: file(folder)))) ?? []
    }

    /// The newest send that left something other than before on the device.
    public static func lastToUndo(_ records: [SendRecord]) -> SendRecord? {
        records.first { $0.outcome != .sendFailed && $0.outcome != .restored }
    }

    public static func append(_ record: SendRecord, in folder: URL) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // A log that cannot be read is set aside, so its entries are not lost.
        if let data = try? Data(contentsOf: file(folder)), (try? JSONDecoder().decode([SendRecord].self, from: data)) == nil {
            try? FileManager.default.moveItem(at: file(folder), to: folder.appending(path: "sends-damaged-\(UUID().uuidString).json"))
        }
        let all = [record] + read(in: folder).prefix(199)
        try JSONEncoder().encode(all).write(to: file(folder), options: .atomic)
    }
}
