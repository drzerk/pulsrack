/// Writes to a device, reads it back, and puts the previous content back if the device holds something else.
public enum VerifiedWrite {
    public enum Outcome: String, Codable, Sendable {
        case verified, sendFailed, unverified, restored, restoreFailed, notRestored
    }

    /// True when the device no longer holds what Pulsrack last saw there.
    public static func changedSinceSeen(_ current: ElektronSysEx.Dump, next: ElektronSysEx.Dump, seen: [UInt8]?) -> Bool {
        current.raw != next.raw && seen.map { $0 != current.raw } ?? false
    }

    /// Only a working-memory dump in the layout the device uses now may be written back.
    public static func canPutBack(_ old: ElektronSysEx.Dump, over current: ElektronSysEx.Dump) -> Bool {
        old.isWorking && old.raw.count == current.raw.count
    }

    public static func run(previous: ElektronSysEx.Dump, next: ElektronSysEx.Dump,
                           isolation: isolated (any Actor)? = #isolation,
                           send: (ElektronSysEx.Dump) async -> Bool,
                           read: () async -> ElektronSysEx.Dump?,
                           keep: (ElektronSysEx.Dump) -> Bool) async -> Outcome {
        guard await send(next) else { return .sendFailed }
        // Without an answer nothing is known, so nothing more is sent.
        guard var there = await read() else { return .unverified }
        if there.raw == next.raw { return .verified }
        // A late answer to an earlier request can look like a mismatch, so ask once more.
        guard let again = await read() else { return .unverified }
        there = again
        if there.raw == next.raw { return .verified }
        // What is there now may be someone's work: it is saved before it is overwritten.
        guard keep(there) else { return .notRestored }
        guard await send(previous), await read()?.raw == previous.raw else { return .restoreFailed }
        return .restored
    }
}
