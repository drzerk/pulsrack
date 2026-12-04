import Compression
import Foundation

/// Imported payload from a `.imazingapp` backup, folder, or individual Pulsrack NSKeyedArchiver file.
public struct ColliderImportResult: Sendable {
    public var kits: [RytmKit] = []
    public var snapshotBanks: [RytmSnapshotBank] = []
    public var standaloneTracks: [RytmTrack] = []
    public var standaloneMFX: [RytmMasterFX] = []
    public var limitMasterFilterResonance: Bool?

    public init() {}

    public var summary: String {
        var parts: [String] = []
        if !kits.isEmpty { parts.append("\(kits.count) Kits") }
        if !snapshotBanks.isEmpty { parts.append("\(snapshotBanks.count) Snapshot-Bänke") }
        if !standaloneTracks.isEmpty { parts.append("\(standaloneTracks.count) Spuren") }
        if !standaloneMFX.isEmpty { parts.append("\(standaloneMFX.count) MFX") }
        return parts.isEmpty ? "Keine Presets gefunden" : "Importiert: " + parts.joined(separator: ", ")
    }
}

public enum ColliderImportError: LocalizedError, Sendable {
    case invalidArchive(String)
    case unsupportedFormat

    public var errorDescription: String? {
        switch self {
        case .invalidArchive(let reason): "Das Collider-Archiv ist nicht lesbar: \(reason)"
        case .unsupportedFormat: "Die Datei ist weder ein Preset noch ein .imazingapp-Archiv."
        }
    }
}

/// Pure-Swift importer for Marcos Kohler's `Collider.imazingapp` (ZIP) and `NSKeyedArchiver` (`bplist00`) preset files.
public enum ColliderArchiveImporter {

    public static func importFromURL(_ url: URL) throws -> ColliderImportResult {
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir) else {
            throw ColliderImportError.invalidArchive("Die Datei \(url.lastPathComponent) gibt es nicht.")
        }

        if isDir.boolValue {
            return try importDirectory(url)
        }

