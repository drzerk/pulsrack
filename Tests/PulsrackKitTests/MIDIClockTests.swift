import CoreMIDI
import Foundation
import Synchronization
import Testing
@testable import PulsrackKit

@Test func clocksFallTwentyFourToTheBeat() {
    var schedule = ClockSchedule(bpm: 120, from: 10)
    let events = schedule.due(now: 10, horizon: 10.5 - 0.001)
    #expect(events.count == 24)
    #expect(events.allSatisfy { $0.message == .clock })
    #expect(abs(events[23].time - (10 + 23.0 / 48)) < 1e-9)
}

@Test func nothingIsHandedOutTwice() {
    var schedule = ClockSchedule(bpm: 136, from: 0)
    var times: [Double] = []
    for step in 0 ..< 500 {
        let now = Double(step) * 0.02
        times += schedule.due(now: now, horizon: now + 0.12).map(\.time)
    }
    let interval = MIDITempo.tickInterval(bpm: 136)
    #expect(zip(times, times.dropFirst()).allSatisfy { abs($1 - $0 - interval) < 1e-9 })
}

@Test func eightyMinuteClockDoesNotDriftInSchedule() {
    var schedule = ClockSchedule(bpm: 136, from: 0)
    var count = 0
    var last = 0.0
    for tenth in 0 ..< 48_000 {
        let now = Double(tenth) / 10
        for event in schedule.due(now: now, horizon: min(now + 0.1, 4799.999)) {
            count += 1
            last = event.time
        }
    }
    #expect(count == 80 * 136 * 24)
    #expect(abs(last - (4800 - MIDITempo.tickInterval(bpm: 136))) < 0.001)
}

@Test func startGoesOutRightBeforeAClock() {
    var schedule = ClockSchedule(bpm: 120, from: 0)
    _ = schedule.due(now: 0, horizon: 0.1)
    schedule.queue(.start)
    let events = schedule.due(now: 0.1, horizon: 0.2)
    #expect(events[0].message == .start)
    #expect(events[1].message == .clock)
    #expect(events[0].time == events[1].time)
    #expect(events.filter { $0.message == .start }.count == 1)
}

@Test func aStallIsNotMadeUpInABurst() {
    var schedule = ClockSchedule(bpm: 120, from: 0)
    _ = schedule.due(now: 0, horizon: 0.1)
    let events = schedule.due(now: 60, horizon: 60.1)
    #expect(events.count <= 5)
    #expect(events.allSatisfy { $0.time >= 60 })
}

@Test func tempoStaysInRangeAndChangesTheSpacing() {
    #expect(MIDITempo.clamp(0) == 30)
    #expect(MIDITempo.clamp(.infinity) == 120)
    var schedule = ClockSchedule(bpm: 120, from: 0)
    schedule.bpm = 150
    let events = schedule.due(now: 0, horizon: 0.05)
    #expect(abs(events[1].time - events[0].time - 60.0 / 3600) < 1e-9)
}

@Test func programChangesSelectPatterns() {
    #expect(ProgramChange.bytes(channel: 13, pattern: 0) == [0xCD, 0])
    #expect(ProgramChange.bytes(channel: 13, pattern: ProjectSlotItem.index(forCode: "H16")!) == [0xCD, 127])
    #expect(ProgramChange.bytes(channel: 40, pattern: 400) == [0xCF, 127])
}

@Test func incomingClockIsNoticed() {
    #expect(SysExAssembler.hasClock(words: [0x10F8_0000]))
    #expect(!SysExAssembler.hasClock(words: [0x10FA_0000]))
    // Data words of a SysEx packet are not read as clocks.
    #expect(!SysExAssembler.hasClock(words: [0x3006_0000, 0x10F8_0000]))
}

/// A MIDI destination made by the test itself. Simulated: it stands where a device would.
private final class VirtualDevice: Sendable {
    private let received = Mutex<[UInt8]>([])
    private let refs = Mutex<(MIDIClientRef, MIDIEndpointRef)>((0, 0))
    let id: Int32

