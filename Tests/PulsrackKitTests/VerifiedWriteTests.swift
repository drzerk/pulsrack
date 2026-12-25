import Testing
@testable import PulsrackKit

/// A stand-in device: what it answers to each read, and what was sent to it.
private final class StandIn {
    var answers: [[UInt8]?]
    var sent: [[UInt8]] = []
    var reads = 0
    var accepts = true

    init(_ answers: [[UInt8]?]) { self.answers = answers }

    func send(_ dump: ElektronSysEx.Dump) async -> Bool {
        sent.append(dump.raw)
        return accepts
    }

    func read() async -> ElektronSysEx.Dump? {
        reads += 1
        return answers.isEmpty ? nil : answers.removeFirst().map { dump($0) }
    }
}

private func dump(_ raw: [UInt8]) -> ElektronSysEx.Dump {
    ElektronSysEx.Dump(object: .kit, isWorking: true, number: 0, raw: raw)
}

private func run(_ device: StandIn) async -> VerifiedWrite.Outcome {
    await VerifiedWrite.run(previous: dump([1]), next: dump([2]), send: device.send, read: device.read)
}

@Test func matchingReadBackIsVerified() async {
    let device = StandIn([[2]])
    #expect(await run(device) == .verified)
    #expect(device.sent == [[2]])
}

@Test func failedSendReadsNothing() async {
    let device = StandIn([[2]])
    device.accepts = false
    #expect(await run(device) == .sendFailed)
    #expect(device.reads == 0)
}

@Test func silentDeviceIsUnverified() async {
    let device = StandIn([nil])
    #expect(await run(device) == .unverified)
    #expect(device.sent == [[2]])
}

@Test func wrongReadBackRestores() async {
    let device = StandIn([[9], [1]])
    #expect(await run(device) == .restored)
    #expect(device.sent == [[2], [1]])
}

@Test func failedRestoreIsReported() async {
    let device = StandIn([[9], [9]])
    #expect(await run(device) == .restoreFailed)
}

@Test func changedOnlyWhenSeenAndDifferent() {
    #expect(!VerifiedWrite.changedSinceSeen(dump([1]), seen: nil))
    #expect(!VerifiedWrite.changedSinceSeen(dump([1]), seen: [1]))
    #expect(VerifiedWrite.changedSinceSeen(dump([1]), seen: [2]))
}