        let data = try Data(contentsOf: url)
        if data.count >= 4 && data[0] == 0x50 && data[1] == 0x4B {
            return try importZipData(data)
        }
        if data.starts(with: Data("bplist00".utf8)) {
            let fallbackName = url.deletingPathExtension().lastPathComponent
            var result = ColliderImportResult()
            try decodeSinglePlist(data, fallbackName: fallbackName, categoryHint: url.deletingLastPathComponent().lastPathComponent, into: &result)
            return result
        }
        throw ColliderImportError.unsupportedFormat
    }

    private static func importDirectory(_ root: URL) throws -> ColliderImportResult {
        var result = ColliderImportResult()
        guard let enumerator = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.isRegularFileKey]) else {
            return result
        }
        for case let fileURL as URL in enumerator {
            guard (try? fileURL.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true else { continue }
            guard let data = try? Data(contentsOf: fileURL), data.starts(with: Data("bplist00".utf8)) else { continue }
            let parent = fileURL.deletingLastPathComponent().lastPathComponent
            try? decodeSinglePlist(data, fallbackName: fileURL.lastPathComponent, categoryHint: parent, into: &result)
        }
        return result
    }

    public static func importZipData(_ zipData: Data) throws -> ColliderImportResult {
        let entries = try SimpleZipReader.extractEntries(from: zipData)
        var result = ColliderImportResult()
        for entry in entries where entry.data.starts(with: Data("bplist00".utf8)) {
            let comps = entry.path.split(separator: "/").map(String.init)
            guard comps.count >= 2 else { continue }
            let fileName = comps.last ?? "Preset"
            let parentFolder = comps[comps.count - 2]
            if fileName == "com.marcoskohler.Collider.plist" {
                if let plist = try? BinaryPlistReader.parse(entry.data),
                   case .dict(let d) = plist {
                    switch d["Limit Master Filter Resonance"] {
                    case .bool(let b)?: result.limitMasterFilterResonance = b
                    case .string(let s)?: result.limitMasterFilterResonance = (s.lowercased() == "true")
                    default: break
                    }
                }
                continue
            }
            try? decodeSinglePlist(entry.data, fallbackName: fileName, categoryHint: parentFolder, into: &result)
        }
        return result
    }

    // MARK: - NSKeyedArchiver Graph Decoder

    private static func decodeSinglePlist(
        _ data: Data,
        fallbackName: String,
        categoryHint: String,
        into result: inout ColliderImportResult
    ) throws {
        let rootNode = try BinaryPlistReader.parse(data)
        guard case .dict(let topDict) = rootNode,
              case .array(let objects)? = topDict["$objects"],
              case .dict(let topMap)? = topDict["$top"],
              let rootRef = topMap["root"] else {
            return
        }

        let graph = KeyedGraph(objects: objects)
        guard let rootObj = graph.deref(rootRef) else { return }

        if let className = graph.className(of: rootObj) {
            switch className {
            case "RYTMKit":
                if var kit = decodeKit(rootObj, graph: graph) {
                    if kit.name == "NEW KIT" || kit.name.isEmpty { kit.name = fallbackName }
                    result.kits.append(kit)
                }
            case "RYTMTrack":
                if var track = decodeTrack(rootObj, graph: graph) {
                    if track.name == "NEW TRACK" || track.name.isEmpty { track.name = fallbackName }
                    result.standaloneTracks.append(track)
                }
            case "RYTMMFX":
                if var mfx = decodeMFX(rootObj, graph: graph) {
                    if mfx.name == "NEW MFX" || mfx.name.isEmpty { mfx.name = fallbackName }
                    result.standaloneMFX.append(mfx)
                }
            case "NSMutableArray", "NSArray":
                let items = graph.nsArrayElements(of: rootObj)
                if let first = items.first, graph.className(of: first) == "RYTMKit" {
                    let slots: [RytmKit?] = items.enumerated().map { idx, node in
                        guard var k = decodeKit(node, graph: graph) else { return nil }
                        if k.name == "NEW KIT" || k.name.isEmpty {
                            k.name = "\(fallbackName) #\(idx + 1)"
                        }
                        return k
                    }
                    if slots.contains(where: { $0 != nil }) {
                        result.snapshotBanks.append(RytmSnapshotBank(name: fallbackName, slots: slots))
                    }
                }
            default:
                break
            }
        }
    }

    private static func decodeKit(_ node: BPlistNode, graph: KeyedGraph) -> RytmKit? {
        guard case .dict(let d) = node else { return nil }
        var kit = RytmKit(name: graph.string(d["name"]) ?? "Imported Kit")
        kit.isLocked = graph.bool(d["lock"])

        if let tracksObj = graph.deref(d["tracks"]) {
            let decoded = graph.nsArrayElements(of: tracksObj).compactMap { decodeTrack($0, graph: graph) }
            if decoded.count == 12 {
                kit.tracks = decoded.sorted { $0.trackNumber < $1.trackNumber }
            }
        }
        if let mfxObj = graph.deref(d["mfx"]), let mfx = decodeMFX(mfxObj, graph: graph) {
            kit.mfx = mfx
        }
        if let scenesObj = graph.deref(d["scenes"]), case .dict(let sd) = scenesObj {
            let sel = graph.int(sd["selectedScene"]) ?? 255
            kit.activeSceneIndex = (sel >= 0 && sel < 12) ? sel : nil
            let lockAll = graph.bool(sd["lock"])
            if let entriesObj = graph.deref(sd["entries"]) {
                var byPad: [[RytmMacroEntry]] = Array(repeating: [], count: 12)
                for eNode in graph.nsArrayElements(of: entriesObj) {
                    if case .dict(let ed) = eNode {
                        let pad = graph.int(ed["pad"]) ?? 0
                        guard pad >= 0 && pad < 12 else { continue }
                        byPad[pad].append(RytmMacroEntry(
                            trackIndex: graph.int(ed["trackNumber"]) ?? 255,
                            destinationCode: graph.int(ed["type"]) ?? 255,
                            value: graph.int(ed["value"]) ?? 0,
                            isLocked: graph.bool(ed["lock"])
                        ))
                    }
                }
                for p in 0..<12 {
                    kit.scenes[p] = RytmScenePad(padIndex: p, isLocked: lockAll, entries: byPad[p])
                }
            }
        }
        if let perfsObj = graph.deref(d["performances"]), case .dict(let pd) = perfsObj {
            let lockAll = graph.bool(pd["lock"])
            if let entriesObj = graph.deref(pd["entries"]) {
                var byPad: [[RytmMacroEntry]] = Array(repeating: [], count: 12)
                for eNode in graph.nsArrayElements(of: entriesObj) {
                    if case .dict(let ed) = eNode {
                        let pad = graph.int(ed["pad"]) ?? 0
                        guard pad >= 0 && pad < 12 else { continue }
                        byPad[pad].append(RytmMacroEntry(
                            trackIndex: graph.int(ed["trackNumber"]) ?? 255,
                            destinationCode: graph.int(ed["type"]) ?? 255,
                            value: graph.int(ed["value"]) ?? 0,
                            isLocked: graph.bool(ed["lock"])
                        ))
                    }
                }
                for p in 0..<12 {
                    kit.performances[p] = RytmPerformancePad(padIndex: p, isLocked: lockAll, entries: byPad[p])
                }
            }
        }
        kit = kit.withoutPlaceholderMacros()
        return kit
    }

    /// The archive lists the synth knobs in the order the device shows them, with its own
    /// names. They are moved onto the catalog's parameters by position.
    private static func onCatalog(_ page: RytmPage, machine: RytmMachine, trackNumber: Int) -> RytmPage {
        // The archive shows no sweep depth for the bass tom and no pulse widths for the cowbells.
        let hidden: Set<Int> = switch machine {
        case .btClassic: [3]
        case .cbClassic, .cbMetallic: [4, 5]
        default: []
        }
        let shown = machine.synthParameters.filter { !hidden.contains($0.slot ?? -1) }
        guard shown.count == page.parameters.count else { return page }
        var next = RytmPage(kind: .synth, trackNumber: trackNumber, machine: machine)
        next.isLocked = page.isLocked
        for (entry, spec) in zip(page.parameters, shown) {
            guard var parameter = next[short: spec.shortName] else { continue }
            parameter.setClamped(spec.minValue < 0 && entry.minValue >= 0 ? entry.value - 64 : entry.value)
            parameter.isLocked = entry.isLocked
            next[short: spec.shortName] = parameter
        }
        return next
    }

    /// The archive stores the LFO destination as a position in the device's menu.
    private static func withDeviceDestination(_ page: RytmPage) -> RytmPage {
        let menu = [41] + Array(0...15) + [23, 16, 18, 17, 19, 20, 21, 24, 25, 26, 27, 31, 30, 32, 28, 29]
        var next = page
        guard var parameter = next[short: "DST"], menu.indices.contains(parameter.value) else { return page }
        parameter.maxValue = RytmDestination.none.rawValue
        parameter.defaultValue = RytmDestination.none.rawValue
        parameter.value = menu[parameter.value]
        next[short: "DST"] = parameter
        return next
    }

    private static func decodeTrack(_ node: BPlistNode, graph: KeyedGraph) -> RytmTrack? {
        guard case .dict(let d) = node else { return nil }
        let tNum = RytmParameter.clamp(graph.int(d["trackNumber"]) ?? 1, min: 1, max: 12)
        let role = RytmTrackRole(rawValue: tNum) ?? .bd
        var track = RytmTrack(role: role)
        if let rawName = graph.string(d["name"]), rawName != "NEW TRACK", !rawName.isEmpty {
            track.name = rawName
        }
        track.isLocked = graph.bool(d["lock"])

        if let tpObj = graph.deref(d["trackPage"]), let tp = decodePage(tpObj, fallbackKind: .track, graph: graph) {
            if let lvl = tp[short: "LEVEL"]?.value { track.level = lvl }
            if let mut = tp[short: "MUT"]?.value { track.isMuted = (mut != 0) }
            if let sol = tp[short: "SOL"]?.value { track.isSoloed = (sol != 0) }
            if let mac = tp[short: "MAC"]?.value { track.machineID = RytmParameter.clamp(mac, min: 0, max: 33) }
        }

        if let soundObj = graph.deref(d["sound"]), case .dict(let sd) = soundObj {
            track.sound.isLocked = graph.bool(sd["lock"])
            if let sName = graph.string(sd["soundName"]), sName != "NEW SOUND", !sName.isEmpty {
                track.sound.name = sName
            }
            if let p = graph.deref(sd["soundTrigPage"]).flatMap({ decodePage($0, fallbackKind: .trig, graph: graph) }) {
                track.sound.trigPage = p
            }
            if let p = graph.deref(sd["soundSynthPage"]).flatMap({ decodePage($0, fallbackKind: .synth, graph: graph) }) {
                track.sound.synthPage = onCatalog(p, machine: track.machine, trackNumber: tNum)
            }
            if let p = graph.deref(sd["soundSamplePage"]).flatMap({ decodePage($0, fallbackKind: .sample, graph: graph) }) {
                track.sound.samplePage = p
            }
            if let p = graph.deref(sd["soundFilterPage"]).flatMap({ decodePage($0, fallbackKind: .filter, graph: graph) }) {
                track.sound.filterPage = p
            }
            if let p = graph.deref(sd["soundAmpPage"]).flatMap({ decodePage($0, fallbackKind: .amp, graph: graph) }) {
                track.sound.ampPage = p
            }
            if let p = graph.deref(sd["soundLFOPage"]).flatMap({ decodePage($0, fallbackKind: .lfo, graph: graph) }) {
                track.sound.lfoPage = withDeviceDestination(p)
            }
            if let scm = graph.deref(sd["soundChromaticMode"]).flatMap({ decodeParam($0, graph: graph) }) {
                track.sound.chromaticMode = scm.value
            }
            if let ser = graph.deref(sd["envReset"]).flatMap({ decodeParam($0, graph: graph) }) {
                track.sound.envelopeReset = ser.value != 0
            }
            if let vtv = graph.deref(sd["velToVol"]).flatMap({ decodeParam($0, graph: graph) }) {
                track.sound.velocityToVolume = vtv.value != 0
            }
            if let lfx = graph.deref(sd["legacyFXSend"]).flatMap({ decodeParam($0, graph: graph) }) {
                track.sound.legacyFXSend = lfx.value != 0
            }
        }

        if let rObj = graph.deref(d["retrig"]), case .dict(let rd) = rObj {
            track.retrig = RytmRetrig(
                isLocked: graph.bool(rd["lock"]),
                rate: graph.deref(rd["retrig"]).flatMap { decodeParam($0, graph: graph)?.value } ?? 9,
                length: graph.deref(rd["length"]).flatMap { decodeParam($0, graph: graph)?.value } ?? 46,
                velocityCurve: graph.deref(rd["velCurve"]).flatMap { decodeParam($0, graph: graph)?.value } ?? 0,
                alwaysOn: (graph.deref(rd["alwaysOn"]).flatMap { decodeParam($0, graph: graph)?.value } ?? 0) != 0
            )
        }

        if let velObj = graph.deref(d["velMods"]) {
            track.velocityMods = graph.nsArrayElements(of: velObj).enumerated().map { idx, n in
                guard case .dict(let md) = n else { return RytmModSlot(id: idx) }
                return RytmModSlot(
                    id: idx,
                    destinationCode: graph.int(md["type"]) ?? RytmDestination.none.rawValue,
                    amount: graph.int(md["amount"]) ?? 0,
                    isLocked: graph.bool(md["lock"])
                )
            }
        }
        if let atObj = graph.deref(d["atMods"]) {
            track.aftertouchMods = graph.nsArrayElements(of: atObj).enumerated().map { idx, n in
                guard case .dict(let md) = n else { return RytmModSlot(id: idx) }
                return RytmModSlot(
                    id: idx,
                    destinationCode: graph.int(md["type"]) ?? RytmDestination.none.rawValue,
                    amount: graph.int(md["amount"]) ?? 0,
                    isLocked: graph.bool(md["lock"])
                )
            }
        }
        return track
    }

    private static func decodeMFX(_ node: BPlistNode, graph: KeyedGraph) -> RytmMasterFX? {
        guard case .dict(let d) = node else { return nil }
        var mfx = RytmMasterFX(name: graph.string(d["name"]) ?? "MASTER FX")
        mfx.isLocked = graph.bool(d["lock"])
        if let lvl = graph.deref(d["level"]).flatMap({ decodeParam($0, graph: graph) }) {
            mfx.level = lvl.value
        }
        if let p = graph.deref(d["delayPage"]).flatMap({ decodePage($0, fallbackKind: .delay, graph: graph) }) {
            mfx.delayPage = p
        }
        if let p = graph.deref(d["reverbPage"]).flatMap({ decodePage($0, fallbackKind: .reverb, graph: graph) }) {
            mfx.reverbPage = p
        }
        if let p = graph.deref(d["distPage"]).flatMap({ decodePage($0, fallbackKind: .distortion, graph: graph) }) {
            mfx.distortionPage = p
        }
        if let p = graph.deref(d["compPage"]).flatMap({ decodePage($0, fallbackKind: .compressor, graph: graph) }) {
            mfx.compressorPage = p
        }
        if let p = graph.deref(d["lfoPage"]).flatMap({ decodePage($0, fallbackKind: .fxLFO, graph: graph) }) {
            mfx.lfoPage = p
        }
        return mfx
    }

    private static func decodePage(_ node: BPlistNode, fallbackKind: RytmPageKind, graph: KeyedGraph) -> RytmPage? {
        guard case .dict(let d) = node else { return nil }
        let kind = RytmPageKind(rawValue: graph.int(d["type"]) ?? fallbackKind.rawValue) ?? fallbackKind
        let tNum = graph.int(d["trackNumber"]) ?? 1
        let isLocked = graph.bool(d["lock"])
        let paramsObj = graph.deref(d["parameters"])
        let params = paramsObj.map { graph.nsArrayElements(of: $0).compactMap { decodeParam($0, graph: graph) } } ?? []
        return RytmPage(kind: kind, trackNumber: tNum, isLocked: isLocked, parameters: params)
    }

    private static func decodeParam(_ node: BPlistNode, graph: KeyedGraph) -> RytmParameter? {
        guard case .dict(let d) = node else { return nil }
        let name = graph.string(d["paramName"]) ?? "Param"
        let short = graph.string(d["paramShortName"]) ?? name
        let lo = graph.int(d["paramMin"]) ?? 0
        let hi = graph.int(d["paramMax"]) ?? 127
        let def = graph.int(d["paramDefaultValue"]) ?? lo
        let cur = graph.int(d["paramCurrentValue"]) ?? def
        let lock = graph.bool(d["paramLock"])
        let tNum = graph.int(d["paramTrackNumber"]) ?? 1
        return RytmParameter(
            name: name,
            shortName: short,
            value: cur,
            defaultValue: def,
            minValue: lo,
            maxValue: hi,
            isLocked: lock,
            trackNumber: tNum
        )
    }
}