    init() {
        var client: MIDIClientRef = 0
        MIDIClientCreateWithBlock("PulsrackTest" as CFString, &client, nil)
        var endpoint: MIDIEndpointRef = 0
        let sink = Sink()
        MIDIDestinationCreateWithProtocol(client, "Pulsrack Test Sink \(UUID().uuidString)" as CFString, ._1_0, &endpoint) { list, _ in
            sink.take(list)
        }
        var uid: Int32 = 0
        MIDIObjectGetIntegerProperty(endpoint, kMIDIPropertyUniqueID, &uid)
        id = uid
        self.sink = sink
        refs.withLock { $0 = (client, endpoint) }
    }

    private let sink: Sink
    var bytes: [UInt8] { sink.bytes }

    deinit {
        let (client, endpoint) = refs.withLock { $0 }
        MIDIEndpointDispose(endpoint)
        MIDIClientDispose(client)
    }
}

/// Status bytes of the system and channel messages that arrived.
private final class Sink: Sendable {
    private let store = Mutex<[UInt8]>([])
    var bytes: [UInt8] { store.withLock { $0 } }

    func take(_ list: UnsafePointer<MIDIEventList>) {
        for packet in list.unsafeSequence() {
            for word in packet.words() where word >> 28 == 1 || word >> 28 == 2 {
                store.withLock { $0.append(UInt8(word >> 16 & 0xFF)) }
            }
        }
    }
}

@Suite(.serialized) struct TransportOverCoreMIDI {
    @Test func aLockedTransportSendsNothing() async throws {
        let device = VirtualDevice()
        let transport = MIDITransport(service: RytmMIDIService())
        await transport.setDestinations([device.id])
        await transport.setClock(true)
        await transport.play()
        await transport.select(pattern: 3, outputs: [(device.id, 13)])
        try await Task.sleep(for: .milliseconds(200))
        #expect(device.bytes.isEmpty)
        #expect(await transport.state == .init())
    }

    @Test func startClockAndStopArriveInOrder() async throws {
        let device = VirtualDevice()
        let service = RytmMIDIService()
        await service.setReadOnly(false)
        let transport = MIDITransport(service: service)
        await transport.setDestinations([device.id, device.id])
        await transport.setTempo(136)
        await transport.setClock(true)
        await transport.play()
        try await Task.sleep(for: .milliseconds(400))
        await transport.stop()
        await transport.select(pattern: 3, outputs: [(device.id, 13)])
        await transport.halt()
        try await Task.sleep(for: .milliseconds(300))
        let bytes = device.bytes
        let start = try #require(bytes.firstIndex(of: 0xFA))
        let stop = try #require(bytes.firstIndex(of: 0xFC))
        #expect(start < stop)
        #expect(bytes.filter { $0 == 0xFA }.count == 1)
        #expect(bytes.filter { $0 == 0xF8 }.count > 10)
        #expect(bytes.contains(0xCD))
        #expect(await transport.state == .init())
    }
}

extension TransportOverCoreMIDI {
    @Test func theFourPlaysAlongAndFallsSilentOnStop() async throws {
        let device = VirtualDevice()
        let service = RytmMIDIService()
        await service.setReadOnly(false)
        let transport = MIDITransport(service: service)
        await transport.setDestinations([device.id])
        await transport.setTempo(136)
        let part = LiveShow.parts()[4]
        await transport.setFour(LiveShow.fourPattern(for: part, root: .f, scale: .minor, base: RytmPattern(name: "x")), output: device.id)
        await transport.setClock(true)
        await transport.play()
        try await Task.sleep(for: .milliseconds(900))
        #expect(await transport.bar() == 0)
        await transport.stop()
        try await Task.sleep(for: .milliseconds(200))
        let afterStop = device.bytes.count { $0 & 0xF0 == 0x90 }
        try await Task.sleep(for: .milliseconds(300))
        #expect(afterStop > 0)
        #expect(device.bytes.count { $0 & 0xF0 == 0x90 } == afterStop)
        let lastOn = try #require(device.bytes.lastIndex { $0 & 0xF0 == 0x90 })
        #expect(device.bytes.suffix(from: lastOn).contains { $0 & 0xF0 == 0x80 })
        await transport.halt()
    }
}
