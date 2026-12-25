/// Writes to a device, reads it back, and puts the previous content back if the device holds something else.
public enum VerifiedWrite {
    public enum Outcome: String, Codable, Sendable {
        case verified, sendFailed, unverified, restored, restoreFailed
    }

    /// True when the device no longer holds what Pulsrack last saw there.
    public static func changedSinceSeen(_ current: ElektronSysEx.Dump, seen: [UInt8]?) -> Bool {
        seen.map { $0 != current.raw } ?? false
    }

    public static func run(previous: ElektronSysEx.Dump, next: ElektronSysEx.Dump,
                           isolation: isolated (any Actor)? = #isolation,
                           send: (ElektronSysEx.Dump) async -> Bool,
                           read: () async -> ElektronSysEx.Dump?) async -> Outcome {
        guard await send(next) else { return .sendFailed }
        // Without an answer nothing is known, so nothing more is sent.
        guard let there = await read() else { return .unverified }
        if there.raw == next.raw { return .verified }
        guard await send(previous), await read()?.raw == previous.raw else { return .restoreFailed }
        return .restored
    }
}