// MARK: - Keyed Archiver Helper

private struct KeyedGraph {
    let objects: [BPlistNode]

    func deref(_ node: BPlistNode?) -> BPlistNode? {
        guard let node else { return nil }
        if case .uid(let idx) = node {
            guard objects.indices.contains(idx) else { return nil }
            let resolved = objects[idx]
            if case .string(let s) = resolved, s == "$null" { return nil }
            return resolved
        }
        return node
    }

    func className(of node: BPlistNode) -> String? {
        guard case .dict(let d) = node,
              let clsObj = deref(d["$class"]),
              case .dict(let cd) = clsObj,
              case .string(let name)? = cd["$classname"] else { return nil }
        return name
    }

    func nsArrayElements(of node: BPlistNode) -> [BPlistNode] {
        guard case .dict(let d) = node,
              case .array(let raw)? = d["NS.objects"] else { return [] }
        return raw.compactMap { deref($0) }
    }

    func string(_ node: BPlistNode?) -> String? {
        guard let resolved = deref(node), case .string(let s) = resolved else { return nil }
        return s
    }

    func int(_ node: BPlistNode?) -> Int? {
        guard let resolved = deref(node) else { return nil }
        switch resolved {
        case .int(let v): return v
        case .bool(let b): return b ? 1 : 0
        default: return nil
        }
    }

