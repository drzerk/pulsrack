import Foundation
import Testing
@testable import PulsrackKit

/// A stand-in that answers like Elektroid expects a device to. Simulated: no hardware was involved.
private func simulatedDevice(id: UInt8, name: String, os: String) -> ElektronAsk {
    { request, _, accept in
        guard ElektronIdentity.isRequest(request) else { return nil }
        let bytes = [UInt8](request)
        let message = ElektronIdentity.unpack(Array(bytes[6 ..< bytes.count - 1]))
        let data: [UInt8] = message[4] == 1
            ? [id, 2, 1, 2] + Array(name.utf8) + [0]
            : [0, 0, 0, 0, 0] + Array(os.utf8) + [0]
        let reply = ElektronIdentity.frame([0, 9, message[0], message[1], message[4] | 0x80] + data)
        return accept(reply) ? reply : nil
    }
}

private let pair = MIDIPortPair(name: "Elektron Analog Rytm MKII", inputID: 1, outputID: 2)

@Test func identityRequestHasTheKnownBytes() {
    #expect([UInt8](ElektronIdentity.request(.device, sequence: 0)) == [0xF0, 0x00, 0x20, 0x3C, 0x10, 0x00, 0, 0, 0, 0, 0, 0x01, 0xF7])
}

@Test func sevenBitPackingKeepsEveryByte() {
    let raw = (0 ... 255).map { UInt8($0) }
    #expect(ElektronIdentity.pack([0x80]) == [0x40, 0x00])
    for length in 0 ... 20 {
        let slice = Array(raw[120 ..< 120 + length])
        #expect(ElektronIdentity.pack(slice).allSatisfy { $0 < 0x80 })
        #expect(ElektronIdentity.unpack(ElektronIdentity.pack(slice)) == slice)
    }
}

@Test func aSimulatedRytmIsIdentified() async {
    let found = await DeviceDiscovery.run([pair], ask: simulatedDevice(id: 16, name: "Analog Rytm MKII", os: "1.74"))
    #expect(found.count == 1)
    #expect(found[0].isConfirmed)
    #expect(found[0].kind == .rytm)
    #expect(found[0].name == "Analog Rytm MKII")
    #expect(found[0].osVersion == "1.74")
}

@Test func aSilentPortStaysUnconfirmed() async {
    let found = await DeviceDiscovery.run([pair]) { _, _, _ in nil }
    #expect(found[0].isConfirmed == false)
    #expect(found[0].kind == .rytm)
    #expect(found[0].osVersion == nil)
}

@Test func onlyElektronPortsAreAsked() {
    let port = { MIDIEndpointDescriptor(id: $0, name: $1, isOverbridgePort: false) }
    let pairs = MIDIPortPair.elektron(inputs: [port(1, "mioXL DIN 1"), port(2, "Elektron Analog Four MKII")],
                                      outputs: [port(3, "mioXL DIN 1"), port(4, "Elektron Analog Four MKII"), port(5, "Elektron Analog Rytm MKII")])
    #expect(pairs == [MIDIPortPair(name: "Elektron Analog Four MKII", inputID: 2, outputID: 4)])
}

@Test func firmwareBeyondTheKnownLayoutsIsCalledUnchecked() {
    #expect(FirmwareSupport.of(.rytm, version: "1.72") == .dumpsKnown)
    #expect(FirmwareSupport.of(.rytm, version: "1.61E") == .dumpsKnown)
    #expect(FirmwareSupport.of(.rytm, version: "1.74") == .dumpsUnchecked)
    #expect(FirmwareSupport.of(.rytm, version: nil) == .unknown)
    #expect(FirmwareSupport.of(.four, version: "1.56") == .noDumps)
    #expect(FirmwareSupport.of(.rytm, version: "1.72").allowsDumpWrite)
    #expect(!FirmwareSupport.of(.rytm, version: "1.74").allowsDumpWrite)
}

@Test func dumpReadbackChecksOnlyChangedBytes() {
    let before: [UInt8] = [1, 2, 3]
    let sent: [UInt8] = [1, 9, 3]
    #expect(ElektronSysEx.changedBytesMatch(before: before, sent: sent, received: [8, 9, 7]))
    #expect(!ElektronSysEx.changedBytesMatch(before: before, sent: sent, received: [8, 2, 7]))
    #expect(!ElektronSysEx.changedBytesMatch(before: before, sent: sent, received: [1, 9]))
}

@Test func readOnlyLetsOnlyQuestionsThrough() {
    for object in ElektronSysEx.Object.allCases {
        #expect(MIDIWriteGate.allows(ElektronSysEx.workingRequest(object, number: 3), readOnly: true))
        #expect(MIDIWriteGate.allows(ElektronSysEx.storedRequest(object, number: 127), readOnly: true))
        let dump = ElektronSysEx.encode(.init(object: object, isWorking: true, number: 0, raw: [1, 2, 3]))
        #expect(!MIDIWriteGate.allows(dump, readOnly: true))
        #expect(MIDIWriteGate.allows(dump, readOnly: false))
    }
    #expect(MIDIWriteGate.allows(ElektronIdentity.request(.software, sequence: 2), readOnly: true))
    for bytes: [UInt8] in [[0xB0, 95, 100], [0x90, 60, 100], [0xC0, 1], [0xF8], [0xFA], [0xFC]] {
        #expect(!MIDIWriteGate.allows(Data(bytes), readOnly: true))
    }
}

@Test func nothingCanRideAlongWithARequest() {
    let write = Data([0xF0, 0x00, 0x20, 0x3C, 0x07, 0x00, 0x58, 0x01, 0x01, 0x00, 0x00, 0x00, 0x00, 0x05, 0xF7])
    #expect(!MIDIWriteGate.isReadRequest(write))
    #expect(!MIDIWriteGate.isReadRequest(ElektronSysEx.workingRequest(.kit) + write))
    #expect(!MIDIWriteGate.isReadRequest(ElektronIdentity.request(.device, sequence: 1) + write))
    // Another message type of the identity family, such as a file operation.
    #expect(!MIDIWriteGate.isReadRequest(ElektronIdentity.frame([0, 1, 0, 0, 0x50])))
    #expect(!MIDIWriteGate.isReadRequest(ElektronIdentity.frame([0, 1, 0, 0, 0x01, 0x00])))
}

@Test func theServiceStartsLocked() async {
    let service = RytmMIDIService()
    #expect(await service.isReadOnly)
    #expect(await service.sendSysEx(Data([0xF0, 0x7D, 0xF7]), to: 0) == false)
}
