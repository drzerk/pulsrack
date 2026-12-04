import Foundation

/// The app was called Collider until it became Pulsrack. Its data moves along by copying;
/// the old folder is never changed.
public enum LegacyData {
    public static let oldName = "Collider"
    public static let newName = "Pulsrack"

    /// Copies the old data folder into the new one, once. Returns false when there was nothing to do.
    /// Throws without leaving a half-copied database behind.
    @discardableResult
    public static func migrate(from old: URL, to new: URL) throws -> Bool {
        let files = FileManager.default
        let store = new.appending(path: "\(newName).store")
        let oldStore = old.appending(path: "\(oldName).store")
        guard !files.fileExists(atPath: store.path), files.fileExists(atPath: oldStore.path) else { return false }
        try files.createDirectory(at: new, withIntermediateDirectories: true)
        // The database file itself goes last: until it is there, the next launch starts over.
        var last: (from: URL, to: URL)?
        for item in try files.contentsOfDirectory(at: old, includingPropertiesForKeys: nil) where item.pathExtension != "sock" {
            var name = item.lastPathComponent
            if name.hasPrefix("\(oldName).") { name = newName + name.dropFirst(oldName.count) }
            let target = new.appending(path: name)
            if item.lastPathComponent == "\(oldName).store" {
                last = (item, target)
                continue
            }
            if files.fileExists(atPath: target.path) { try files.removeItem(at: target) }
            try files.copyItem(at: item, to: target)
        }
        guard let last else { return false }
        let moving = new.appending(path: "\(newName).store.moving")
        if files.fileExists(atPath: moving.path) { try files.removeItem(at: moving) }
        try files.copyItem(at: last.from, to: moving)
        try files.moveItem(at: moving, to: last.to)
        return true
    }

    /// Settings saved under the old identifier, for keys the new one does not have yet.
    public static func adoptSettings(from domain: String, into defaults: UserDefaults) {
        guard let old = defaults.persistentDomain(forName: domain) else { return }
        // API keys stay behind: they belong in the keychain, and copying them again would bring back a deleted one.
        for (key, value) in old where !key.hasPrefix(APIKeys.prefix) && defaults.object(forKey: key) == nil {
            defaults.set(value, forKey: key)
        }
    }
}