    func bool(_ node: BPlistNode?) -> Bool {
        (int(node) ?? 0) != 0
    }
}

// MARK: - Minimal Binary Plist (`bplist00`) Reader Supporting UIDs

enum BPlistNode: Sendable {
    case null
    case bool(Bool)
    case int(Int)
    case real(Double)
    case data(Data)
    case string(String)
    case uid(Int)
    case array([BPlistNode])
    case dict([String: BPlistNode])
}

enum BinaryPlistReader {
    static func parse(_ rawData: Data) throws -> BPlistNode {
        let data = [UInt8](rawData)
        guard data.count >= 40, rawData.starts(with: Data("bplist00".utf8)) else {
            throw ColliderImportError.invalidArchive("Die Datei ist beschädigt.")
        }
        let trailerStart = data.count - 32
        let offsetIntSize = Int(data[trailerStart + 6])
        let objectRefSize = Int(data[trailerStart + 7])
        let numObjects = Int(readBEUInt(data, offset: trailerStart + 8, length: 8))
        let topObject = Int(readBEUInt(data, offset: trailerStart + 16, length: 8))
        let offsetTableOffset = Int(readBEUInt(data, offset: trailerStart + 24, length: 8))

        guard offsetIntSize > 0, objectRefSize > 0, numObjects > 0,
              offsetTableOffset + numObjects * offsetIntSize <= trailerStart else {
            throw ColliderImportError.invalidArchive("Die Datei ist beschädigt.")
        }

        var offsets = [Int](repeating: 0, count: numObjects)
        for i in 0 ..< numObjects {
            offsets[i] = Int(readBEUInt(data, offset: offsetTableOffset + i * offsetIntSize, length: offsetIntSize))
        }

        func readCount(at pos: inout Int, lowNibble: UInt8) throws -> Int {
            if lowNibble != 0x0F { return Int(lowNibble) }
            guard pos < data.count else { throw ColliderImportError.invalidArchive("Die Datei ist beschädigt.") }
            let intMarker = data[pos]
            pos += 1
            let byteCount = 1 << Int(intMarker & 0x0F)
            guard pos + byteCount <= data.count else { throw ColliderImportError.invalidArchive("Die Datei ist beschädigt.") }
            let value = Int(readBEUInt(data, offset: pos, length: byteCount))
            pos += byteCount
            return value
        }

        var cache = [BPlistNode?](repeating: nil, count: numObjects)
        func decodeObject(at index: Int) throws -> BPlistNode {
            guard offsets.indices.contains(index) else { throw ColliderImportError.invalidArchive("Die Datei ist beschädigt.") }
            if let cached = cache[index] { return cached }
            var pos = offsets[index]
            guard pos < data.count else { throw ColliderImportError.invalidArchive("Die Datei ist beschädigt.") }
            let marker = data[pos]
            pos += 1
            let kind = marker >> 4
            let info = marker & 0x0F

            let result: BPlistNode
            switch kind {
            case 0x0:
                switch info {
                case 0x08: result = .bool(false)
                case 0x09: result = .bool(true)
                default: result = .null
                }
            case 0x1:
                let byteCount = 1 << Int(info)
                guard pos + byteCount <= data.count else { throw ColliderImportError.invalidArchive("Die Datei ist beschädigt.") }
                if byteCount == 8 {
                    let bits = readBEUInt(data, offset: pos, length: 8)
                    result = .int(Int(bitPattern: UInt(truncatingIfNeeded: bits)))
                } else {
                    result = .int(Int(readBEUInt(data, offset: pos, length: byteCount)))
                }
            case 0x2:
                let byteCount = 1 << Int(info)
                guard pos + byteCount <= data.count else { throw ColliderImportError.invalidArchive("Die Datei ist beschädigt.") }
                if byteCount == 4 {
                    let bits = UInt32(readBEUInt(data, offset: pos, length: 4))
                    result = .real(Double(Float(bitPattern: bits)))
                } else {
                    let bits = readBEUInt(data, offset: pos, length: 8)
                    result = .real(Double(bitPattern: bits))
                }
            case 0x3:
                result = .real(0)
            case 0x4:
                let len = try readCount(at: &pos, lowNibble: info)
                guard pos + len <= data.count else { throw ColliderImportError.invalidArchive("Die Datei ist beschädigt.") }
                result = .data(rawData.subdata(in: pos ..< (pos + len)))
            case 0x5:
                let len = try readCount(at: &pos, lowNibble: info)
                guard pos + len <= data.count else { throw ColliderImportError.invalidArchive("Die Datei ist beschädigt.") }
                result = .string(String(decoding: data[pos ..< (pos + len)], as: UTF8.self))
            case 0x6:
                let charCount = try readCount(at: &pos, lowNibble: info)
                let byteLen = charCount * 2
                guard pos + byteLen <= data.count else { throw ColliderImportError.invalidArchive("Die Datei ist beschädigt.") }
                let slice = rawData.subdata(in: pos ..< (pos + byteLen))
                result = .string(String(data: slice, encoding: .utf16BigEndian) ?? "")
            case 0x8:
                let byteCount = Int(info) + 1
                guard pos + byteCount <= data.count else { throw ColliderImportError.invalidArchive("Die Datei ist beschädigt.") }
                result = .uid(Int(readBEUInt(data, offset: pos, length: byteCount)))
            case 0xA, 0xC:
                let count = try readCount(at: &pos, lowNibble: info)
                guard pos + count * objectRefSize <= data.count else { throw ColliderImportError.invalidArchive("Die Datei ist beschädigt.") }
                var arr = [BPlistNode]()
                arr.reserveCapacity(count)
                for i in 0 ..< count {
                    let ref = Int(readBEUInt(data, offset: pos + i * objectRefSize, length: objectRefSize))
                    arr.append(try decodeObject(at: ref))
                }
                result = .array(arr)
            case 0xD:
                let count = try readCount(at: &pos, lowNibble: info)
                guard pos + count * 2 * objectRefSize <= data.count else { throw ColliderImportError.invalidArchive("Die Datei ist beschädigt.") }
                var dict = [String: BPlistNode](minimumCapacity: count)
                for i in 0 ..< count {
                    let kRef = Int(readBEUInt(data, offset: pos + i * objectRefSize, length: objectRefSize))
                    let vRef = Int(readBEUInt(data, offset: pos + (count + i) * objectRefSize, length: objectRefSize))
                    if case .string(let key) = try decodeObject(at: kRef) {
                        dict[key] = try decodeObject(at: vRef)
                    }
                }
                result = .dict(dict)
            default:
                result = .null
            }
            cache[index] = result
            return result
        }

        return try decodeObject(at: topObject)
    }

