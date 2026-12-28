import Compression
import Foundation
import Testing
@testable import PulsrackKit

/// A binary property list written by hand: `objects` are the raw bytes of each object.
private func bplist(_ objects: [[UInt8]], count: UInt64? = nil, top: UInt64 = 0) -> Data {
    var out = Array("bplist00".utf8)
    var offsets: [Int] = []
    for object in objects {
        offsets.append(out.count)
        out += object
    }
    while out.count < 40 { out.append(0) }
    let table = out.count
    for offset in offsets { out += [UInt8(offset >> 8), UInt8(offset & 0xFF)] }
    func wide(_ value: UInt64) -> [UInt8] { (0..<8).reversed().map { UInt8(truncatingIfNeeded: value >> ($0 * 8)) } }
    out += [0, 0, 0, 0, 0, 0, 2, 1]
    out += wide(count ?? UInt64(objects.count)) + wide(top) + wide(UInt64(table))
    return Data(out)
}

@Test func damagedPropertyListsAreRejected() {
    let huge: [UInt8] = [0x13, 0x7F, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF]
    let broken: [Data] = [
        bplist([[0x08]], count: .max),
        bplist([[0x08]], top: .max),
        bplist([[0xA1, 0x00]]),                    // a list holding itself
        bplist([[0xA1, 0x01], [0xA1, 0x00]]),      // two lists holding each other
        bplist([[0xAF] + huge]),                   // a list of 9 quintillion entries
        bplist([[0x6F] + huge]),
        bplist([[0x1F]]),
    ]
    for data in broken { #expect(throws: ColliderImportError.self) { try BinaryPlistReader.parse(data) } }
}

private func zip(name: String, content: [UInt8], method: Int = 0, claimedName: Int? = nil, claimedSize: UInt32? = nil) -> Data {
    func two(_ v: Int) -> [UInt8] { [UInt8(v & 0xFF), UInt8(v >> 8 & 0xFF)] }
    func four(_ v: UInt32) -> [UInt8] { (0..<4).map { UInt8(truncatingIfNeeded: v >> ($0 * 8)) } }
    let size = UInt32(content.count), claimed = claimedSize ?? size, length = name.utf8.count
    let local: [UInt8] = [0x50, 0x4B, 3, 4] + two(20) + two(0) + two(method) + four(0) + four(0) + four(size) + four(claimed) + two(length) + two(0) + Array(name.utf8) + content
    var central: [UInt8] = [0x50, 0x4B, 1, 2] + two(20) + two(20) + two(0) + two(method) + four(0) + four(0) + four(size) + four(claimed)
    central += two(claimedName ?? length) + two(0) + two(0) + two(0) + two(0) + four(0) + four(0) + Array(name.utf8)
    let end: [UInt8] = [0x50, 0x4B, 5, 6] + two(0) + two(0) + two(1) + two(1) + four(UInt32(central.count)) + four(UInt32(local.count)) + two(0)
    return Data(local + central + end)
}

@Test func damagedZipFilesAreRejected() throws {
    #expect(try SimpleZipReader.extractEntries(from: zip(name: "a", content: [1, 2, 3])).count == 1)
    #expect(try SimpleZipReader.extractEntries(from: zip(name: "a", content: [1, 2, 3], claimedSize: 2)).isEmpty)
    #expect(throws: ColliderImportError.self) { try SimpleZipReader.extractEntries(from: zip(name: "a", content: [1], claimedName: 60_000)) }
    #expect(try SimpleZipReader.extractEntries(from: zip(name: "a", content: [1], claimedSize: .max)).isEmpty)
    #expect(SoundFiles.sounds(in: zip(name: "a", content: [1], claimedName: 60_000), origin: "x").isEmpty)

    // Deflate payload that expands beyond or short of claimedSize must be rejected, never silently truncated.
    let plain = [UInt8](repeating: 0x41, count: 128)
    var compressed = [UInt8](repeating: 0, count: 256)
    let compLen = compression_encode_buffer(&compressed, compressed.count, plain, plain.count, nil, COMPRESSION_ZLIB)
    let deflated = Array(compressed.prefix(compLen))
    #expect(try SimpleZipReader.extractEntries(from: zip(name: "ok", content: deflated, method: 8, claimedSize: 128)).first?.data.count == 128)
    #expect(try SimpleZipReader.extractEntries(from: zip(name: "under", content: deflated, method: 8, claimedSize: 64)).isEmpty)
    #expect(try SimpleZipReader.extractEntries(from: zip(name: "over", content: deflated, method: 8, claimedSize: 200)).isEmpty)
}

/// Any damage may make a file unreadable. None may crash the app.
@Test func randomDamageNeverCrashes() throws {
    let archive: [String: Any] = [
        "$objects": ["$null"],
        "$top": ["root": ["$class": ["$classname": "RYTMKit"], "name": "K",
                          "tracks": ["NS.objects": [["trackNumber": 1, "trackPage": ["type": 0, "parameters": ["NS.objects": [["paramShortName": "LEVEL", "paramMin": 9, "paramMax": 1, "paramCurrentValue": 5]]]]]]]] as [String: Any]],
    ]
    var seeds = [try PropertyListSerialization.data(fromPropertyList: archive, format: .binary, options: 0)]
    seeds.append(zip(name: "dir/file", content: [UInt8](seeds[0])))
    var state: UInt64 = 42
    func random(_ limit: Int) -> Int {
        state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return Int((state >> 33) % UInt64(limit))
    }
    let folder = FileManager.default.temporaryDirectory.appending(path: "pulsrack-fuzz-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let file = folder.appending(path: "x")
    for seed in seeds {
        for _ in 0..<1500 {
            var bytes = [UInt8](seed)
            for _ in 0...random(4) { bytes[random(bytes.count)] = [0, 1, 0x7F, 0x80, 0xFF, UInt8(random(256))][random(6)] }
            if random(5) == 0 { bytes.removeLast(random(bytes.count)) }
            try Data(bytes).write(to: file)
            _ = try? ColliderArchiveImporter.importFromURL(file)
            _ = SoundFiles.sounds(in: Data(bytes), origin: "x")
        }
    }
}

@Test func anOldPlainKeyMovesIntoTheVault() {
    let name = "pulsrack-test-\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: name)!
    defer { defaults.removePersistentDomain(forName: name) }
    let keys = APIKeys(vault: MemoryVault())
    defaults.set("old", forKey: "ai.key.P")
    #expect(keys.key(for: "P", movingFrom: defaults) == "old")
    #expect(defaults.object(forKey: "ai.key.P") == nil)
    // A leftover plain value never replaces what the vault holds.
    #expect(keys.save("new", for: "P"))
    defaults.set("stale", forKey: "ai.key.P")
    #expect(keys.key(for: "P", movingFrom: defaults) == "new")
    #expect(keys.save("", for: "P") && keys.key(for: "P", movingFrom: defaults) == nil)
}

private struct ClosedVault: SecretVault {
    func read(_ account: String) -> String? { nil }
    func write(_ value: String, account: String) -> Bool { false }
}

@Test func aKeyIsNotLostWhenTheVaultRefusesIt() {
    let name = "pulsrack-test-\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: name)!
    defer { defaults.removePersistentDomain(forName: name) }
    defaults.set("old", forKey: "ai.key.P")
    #expect(APIKeys(vault: ClosedVault()).key(for: "P", movingFrom: defaults) == "old")
    #expect(defaults.string(forKey: "ai.key.P") == "old")
}

@Test func theKeychainKeepsAKey() {
    let vault = KeychainVault(service: "pulsrack-test-\(UUID().uuidString)")
    defer { _ = vault.write("", account: "P") }
    #expect(vault.write("one", account: "P") && vault.read("P") == "one")
    #expect(vault.write("two", account: "P") && vault.read("P") == "two")
    #expect(vault.write("", account: "P") && vault.read("P") == nil)
}

@Test func endlessSysExStreamDropsAndRecovers() {
    var assembler = SysExAssembler()
    let start: [UInt32] = [3 << 28 | 1 << 20 | 6 << 16 | 0x0102, 0x0304_0506]
    let cont: [UInt32] = [3 << 28 | 2 << 20 | 6 << 16 | 0x0102, 0x0304_0506]
    let end: [UInt32] = [3 << 28 | 3 << 20 | 2 << 16 | 0x0708, 0]
    #expect(assembler.feed(words: start).isEmpty)
    let overLimitChunks = SysExAssembler.maxFrameBytes / 6 + 4
    for _ in 0..<overLimitChunks {
        #expect(assembler.feed(words: cont).isEmpty)
    }
    // Trailing End after overflow produces nothing, and a fresh single-packet SysEx still works.
    #expect(assembler.feed(words: end).isEmpty)
    let single: [UInt32] = [3 << 28 | 0 << 20 | 2 << 16 | 0x1122, 0]
    #expect(assembler.feed(words: single) == [Data([0xF0, 0x11, 0x22, 0xF7])])
}

@Test func apiKeysRefuseCleartextRemoteEndpoints() {
    #expect(APIKeys.allowsTransport(to: URL(string: "https://api.openai.com/v1/chat/completions")!, hasAPIKey: true))
    #expect(APIKeys.allowsTransport(to: URL(string: "http://127.0.0.1:11434/v1/chat/completions")!, hasAPIKey: true))
    #expect(APIKeys.allowsTransport(to: URL(string: "http://localhost:11434/v1/chat/completions")!, hasAPIKey: true))
    #expect(!APIKeys.allowsTransport(to: URL(string: "http://example.com/v1/chat/completions")!, hasAPIKey: true))
    #expect(APIKeys.allowsTransport(to: URL(string: "http://192.168.1.50:11434/v1/chat/completions")!, hasAPIKey: false))
}
