import Foundation

/// What the device's working memory held when it was last read or written, kept across restarts.
/// Empty content means unknown: the next send asks.
public enum SeenStore {
    private static func file(_ folder: URL) -> URL { folder.appending(path: "seen.json") }

    private static func all(in folder: URL) -> [String: Data] {
        (try? JSONDecoder().decode([String: Data].self, from: Data(contentsOf: file(folder)))) ?? [:]
    }

    public static func seen(_ key: String, in folder: URL) -> [UInt8]? {
        all(in: folder)[key].map { [UInt8]($0) }
    }

    /// Nil forgets the entry.
    public static func remember(_ raw: [UInt8]?, for key: String, in folder: URL) {
        var all = all(in: folder)
        all[key] = raw.map { Data($0) }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? JSONEncoder().encode(all).write(to: file(folder), options: .atomic)
    }
}