    private static func readBEUInt(_ data: [UInt8], offset: Int, length: Int) -> UInt64 {
        var value: UInt64 = 0
        for i in 0 ..< length {
            value = (value << 8) | UInt64(data[offset + i])
        }
        return value
    }
}

// MARK: - Minimal Pure-Swift ZIP Reader (Stored & Deflate) for `.imazingapp`

struct ZipEntryData {
    let path: String
    let data: Data
}

enum SimpleZipReader {
    static func extractEntries(from data: Data) throws -> [ZipEntryData] {
        guard data.count >= 22 else { throw ColliderImportError.invalidArchive("Die Datei ist beschädigt.") }
        let searchStart = max(0, data.count - 65_557)
        var eocdOffset: Int?
        for idx in stride(from: data.count - 22, through: searchStart, by: -1) {
            if data[idx] == 0x50, data[idx + 1] == 0x4B, data[idx + 2] == 0x05, data[idx + 3] == 0x06 {
                eocdOffset = idx
                break
            }
        }
        guard let eocd = eocdOffset else { throw ColliderImportError.invalidArchive("Die Datei ist beschädigt.") }
        let totalEntries = Int(readLEUInt16(data, eocd + 10))
        let cdOffset = Int(readLEUInt32(data, eocd + 16))

        var entries: [ZipEntryData] = []
        var cursor = cdOffset
        for _ in 0 ..< totalEntries {
            guard cursor + 46 <= data.count,
                  data[cursor] == 0x50, data[cursor + 1] == 0x4B,
                  data[cursor + 2] == 0x01, data[cursor + 3] == 0x02 else { break }
            let method = readLEUInt16(data, cursor + 10)
            let compSize = Int(readLEUInt32(data, cursor + 20))
            let uncompSize = Int(readLEUInt32(data, cursor + 24))
            let nameLen = Int(readLEUInt16(data, cursor + 28))
            let extraLen = Int(readLEUInt16(data, cursor + 30))
            let commentLen = Int(readLEUInt16(data, cursor + 32))
            let localHeaderOffset = Int(readLEUInt32(data, cursor + 42))

            let nameSlice = data.subdata(in: (cursor + 46) ..< (cursor + 46 + nameLen))
            let name = String(decoding: nameSlice, as: UTF8.self)
            cursor += 46 + nameLen + extraLen + commentLen

            guard !name.hasSuffix("/"), uncompSize > 0, localHeaderOffset + 30 <= data.count else { continue }
            let lNameLen = Int(readLEUInt16(data, localHeaderOffset + 26))
            let lExtraLen = Int(readLEUInt16(data, localHeaderOffset + 28))
            let payloadStart = localHeaderOffset + 30 + lNameLen + lExtraLen
            guard payloadStart + compSize <= data.count else { continue }
            let payload = data.subdata(in: payloadStart ..< (payloadStart + compSize))

            if method == 0 {
                entries.append(ZipEntryData(path: name, data: payload))
            } else if method == 8, let inflated = inflateRaw(payload, expectedSize: uncompSize) {
                entries.append(ZipEntryData(path: name, data: inflated))
            }
        }
        return entries
    }

    private static func inflateRaw(_ src: Data, expectedSize: Int) -> Data? {
        var dst = Data(count: max(expectedSize, 64))
        let written = dst.withUnsafeMutableBytes { dstPtr -> Int in
            src.withUnsafeBytes { srcPtr -> Int in
                guard let sBase = srcPtr.baseAddress?.assumingMemoryBound(to: UInt8.self),
                      let dBase = dstPtr.baseAddress?.assumingMemoryBound(to: UInt8.self) else { return 0 }
                return compression_decode_buffer(dBase, expectedSize, sBase, src.count, nil, COMPRESSION_ZLIB)
            }
        }
        guard written > 0 else { return nil }
        dst.count = written
        return dst
    }

    private static func readLEUInt16(_ d: Data, _ o: Int) -> UInt16 {
        UInt16(d[o]) | (UInt16(d[o + 1]) << 8)
    }

    private static func readLEUInt32(_ d: Data, _ o: Int) -> UInt32 {
        UInt32(d[o]) | (UInt32(d[o + 1]) << 8) | (UInt32(d[o + 2]) << 16) | (UInt32(d[o + 3]) << 24)
    }
}
