import Foundation
import SwiftData
import PulsrackKit

/// Complete CLI & MCP Tool catalog for Pulsrack (`pulsrack <cmd>` and `pulsrack mcp`).
/// Every command runs on `@MainActor` inside the live `Pulsrack.app` process so the OLED, pads, encoders, and CoreMIDI update immediately.
enum AgentCommands {
    static let all: [AgentCommand] = [
        // 1. Studio Telemetry
        AgentCommand(
            name: "status",
            summary: "Show live Pulsrack studio state, active Kit, selected Track, BPM, Deck, Pad Mode, and MIDI status.",
            example: "pulsrack status --json",
            readOnly: true
        ) { _, model in
            let kits = try model.container.mainContext.fetchCount(FetchDescriptor<KitDocument>())
            let banks = try model.container.mainContext.fetchCount(FetchDescriptor<SnapshotBankDocument>())
            return [
                "running": true,
                "deck": model.sidebar?.rawValue ?? "kit",
                "padMode": model.hardwarePadMode.rawValue,
                "activePage": model.activeHardwarePage.shortCode,
                "activeKit": model.liveKit.name,
                "selectedTrack": model.selectedTrackNumber,
                "selectedTrackRole": model.selectedTrack.role.code,
                "selectedMachine": model.selectedTrack.machine.name,
                "bpm": Int(model.livePattern.bpm),
                "morphPercent": Int((model.morphPosition * 100).rounded()),
                "savedKits": kits,
                "snapshotBanks": banks,
                "midiConnected": model.midiProfile.selectedOutputID != nil,
                "statusMessage": model.statusMessage,
            ] as JSONObject
        },

        // 2. Steer Hardware UI Deck / Page / Pad Mode
        AgentCommand(
            name: "open",
            summary: "Switch the active hardware deck, parameter page, pad mode, or selected track in the window.",
            params: [
                .init(name: "deck", positional: true, help: "kit, mixer, chromatic, pattern, scenes, live, projects, sounds, record, studio, setlist, library, or history"),
                .init(name: "page", help: "trig, synth, sample, filter, amp, lfo, delay, reverb, distortion, compressor, or fxLFO"),
                .init(name: "pad-mode", help: "TRK, MUTE, CHROM, SCENE, PERF, or LINK"),
                .init(name: "track", kind: .integer, help: "select Track 1..12"),
            ],
            example: "pulsrack open kit --page filter --track 1 --json"
        ) { args, model in
            if let deckName = args.string("deck"), !deckName.isEmpty {
                guard let deck = SidebarItem(rawValue: deckName.lowercased()) else {
                    throw AgentError.usage("no deck \"\(deckName)\". Decks: \(SidebarItem.allCases.map(\.rawValue).joined(separator: ", "))")
                }
                model.sidebar = deck
            }
            if let pageName = args.string("page"), !pageName.isEmpty {
                model.activeHardwarePage = try resolvePageKind(pageName)
            }
            if let pm = args.string("pad-mode"), !pm.isEmpty {
                guard let mode = HardwarePadMode.allCases.first(where: { $0.rawValue.caseInsensitiveCompare(pm) == .orderedSame }) else {
                    throw AgentError.usage("unknown --pad-mode \"\(pm)\". Modes: TRK, MUTE, CHROM, SCENE, PERF, LINK")
                }
                model.hardwarePadMode = mode
            }
            if let t = try args.optionalInt("track") {
                guard (1...12).contains(t) else { throw AgentError.usage("--track must be between 1 and 12") }
                model.selectedTrackNumber = t
            }
            return [
                "deck": model.sidebar?.rawValue ?? "kit",
                "page": model.activeHardwarePage.shortCode,
                "padMode": model.hardwarePadMode.rawValue,
                "selectedTrack": model.selectedTrackNumber,
            ] as JSONObject
        },

        // 3. Machine Catalog
        AgentCommand(
            name: "machines list",
            summary: "List all 34 Analog Rytm OS 1.70 synthesis machines (optionally filtered to those allowed on a Track).",
            params: [
                .init(name: "track", kind: .integer, help: "filter to machines valid on Track 1..12"),
            ],
            example: "pulsrack machines list --track 1 --json",
            readOnly: true
        ) { args, model in
            let list: [RytmMachine]
            if let t = try args.optionalInt("track") {
                guard let role = RytmTrackRole(rawValue: t) else {
                    throw AgentError.usage("--track must be 1..12")
                }
                list = role.allowedMachines
            } else {
                list = RytmMachine.allCases
            }
            let items: [JSONObject] = list.map { m in
                [
                    "id": m.rawValue,
                    "name": m.name,
                    "shortCode": m.shortCode,
                    "os170": m.isOS170Addition,
                    "parameters": m.synthParameters.map { "\($0.shortName) (\($0.minValue)..\($0.maxValue))" },
                ]
            }
            return ["machines": items, "total": items.count, "activeTrack": model.selectedTrackNumber] as JSONObject
        },

        // 4. Kits Library
        AgentCommand(
            name: "kits list",
            summary: "List saved and imported Kits in the Pulsrack library.",
            params: [
                .init(name: "search", help: "filter by Kit name or machine code"),
                .init(name: "limit", kind: .integer, help: "max items (default 50)"),
                .init(name: "offset", kind: .integer, help: "pagination offset"),
            ],
            example: "pulsrack kits list --search 808 --json",
            readOnly: true
        ) { args, model in
            var docs = try model.container.mainContext.fetch(FetchDescriptor<KitDocument>(sortBy: [SortDescriptor(\.updatedAt, order: .reverse)]))
            if let q = args.string("search"), !q.isEmpty {
                docs = docs.filter { $0.title.localizedStandardContains(q) || $0.summary.localizedStandardContains(q) }
            }
            let limit = try args.int("limit", default: 50)
            let offset = try args.int("offset", default: 0)
            let slice = docs.dropFirst(offset).prefix(limit)
            var out: JSONObject = [
                "kits": slice.map { $0.agentJSON(selectedID: model.selectedKitDocID) },
                "total": docs.count,
            ]
            if offset + slice.count < docs.count { out["nextOffset"] = offset + slice.count }
            return out
        },

        AgentCommand(
            name: "kits show",
            summary: "Inspect the live active Kit (or a saved Kit by --id), including all 12 Tracks, Machines, and FX.",
            params: [
                .init(name: "id", help: "optional 8-char Kit ID from `kits list`; omit to inspect the live Kit"),
            ],
            example: "pulsrack kits show --json",
            readOnly: true
        ) { args, model in
            let kit: RytmKit
            if let id = args.string("id"), !id.isEmpty {
                kit = try findKitDoc(id, in: model).decodedKit
            } else {
                kit = model.liveKit
            }
            return kitJSON(kit)
        },

        AgentCommand(
            name: "kits new",
            summary: "Create a new initialized Analog Rytm Kit and load it onto the hardware deck.",
            params: [
                .init(name: "title", required: true, help: "name for the new Kit"),
            ],
            example: "pulsrack kits new --title \"Warehouse Dub\" --json"
        ) { args, model in
            let title = try args.required("title")
            model.createNewKit(name: title)
            return ["name": model.liveKit.name, "tracks": model.liveKit.tracks.count] as JSONObject
        },

        AgentCommand(
            name: "kits load",
            summary: "Load a saved Kit from the library onto the live hardware deck.",
            params: [
                .init(name: "id", required: true, positional: true, help: "8-char Kit ID from `kits list`"),
            ],
            example: "pulsrack kits load 4a8f12c0 --json"
        ) { args, model in
            let doc = try findKitDoc(try args.required("id"), in: model)
            model.loadKitDocument(doc)
            return doc.agentJSON(selectedID: model.selectedKitDocID)
        },

        AgentCommand(
            name: "kits duplicate",
            summary: "Duplicate the active live Kit in the library.",
            example: "pulsrack kits duplicate --json"
        ) { _, model in
            model.duplicateActiveKit()
            return ["name": model.liveKit.name, "summary": model.liveKit.machineSummary] as JSONObject
        },

        AgentCommand(
            name: "kits delete",
            summary: "Delete a saved Kit from the library.",
            params: [
                .init(name: "id", required: true, positional: true, help: "8-char Kit ID from `kits list`"),
            ],
            example: "pulsrack kits delete 4a8f12c0 --yes --json",
            destructive: true
        ) { args, model in
            let doc = try findKitDoc(try args.required("id"), in: model)
            let info = doc.agentJSON(selectedID: model.selectedKitDocID)
            guard args.confirmed else {
                return ["deleted": false, "wouldDelete": info, "hint": "add --yes to delete it"] as JSONObject
            }
            model.deleteKitDocument(doc)
            return ["deleted": true, "kit": info] as JSONObject
        },

        AgentCommand(
            name: "set new",
            summary: "Create an empty setlist and make it the active one.",
            params: [.init(name: "title", required: true, help: "name of the setlist")],
            example: "pulsrack set new --title \"Friday\" --json"
        ) { args, model in
            let title = try args.required("title")
            let list = model.createSetlist()
            list.title = KitTitle.clean(title, fallback: list.title)
            model.saveLibrary()
            return setJSON(model)
        },

        AgentCommand(
            name: "set add",
            summary: "Add the current Kit and Pattern to the active setlist.",
            params: [
                .init(name: "title", help: "name of the entry (defaults to the Pattern name)"),
                .init(name: "note", help: "what to do on stage"),
            ],
            example: "pulsrack set add --title \"Break\" --note \"Kick raus\" --json"
        ) { args, model in
            let title = KitTitle.clean(args.string("title") ?? "", fallback: model.livePattern.name)
            let entry = SetEntry(title: title, note: String((args.string("note") ?? "").prefix(500)), kit: model.liveKit, pattern: model.livePattern)
            model.changeSetlist { $0.append(entry) }
            model.setEntrySelection = entry.id
            return setJSON(model)
        },

        AgentCommand(
            name: "set build",
            summary: "Create a new setlist that takes the current Kit and Pattern through a whole live arc. Existing sets stay.",
            params: [
                .init(name: "title", help: "name of the setlist"),
                .init(name: "arc", help: "classic (one arc, 7 parts, default), waves (25 parts, drums) or show (eight phases for Rytm and Four with bar lengths)"),
                .init(name: "minutes", kind: .integer, help: "length of a show, 40..180 (default 80)"),
            ],
            example: "pulsrack set build --title \"Warehouse\" --arc waves --json"
        ) { args, model in
            let wanted = args.string("arc") ?? "classic"
            if wanted.lowercased() == "show" {
                let minutes = try args.int("minutes", default: 80)
                guard (40...180).contains(minutes) else { throw AgentError.usage("--minutes must be 40..180") }
                guard model.buildShowFromCurrent(title: args.string("title"), minutes: Double(minutes)) != nil else { throw AgentError.invalid(model.statusMessage) }
                return setJSON(model)
            }
            guard let arc = LiveArcKind(rawValue: wanted.lowercased()) else { throw AgentError.usage("--arc must be classic or waves, not \"\(wanted)\"") }
            guard model.buildSetFromCurrent(title: args.string("title"), arc: arc) != nil else { throw AgentError.invalid(model.statusMessage) }
            return setJSON(model)
        },

        AgentCommand(
            name: "set show",
            summary: "Show the active setlist and what would weaken it live.",
            example: "pulsrack set show --json",
            readOnly: true
        ) { _, model in
            setJSON(model)
        },

        // 5. Archive Import
        AgentCommand(
            name: "archive import",
            summary: "Import a Collider.imazingapp archive, Pulsrack Documents folder, or .syx dump into the library.",
            params: [
                .init(name: "path", required: true, help: "path to .imazingapp, preset folder, or .syx file"),
            ],
            example: "pulsrack archive import --path \"/Users/a/Documents/elektron collider/Collider.imazingapp\" --json"
        ) { args, model in
            let url = URL(fileURLWithPath: (try args.required("path") as NSString).expandingTildeInPath)
            FilePanels.importURL(url, into: model)
            let count = try model.container.mainContext.fetchCount(FetchDescriptor<KitDocument>())
            return ["status": model.statusMessage, "totalKits": count, "activeKit": model.liveKit.name] as JSONObject
        },

        // 6. Track & Parameter Sound Design
        AgentCommand(
            name: "tracks show",
            summary: "Show all synthesis, sample, filter, amp, LFO, retrig, and modulation parameters of a Track (defaults to selected Track).",
            params: [
                .init(name: "track", kind: .integer, help: "Track number 1..12 (defaults to selected Track)"),
            ],
            example: "pulsrack tracks show --track 1 --json",
            readOnly: true
        ) { args, model in
            let tNum = try args.optionalInt("track") ?? model.selectedTrackNumber
            guard (1...12).contains(tNum) else { throw AgentError.usage("--track must be 1..12") }
            return trackDetailJSON(model.liveKit.tracks[tNum - 1])
        },

        AgentCommand(
            name: "tracks update",
            summary: "Update a Track's synthesis Machine (all 34 OS 1.70 engines), level, mute, solo, or lock.",
            params: [
                .init(name: "track", kind: .integer, required: true, help: "Track number 1..12"),
                .init(name: "machine", help: "Machine name, shortCode (e.g. SY Raw, SRAW, DVCO, HHLB), or ID 0..33"),
                .init(name: "level", kind: .integer, help: "Track mixer level 0..127"),
                .init(name: "mute", kind: .boolean, help: "true or false"),
                .init(name: "solo", kind: .boolean, help: "true or false"),
                .init(name: "lock", kind: .boolean, help: "lock Track against Flavor/Morph"),
            ],
            example: "pulsrack tracks update --track 1 --machine \"SY Raw\" --level 114 --lock true --json"
        ) { args, model in
            let tNum = try args.int("track", default: model.selectedTrackNumber)
            guard (1...12).contains(tNum) else { throw AgentError.usage("--track must be 1..12") }
            model.selectedTrackNumber = tNum
            let idx = tNum - 1

            if let rawMac = args.string("machine"), !rawMac.isEmpty {
                let machine = try resolveMachine(rawMac)
                guard model.liveKit.tracks[idx].role.allowedMachines.contains(machine) else {
                    let allowed = model.liveKit.tracks[idx].role.allowedMachines.map(\.name).joined(separator: ", ")
                    throw AgentError.invalid("\(machine.name) is not supported on T\(tNum) \(model.liveKit.tracks[idx].role.code). Allowed: \(allowed)")
                }
                model.setMachine(machine, forTrack: tNum)
            }
            if let lvl = try args.optionalInt("level") {
                model.liveKit.tracks[idx].level = RytmParameter.clamp(lvl, min: 0, max: 127)
            }
            if let mute = try args.bool("mute") {
                model.liveKit.tracks[idx].isMuted = mute
            }
            if let solo = try args.bool("solo") {
                model.liveKit.tracks[idx].isSoloed = solo
            }
            if let lock = try args.bool("lock") {
                model.liveKit.tracks[idx].isLocked = lock
            }
            model.persistActiveKitIfBound()
            return [
                "track": tNum,
                "role": model.liveKit.tracks[idx].role.code,
                "machine": model.liveKit.tracks[idx].machine.name,
                "level": model.liveKit.tracks[idx].level,
                "muted": model.liveKit.tracks[idx].isMuted,
                "locked": model.liveKit.tracks[idx].isLocked,
            ] as JSONObject
        },

        AgentCommand(
            name: "params set",
            summary: "Set any Synth, Sample, Filter, Amp, LFO, Trig, or Master FX parameter (streams 14-bit NRPN/CC live).",
            params: [
                .init(name: "track", kind: .integer, help: "1..12 for drum voices, or 13 for Master FX (defaults to selected Track)"),
                .init(name: "page", required: true, help: "trig, synth, sample, filter, amp, lfo, delay, reverb, distortion, compressor, fxLFO"),
                .init(name: "param", required: true, help: "parameter short code (e.g. TUN, FRQ, RES, DEC, OVR) or encoder index 0..7"),
                .init(name: "value", kind: .integer, required: true, help: "integer parameter value (clamped to valid range)"),
                .init(name: "lock", kind: .boolean, help: "optional parameter lock flag"),
            ],
            example: "pulsrack params set --track 1 --page filter --param FRQ --value 84 --json"
        ) { args, model in
            let pageKind = try resolvePageKind(try args.required("page"))
            let isFX = [.delay, .reverb, .distortion, .compressor, .fxLFO].contains(pageKind)
            let tNum = isFX ? 13 : (try args.optionalInt("track") ?? model.selectedTrackNumber)
            guard tNum == 13 || (1...12).contains(tNum) else { throw AgentError.usage("--track must be 1..12 (or 13 for FX)") }

            let pageOpt = tNum == 13 ? model.liveKit.mfx.page(for: pageKind) : model.liveKit.tracks[tNum - 1].sound.page(for: pageKind)
            guard let page = pageOpt else { throw AgentError.invalid("page \(pageKind.title) not available on track \(tNum)") }

            let query = try args.required("param")
            let pIdx: Int
            if let idx = Int(query), page.parameters.indices.contains(idx) {
                pIdx = idx
            } else if let idx = page.parameters.firstIndex(where: {
                $0.shortName.caseInsensitiveCompare(query) == .orderedSame || $0.name.localizedStandardContains(query)
            }) {
                pIdx = idx
            } else {
                let valid = page.parameters.map(\.shortName).joined(separator: ", ")
                throw AgentError.notFound("no parameter \"\(query)\" on \(pageKind.title). Valid: \(valid)")
            }

            if tNum != 13 { model.selectedTrackNumber = tNum }
            model.activeHardwarePage = pageKind
            let newVal = try args.int("value", default: 0)
            model.updateParameter(trackNumber: tNum, pageKind: pageKind, paramIndex: pIdx, newValue: newVal)

            if let lock = try args.bool("lock") {
                let currentLocked = (tNum == 13 ? model.liveKit.mfx.page(for: pageKind) : model.liveKit.tracks[tNum - 1].sound.page(for: pageKind))?.parameters[pIdx].isLocked ?? false
                if currentLocked != lock {
                    model.toggleParameterLock(trackNumber: tNum, pageKind: pageKind, paramIndex: pIdx)
                }
            }

            let updated = (tNum == 13 ? model.liveKit.mfx.page(for: pageKind) : model.liveKit.tracks[tNum - 1].sound.page(for: pageKind))!.parameters[pIdx]
            model.selectedParam = SelectedParamFocus(trackNumber: tNum, pageKind: pageKind, paramIndex: pIdx)
            return [
                "track": tNum,
                "page": pageKind.shortCode,
                "param": updated.shortName,
                "name": updated.name,
                "value": updated.value,
                "formatted": updated.formattedValue,
                "locked": updated.isLocked,
            ] as JSONObject
        },

        // 7. Heuristic Flavor Generation
        AgentCommand(
            name: "flavor roll",
            summary: "Roll a musical Pulsrack Flavor (Subs, Tonal, Snap, Dark, Dirty, Sparkle) across all unlocked Tracks.",
            params: [
                .init(name: "flavor", help: "Subs, Tonal, Snap, Dark, Dirty, or Sparkle (defaults to active Flavor)"),
                .init(name: "swap-machines", kind: .boolean, help: "allow changing synthesis engines on unlocked Tracks"),
                .init(name: "seed", kind: .integer, help: "optional deterministic seed"),
            ],
            example: "pulsrack flavor roll --flavor Subs --swap-machines true --json"
        ) { args, model in
            if let fRaw = args.string("flavor"), !fRaw.isEmpty {
                guard let f = KitFlavor.allCases.first(where: { $0.rawValue.caseInsensitiveCompare(fRaw) == .orderedSame }) else {
                    throw AgentError.usage("unknown --flavor \"\(fRaw)\". Flavors: \(KitFlavor.allCases.map(\.rawValue).joined(separator: ", "))")
                }
                model.selectedFlavor = f
            }
            if let swap = try args.bool("swap-machines") {
                model.flavorChangesMachines = swap
            }
            if let seed = try args.optionalInt("seed") {
                model.pushUndoSnapshot()
                model.liveKit = GeneratorEngine.applyFlavor(
                    model.selectedFlavor,
                    to: model.liveKit,
                    limitFilterResonance: model.limitFilterResonance,
                    changeMachines: model.flavorChangesMachines,
                    seed: UInt64(bitPattern: Int64(seed))
                )
                model.persistActiveKitIfBound()
            } else {
                model.rollSelectedFlavor()
            }
            return [
                "flavor": model.selectedFlavor.rawValue,
                "kit": model.liveKit.name,
                "machines": model.liveKit.tracks.map { "\($0.role.code):\($0.machine.shortCode)" },
            ] as JSONObject
        },

        // 8. 12-Slot Snapshots & Continuous Morphing
        AgentCommand(
            name: "snapshots status",
            summary: "Inspect the 12 Snapshot Bank slots (S1..S12), active A/B endpoints, and Morph position.",
            example: "pulsrack snapshots status --json",
            readOnly: true
        ) { _, model in
            let slots: [JSONObject] = model.liveBank.slots.enumerated().map { idx, kit in
                ["slot": idx + 1, "occupied": kit != nil, "name": kit?.name ?? ""]
            }
            return [
                "bank": model.liveBank.name,
                "slotA": model.liveBank.slotA + 1,
                "slotB": model.liveBank.slotB + 1,
                "morphPercent": Int((model.morphPosition * 100).rounded()),
                "slots": slots,
            ] as JSONObject
        },

        AgentCommand(
            name: "snapshots store",
            summary: "Store the current live Kit into one of the 12 Snapshot slots (1..12) or recall it.",
            params: [
                .init(name: "slot", kind: .integer, required: true, help: "Snapshot slot 1..12"),
                .init(name: "recall", kind: .boolean, help: "if true, recalls the slot instead of storing into it"),
            ],
            example: "pulsrack snapshots store --slot 3 --json"
        ) { args, model in
            let slot = try args.int("slot", default: 1)
            guard (1...12).contains(slot) else { throw AgentError.usage("--slot must be 1..12") }
            if try args.bool("recall") == true {
                model.recallSnapshot(slot: slot - 1)
                return ["recalled": slot, "activeKit": model.liveKit.name] as JSONObject
            }
            model.captureSnapshot(slot: slot - 1)
            return ["stored": slot, "name": model.liveBank.slots[slot - 1]?.name ?? ""] as JSONObject
        },

        AgentCommand(
            name: "snapshots morph",
            summary: "Continuously morph unlocked parameters between Snapshot Slot A and Slot B (0..100%).",
            params: [
                .init(name: "slot-a", kind: .integer, help: "Snapshot A (1..12)"),
                .init(name: "slot-b", kind: .integer, help: "Snapshot B (1..12)"),
                .init(name: "percent", kind: .integer, required: true, help: "Morph position 0..100"),
            ],
            example: "pulsrack snapshots morph --slot-a 1 --slot-b 2 --percent 50 --json"
        ) { args, model in
            if let a = try args.optionalInt("slot-a") {
                guard (1...12).contains(a) else { throw AgentError.usage("--slot-a must be 1..12") }
                model.liveBank.slotA = a - 1
            }
            if let b = try args.optionalInt("slot-b") {
                guard (1...12).contains(b) else { throw AgentError.usage("--slot-b must be 1..12") }
                model.liveBank.slotB = b - 1
            }
            let pct = RytmParameter.clamp(try args.int("percent", default: 50), min: 0, max: 100)
            model.scrubMorph(to: Double(pct) / 100.0)
            return [
                "slotA": model.liveBank.slotA + 1,
                "slotB": model.liveBank.slotB + 1,
                "morphPercent": pct,
            ] as JSONObject
        },

        // 9. 64-Step Sequencer, Euclidean & Grooves
        AgentCommand(
            name: "pattern show",
            summary: "Show the active 12-track Pattern, BPM, active trig step indices, and Euclidean settings.",
            example: "pulsrack pattern show --json",
            readOnly: true
        ) { _, model in
            let tracks: [JSONObject] = model.livePattern.tracks.map { seq in
                let role = RytmTrackRole(rawValue: seq.trackNumber) ?? .bd
                let activeSteps = seq.steps.prefix(seq.length).filter(\.isEnabled).map { $0.stepIndex + 1 }
                return [
                    "track": seq.trackNumber,
                    "role": role.code,
                    "length": seq.length,
                    "locked": seq.isLocked,
                    "activeSteps": activeSteps,
                    "euclidean": "\(seq.euclideanPulses)/\(seq.euclideanSteps)+\(seq.euclideanOffset)",
                ]
            }
            return [
                "name": model.livePattern.name,
                "bpm": Int(model.livePattern.bpm),
                "tracks": tracks,
            ] as JSONObject
        },

        AgentCommand(
            name: "pattern steps",
            summary: "Program step trigs, velocity, note offset, microtiming, or Trig Condition (`TRC`) on a Track.",
            params: [
                .init(name: "track", kind: .integer, required: true, help: "Track 1..12"),
                .init(name: "steps", required: true, help: "comma-separated 1-based steps, e.g. \"1,5,9,13\""),
                .init(name: "clear-first", kind: .boolean, help: "clear existing trigs on the track before setting these steps"),
                .init(name: "enabled", kind: .boolean, help: "true (default) or false to turn off"),
                .init(name: "velocity", kind: .integer, help: "1..127"),
                .init(name: "note", kind: .integer, help: "note offset -24..24"),
                .init(name: "microtiming", kind: .integer, help: "-23..23"),
                .init(name: "condition", help: "TRC condition: 100%, 25%, 50%, 75%, 1:2, 2:2, 1:4, 2:4, 4:4, FILL, !FILL, PRE"),
            ],
            example: "pulsrack pattern steps --track 1 --steps \"1,5,9,13\" --clear-first true --velocity 118 --json"
        ) { args, model in
            let tNum = try args.int("track", default: 1)
            guard (1...12).contains(tNum) else { throw AgentError.usage("--track must be 1..12") }
            let tIdx = tNum - 1
            model.pushUndoSnapshot()
            if try args.bool("clear-first") == true {
                for i in 0..<64 { model.livePattern.tracks[tIdx].steps[i].isEnabled = false }
            }
            let enabled = try args.bool("enabled") ?? true
            let rawSteps = try args.required("steps").split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
            var touched: [Int] = []
            for token in rawSteps {
                guard let s = Int(token), (1...64).contains(s) else {
                    throw AgentError.usage("invalid step \"\(token)\": steps are 1..64")
                }
                let sIdx = s - 1
                model.livePattern.tracks[tIdx].steps[sIdx].isEnabled = enabled
                if let vel = try args.optionalInt("velocity") {
                    model.livePattern.tracks[tIdx].steps[sIdx].velocity = RytmParameter.clamp(vel, min: 1, max: 127)
                }
                if let note = try args.optionalInt("note") {
                    model.livePattern.tracks[tIdx].steps[sIdx].noteOffset = RytmParameter.clamp(note, min: -24, max: 24)
                }
                if let micro = try args.optionalInt("microtiming") {
                    model.livePattern.tracks[tIdx].steps[sIdx].microtiming = RytmParameter.clamp(micro, min: -23, max: 23)
                }
                if let condRaw = args.string("condition"), !condRaw.isEmpty {
                    guard let cond = TrigCondition.allCases.first(where: { $0.rawValue.caseInsensitiveCompare(condRaw) == .orderedSame }) else {
                        throw AgentError.usage("invalid --condition \"\(condRaw)\"")
                    }
                    model.livePattern.tracks[tIdx].steps[sIdx].condition = cond
                }
                touched.append(s)
            }
            model.selectedTrackNumber = tNum
            return ["track": tNum, "updatedSteps": touched, "activeCount": model.livePattern.tracks[tIdx].activeTrigCount] as JSONObject
        },

        AgentCommand(
            name: "pattern generate",
            summary: "Generate Euclidean rhythms on a Track, roll a full Genre Groove, set BPM, or apply Dilla Humanize.",
            params: [
                .init(name: "bpm", kind: .integer, help: "set Pattern BPM (60..220)"),
                .init(name: "groove", help: "techno, electro, breakbeat, idm, house, or boombap"),
                .init(name: "humanize", kind: .boolean, help: "apply Dilla Humanize microtiming & velocity feel"),
                .init(name: "track", kind: .integer, help: "Track 1..12 for Euclidean generation"),
                .init(name: "pulses", kind: .integer, help: "Euclidean pulses 0..64"),
                .init(name: "steps", kind: .integer, help: "Euclidean step length 1..64"),
                .init(name: "rotate", kind: .integer, help: "Euclidean step offset 0..63"),
            ],
            example: "pulsrack pattern generate --track 9 --pulses 5 --steps 16 --humanize true --json"
        ) { args, model in
            if let bpm = try args.optionalInt("bpm") {
                model.livePattern.bpm = Double(RytmParameter.clamp(bpm, min: 60, max: 220))
            }
            if let gRaw = args.string("groove"), !gRaw.isEmpty {
                let map: [String: GroovePreset] = [
                    "techno": .techno, "electro": .electro, "breakbeat": .breakbeat,
                    "idm": .idm, "house": .deepHouse, "deephouse": .deepHouse, "boombap": .boomBap, "dilla": .boomBap,
                ]
                guard let preset = map[gRaw.lowercased()] else {
                    throw AgentError.usage("unknown --groove \"\(gRaw)\". Use: techno, electro, breakbeat, idm, house, boombap")
                }
                model.selectedGroove = preset
                model.applySelectedGroove()
            }
            if let pulses = try args.optionalInt("pulses") {
                let tNum = try args.optionalInt("track") ?? model.selectedTrackNumber
                guard (1...12).contains(tNum) else { throw AgentError.usage("--track must be 1..12") }
                model.selectedTrackNumber = tNum
                let tIdx = tNum - 1
                model.livePattern.tracks[tIdx].euclideanPulses = RytmParameter.clamp(pulses, min: 0, max: 64)
                if let st = try args.optionalInt("steps") {
                    model.livePattern.tracks[tIdx].euclideanSteps = RytmParameter.clamp(st, min: 1, max: 64)
                }
                if let rot = try args.optionalInt("rotate") {
                    model.livePattern.tracks[tIdx].euclideanOffset = RytmParameter.clamp(rot, min: 0, max: 63)
                }
                model.applyEuclideanToSelectedTrack()
            }
            if try args.bool("humanize") == true {
                model.humanizePattern()
            }
            return [
                "bpm": Int(model.livePattern.bpm),
                "status": model.statusMessage,
            ] as JSONObject
        },

        // 10. Scenes, Performances & Commit
        AgentCommand(
            name: "macros update",
            summary: "Randomize unlocked Scenes/Performances, activate a Scene, sweep Performance depth, lock pads, or Commit to Kit.",
            params: [
                .init(name: "roll-scenes", kind: .boolean, help: "randomize unlocked Scene pads (S1..S12)"),
                .init(name: "roll-perf", kind: .boolean, help: "randomize unlocked Performance pads (P1..P12)"),
                .init(name: "scene", kind: .integer, help: "activate Scene 1..12 (or 0 to clear active Scene)"),
                .init(name: "perf", kind: .integer, help: "Performance pad 1..12 to update"),
                .init(name: "depth", kind: .integer, help: "Performance macro depth 0..127"),
                .init(name: "lock", kind: .boolean, help: "lock/unlock the specified Scene or Performance pad"),
                .init(name: "commit", kind: .boolean, help: "bake active Performance macro offsets into the base Kit"),
            ],
            example: "pulsrack macros update --roll-perf true --perf 1 --depth 96 --commit true --json"
        ) { args, model in
            if try args.bool("roll-scenes") == true { model.randomizeScenes() }
            if try args.bool("roll-perf") == true { model.randomizePerformances() }
            if let s = try args.optionalInt("scene") {
                guard (0...12).contains(s) else { throw AgentError.usage("--scene must be 0..12") }
                model.liveKit.activeSceneIndex = s == 0 ? nil : (s - 1)
                if s > 0, let lock = try args.bool("lock") {
                    model.liveKit.scenes[s - 1].isLocked = lock
                }
            }
            if let p = try args.optionalInt("perf") {
                guard (1...12).contains(p) else { throw AgentError.usage("--perf must be 1..12") }
                model.selectedPerfPadIndex = p - 1
                if let d = try args.optionalInt("depth") {
                    model.liveKit.performances[p - 1].depth = RytmParameter.clamp(d, min: 0, max: 127)
                }
                if let lock = try args.bool("lock") {
                    model.liveKit.performances[p - 1].isLocked = lock
                }
            }
            if try args.bool("commit") == true {
                model.commitPerformancesToKit()
            }
            return [
                "activeScene": model.liveKit.activeSceneIndex.map { $0 + 1 } as Any,
                "status": model.statusMessage,
            ] as JSONObject
        },

        // 11. MIDI Ports, Triggers & SysEx Sync
        AgentCommand(
            name: "midi status",
            summary: "List available CoreMIDI inputs/outputs, active Rytm MIDI channels, and hardware model.",
            example: "pulsrack midi status --json",
            readOnly: true
        ) { _, model in
            [
                "hardwareModel": model.midiProfile.hardwareModel.rawValue,
                "useNRPN": model.midiProfile.useNRPN,
                "selectedOutputID": model.midiProfile.selectedOutputID as Any,
                "selectedInputID": model.midiProfile.selectedInputID as Any,
                "outputs": model.midiOutputs.map { ["id": Int($0.id), "name": $0.name, "overbridge": $0.isOverbridgePort] },
                "inputs": model.midiInputs.map { ["id": Int($0.id), "name": $0.name] },
                "readOnly": model.midiReadOnly,
                "searching": model.isDiscovering,
                "devices": (model.discoveredDevices ?? []).map { d in
                    [
                        "port": d.portName,
                        "kind": d.kind.rawValue,
                        "confirmed": d.isConfirmed,
                        "name": d.name ?? "",
                        "os": d.osVersion ?? "",
                        "dumps": FirmwareSupport.of(d.kind, version: d.osVersion).text,
                    ] as JSONObject
                },
                "searched": model.discoveredDevices != nil,
            ] as JSONObject
        },

        AgentCommand(
            name: "midi discover",
            summary: "Ask the Elektron ports for model and OS version (read requests only). Read the result with `midi status`.",
            example: "pulsrack midi discover --json",
            readOnly: true
        ) { _, model in
            model.discoverDevices()
            return ["started": true, "next": "pulsrack midi status --json"] as JSONObject
        },

        AgentCommand(
            name: "midi sync",
            summary: "Trigger pads, export .syx files, select CoreMIDI ports, or push/pull live 0x80 workbuffer SysEx.",
            params: [
                .init(name: "out-port", help: "substring of CoreMIDI output port name to connect"),
                .init(name: "trigger-track", kind: .integer, help: "audition Track pad 1..12 over MIDI"),
                .init(name: "export-syx", help: "path to write the active Kit as an Analog Rytm .syx file"),
                .init(name: "push", kind: .boolean, help: "transmit active Kit to Rytm 0x80 workbuffer (requires --yes)"),
                .init(name: "pull", kind: .boolean, help: "request live Kit dump from Rytm workbuffer"),
            ],
            example: "pulsrack midi sync --export-syx /tmp/warehouse.syx --yes --json",
            destructive: true
        ) { args, model in
            if let outQuery = args.string("out-port"), !outQuery.isEmpty {
                guard let match = model.midiOutputs.first(where: { $0.name.localizedStandardContains(outQuery) }) else {
                    throw AgentError.notFound("no MIDI output matching \"\(outQuery)\". Run `pulsrack midi status --json`")
                }
                model.midiProfile.selectedOutputID = match.id
            }
            let writes = try args.optionalInt("trigger-track") != nil || (args.bool("push") == true && args.confirmed)
            if writes && model.midiReadOnly {
                throw AgentError.usage("Pulsrack is in read-only mode (\"Nur Lesen\"). Only the user can turn it off, in the app. Nothing was sent.")
            }
            if let trig = try args.optionalInt("trigger-track") {
                guard (1...12).contains(trig) else { throw AgentError.usage("--trigger-track must be 1..12") }
                model.triggerTrackPad(trig)
            }
            if let syxPath = args.string("export-syx"), !syxPath.isEmpty {
                let expanded = (syxPath as NSString).expandingTildeInPath
                guard args.confirmed else {
                    return ["exported": false, "wouldWrite": expanded, "hint": "add --yes to write .syx file"] as JSONObject
                }
                guard let data = model.liveKitSysEx() else {
                    throw AgentError.notFound("no device Kit to build on. Run with --pull or import a hardware .syx first")
                }
                try data.write(to: URL(fileURLWithPath: expanded))
                return ["exported": true, "path": expanded, "bytes": data.count] as JSONObject
            }
            if try args.bool("push") == true {
                guard args.confirmed else {
                    return ["pushed": false, "wouldPushKit": model.liveKit.name, "hint": "add --yes to push SysEx to hardware"] as JSONObject
                }
                model.pushKitToRytmWorkbuffer()
                return ["started": true, "status": model.statusMessage] as JSONObject
            }
            if try args.bool("pull") == true {
                model.requestKitFromRytmWorkbuffer()
                return ["requested": true, "status": model.statusMessage] as JSONObject
            }
            return ["status": model.statusMessage] as JSONObject
        },

        AgentCommand(
            name: "transport status",
            summary: "Show tempo, whether Pulsrack is the clock master, whether it started the sequencers, and read-only mode.",
            example: "pulsrack transport status --json",
            readOnly: true
        ) { _, model in
            [
                "bpm": model.livePattern.bpm,
                "clockMaster": model.clockMaster,
                "clockRunning": model.transportState.isClockRunning,
                "playing": model.transportState.isPlaying,
                "pattern": model.patternSlot.map(ProjectSlotItem.slotCode(for:)) ?? "",
                "otherClockHeard": model.otherClockHeard,
                "readOnly": model.midiReadOnly,
                "status": model.statusMessage,
            ] as JSONObject
        },

        AgentCommand(
            name: "transport set",
            summary: "Set the tempo, start, stop or continue the sequencers, or ask both devices for a pattern (A01..H16). Sends to hardware.",
            params: [
                .init(name: "bpm", kind: .integer, help: "tempo 30..300"),
                .init(name: "action", help: "play, stop or continue"),
                .init(name: "pattern", help: "slot A01..H16 to select by program change"),
            ],
            example: "pulsrack transport set --action play --json",
            destructive: true
        ) { args, model in
            let action = args.string("action")?.lowercased()
            let code = args.string("pattern")?.uppercased()
            if let action, !["play", "stop", "continue"].contains(action) {
                throw AgentError.usage("--action must be play, stop or continue")
            }
            let slot = code.flatMap(ProjectSlotItem.index(forCode:))
            if let code, slot.map(ProjectSlotItem.slotCode(for:)) != code {
                throw AgentError.usage("--pattern must be A01..H16, not \"\(code)\"")
            }
            let bpm = try args.optionalInt("bpm")
            if let bpm, !(30...300).contains(bpm) { throw AgentError.usage("--bpm must be 30..300") }
            if (action != nil || slot != nil) && model.midiReadOnly {
                throw AgentError.usage("Pulsrack is in read-only mode (\"Nur Lesen\"). Only the user can turn it off, in the app. Nothing was sent.")
            }
            if let bpm { model.setTempo(Double(bpm)) }
            if let slot { model.selectPattern(slot) }
            switch action {
            case "play": model.startSequencers()
            case "stop": model.stopSequencers()
            case "continue": model.resumeSequencers()
            default: break
            }
            return ["status": model.statusMessage, "next": "pulsrack transport status --json"] as JSONObject
        },

        // 12. Analog Four MKII Synth & Arpeggiator Tools
        AgentCommand(
            name: "a4 show",
            summary: "Show the live Analog Four Kit, 4 Synth + FX + CV voices, polyphony, and Musical Key/Scale.",
            example: "pulsrack a4 show --json",
            readOnly: true
        ) { _, model in
            [
                "rigMode": model.rigMode.rawValue,
                "kit": model.liveA4Kit.name,
                "polyphony": model.liveA4Kit.polyphonyAllocation,
                "key": "\(model.musicalRoot.label) \(model.musicalScale.rawValue)",
                "tracks": model.liveA4Kit.tracks.map { v in
                    [
                        "track": v.trackNumber,
                        "name": v.name,
                        "role": v.roleLabel,
                        "level": v.level,
                        "muted": v.isMuted,
                        "locked": v.isLocked,
                    ] as JSONObject
                },
            ] as JSONObject
        },

        AgentCommand(
            name: "a4 flavor",
            summary: "Roll an Analog Four sound & scale sequence Flavor (Acid 303, Dub Chords, Sub Bass, Berlin Lead, Warm Pad, FM Pluck).",
            params: [
                .init(name: "flavor", help: "Acid 303, Dub Chords, Sub Bass, Berlin Lead, Warm Pad, or FM Pluck"),
                .init(name: "root", help: "C, C#, D, D#, E, F, F#, G, G#, A, A#, B"),
                .init(name: "scale", help: "Minor, Phrygian, Dorian, Major, Min Pent, Chromatic"),
                .init(name: "rig", help: "RYTM, A4, or DUAL RIG"),
            ],
            example: "pulsrack a4 flavor --flavor \"Dub Chords\" --root F --scale Minor --json"
        ) { args, model in
            if let r = args.string("root"), let root = MusicalRoot.allCases.first(where: { $0.label.caseInsensitiveCompare(r) == .orderedSame }) {
                model.musicalRoot = root
            }
            if let sc = args.string("scale"), let scale = MusicalScale.allCases.first(where: { $0.rawValue.localizedStandardContains(sc) }) {
                model.musicalScale = scale
            }
            if let rm = args.string("rig"), let rig = RigMode.allCases.first(where: { $0.rawValue.localizedStandardContains(rm) }) {
                model.rigMode = rig
            }
            var chosen: A4Flavor?
            if let f = args.string("flavor"), !f.isEmpty {
                guard let match = A4Flavor.allCases.first(where: { $0.rawValue.localizedStandardContains(f) }) else {
                    throw AgentError.usage("unknown A4 flavor \"\(f)\"")
                }
                chosen = match
            }
            model.rollA4Flavor(chosen)
            return [
                "a4Kit": model.liveA4Kit.name,
                "flavor": model.selectedA4Flavor.rawValue,
                "key": "\(model.musicalRoot.label) \(model.musicalScale.rawValue)",
            ] as JSONObject
        },

        // 13. Cross-Project Librarian (Project A <-> Project B)
        AgentCommand(
            name: "projects status",
            summary: "Inspect Project A and Project B slots (A01..H16), Kits, and Sound Pool counts.",
            example: "pulsrack projects status --json",
            readOnly: true
        ) { _, model in
            [
                "projectA": [
                    "name": model.projectA.name,
                    "populatedSlots": model.projectA.populatedSlotCount,
                    "rytmKits": model.projectA.rytmKits.count,
                    "a4Kits": model.projectA.a4Kits.count,
                    "soundPool": model.projectA.soundPool.count,
                ],
                "projectB": [
                    "name": model.projectB.name,
                    "populatedSlots": model.projectB.populatedSlotCount,
                    "rytmKits": model.projectB.rytmKits.count,
                    "a4Kits": model.projectB.a4Kits.count,
                ],
            ] as JSONObject
        },

        AgentCommand(
            name: "projects transfer",
            summary: "Copy or move a Pattern Slot (A01..H16) WITH its linked Rytm & Analog Four Kits between Project A and Project B, or export/import .syx/.pulsrackproj.",
            params: [
                .init(name: "direction", help: "AtoB or BtoA (default AtoB)"),
                .init(name: "from-slot", help: "source slot code like A01..H16"),
                .init(name: "to-slot", help: "target slot code like A01..H16"),
                .init(name: "move", kind: .boolean, help: "if true, clears the source slot after transfer"),
                .init(name: "export-path", help: "export Project A to .pulsrackproj or .syx path"),
                .init(name: "import-path", help: "import .pulsrackproj or .syx into Project B"),
            ],
            example: "pulsrack projects transfer --direction AtoB --from-slot A01 --to-slot B01 --json"
        ) { args, model in
            if let exp = args.string("export-path"), !exp.isEmpty {
                let path = (exp as NSString).expandingTildeInPath
                let data = path.lowercased().hasSuffix(".syx")
                    ? try ProjectOrganizer.exportProjectSysExBundle(model.projectA)
                    : try ProjectOrganizer.exportProjectJSON(model.projectA)
                try data.write(to: URL(fileURLWithPath: path))
                return ["exported": path, "bytes": data.count] as JSONObject
            }
            if let imp = args.string("import-path"), !imp.isEmpty {
                let url = URL(fileURLWithPath: (imp as NSString).expandingTildeInPath)
                let data = try Data(contentsOf: url)
                model.projectB = url.pathExtension.lowercased() == "syx"
                    ? ProjectOrganizer.importSysExBundle(data, fallbackName: url.deletingPathExtension().lastPathComponent)
                    : try ProjectOrganizer.importProjectJSON(data)
                return ["importedIntoB": model.projectB.name, "slots": model.projectB.populatedSlotCount] as JSONObject
            }
            if let fs = args.string("from-slot"), let idx = ProjectSlotItem.index(forCode: fs) {
                if (args.string("direction") ?? "AtoB").lowercased() == "btoa" { model.selectedSlotB = idx } else { model.selectedSlotA = idx }
            }
            if let ts = args.string("to-slot"), let idx = ProjectSlotItem.index(forCode: ts) {
                if (args.string("direction") ?? "AtoB").lowercased() == "btoa" { model.selectedSlotA = idx } else { model.selectedSlotB = idx }
            }
            let move = try args.bool("move") ?? false
            if (args.string("direction") ?? "AtoB").lowercased() == "btoa" {
                model.transferProjectSlotBtoA(move: move)
            } else {
                model.transferProjectSlotAtoB(move: move)
            }
            return [
                "status": model.statusMessage,
                "projectASlots": model.projectA.populatedSlotCount,
                "projectBSlots": model.projectB.populatedSlotCount,
            ] as JSONObject
        },

        // 14. Undo / Redo
        AgentCommand(
            name: "undo",
            summary: "Undo (or --redo) the most recent Kit or Pattern edit in Pulsrack.",
            params: [
                .init(name: "redo", kind: .boolean, help: "if true, performs Redo instead of Undo"),
            ],
            example: "pulsrack undo --json"
        ) { args, model in
            if try args.bool("redo") == true {
                model.redo()
            } else {
                model.undo()
            }
            return ["status": model.statusMessage, "canUndo": model.canUndo, "canRedo": model.canRedo] as JSONObject
        },
    ]

    // MARK: - Lookup Helpers

    private static func findKitDoc(_ prefix: String, in model: AppModel) throws -> KitDocument {
        let docs = try model.container.mainContext.fetch(FetchDescriptor<KitDocument>())
        let matches = docs.filter { $0.agentID.hasPrefix(prefix.lowercased()) }
        guard let doc = matches.first else {
            throw AgentError.notFound("no Kit with id \(prefix). Run `pulsrack kits list --json`")
        }
        guard matches.count == 1 else {
            throw AgentError.usage("\(matches.count) Kits start with \(prefix). Give more characters")
        }
        return doc
    }

    private static func resolveMachine(_ raw: String) throws -> RytmMachine {
        if let id = Int(raw), let m = RytmMachine(rawValue: id) { return m }
        if let m = RytmMachine.allCases.first(where: {
            $0.name.caseInsensitiveCompare(raw) == .orderedSame || $0.shortCode.caseInsensitiveCompare(raw) == .orderedSame
        }) {
            return m
        }
        throw AgentError.notFound("unknown machine \"\(raw)\". Run `pulsrack machines list --json`")
    }

    private static func resolvePageKind(_ raw: String) throws -> RytmPageKind {
        let key = raw.lowercased()
        let map: [String: RytmPageKind] = [
            "trig": .trig, "trg": .trig,
            "synth": .synth, "src": .synth, "syn": .synth,
            "sample": .sample, "smp": .sample,
            "filter": .filter, "flt": .filter, "fltr": .filter,
            "amp": .amp,
            "lfo": .lfo,
            "delay": .delay, "del": .delay,
            "reverb": .reverb, "rev": .reverb,
            "distortion": .distortion, "dist": .distortion, "dst": .distortion,
            "compressor": .compressor, "comp": .compressor, "cmp": .compressor,
            "fxlfo": .fxLFO, "fxl": .fxLFO,
        ]
        guard let kind = map[key] else {
            throw AgentError.usage("unknown page \"\(raw)\". Valid: trig, synth, sample, filter, amp, lfo, delay, reverb, distortion, compressor, fxLFO")
        }
        return kind
    }

    private static func kitJSON(_ kit: RytmKit) -> JSONObject {
        [
            "name": kit.name,
            "locked": kit.isLocked,
            "activeScene": kit.activeSceneIndex.map { $0 + 1 } as Any,
            "tracks": kit.tracks.map { t in
                [
                    "track": t.trackNumber,
                    "role": t.role.code,
                    "machine": t.machine.name,
                    "shortCode": t.machine.shortCode,
                    "level": t.level,
                    "muted": t.isMuted,
                    "locked": t.isLocked,
                ] as JSONObject
            },
        ]
    }

    private static func trackDetailJSON(_ t: RytmTrack) -> JSONObject {
        func pageDict(_ p: RytmPage) -> JSONObject {
            var d: JSONObject = ["locked": p.isLocked]
            for pr in p.parameters {
                d[pr.shortName] = pr.value
            }
            return d
        }
        return [
            "track": t.trackNumber,
            "role": t.role.code,
            "title": t.role.title,
            "machine": t.machine.name,
            "machineID": t.machineID,
            "level": t.level,
            "muted": t.isMuted,
            "locked": t.isLocked,
            "synth": pageDict(t.sound.synthPage),
            "sample": pageDict(t.sound.samplePage),
            "filter": pageDict(t.sound.filterPage),
            "amp": pageDict(t.sound.ampPage),
            "lfo": pageDict(t.sound.lfoPage),
            "trig": pageDict(t.sound.trigPage),
            "retrigRate": t.retrig.rateLabel,
        ]
    }
}

private func setJSON(_ model: AppModel) -> JSONObject {
    let entries = model.activeSetlist?.entries ?? []
    return [
        "title": model.activeSetlist?.title ?? "",
        "entries": entries.map { entry in
            ["title": entry.title, "note": entry.note, "bpm": Int(entry.pattern.bpm.rounded()), "kit": entry.kit.name,
             "tracks": LiveArc.playing(entry.pattern).sorted(), "bars": entry.bars ?? 0,
             "fourVoices": entry.a4Pattern.map { LiveShow.playingVoices($0).sorted() } ?? []] as JSONObject
        },
        "review": model.setReview,
    ]
}

extension KitDocument {
    var agentID: String { uuid.uuidString.lowercased().replacingOccurrences(of: "-", with: "") }

    func agentJSON(selectedID: PersistentIdentifier?) -> JSONObject {
        [
            "id": String(agentID.prefix(8)),
            "title": title,
            "machines": summary,
            "active": id == selectedID,
            "updatedAt": JSON.date(updatedAt),
        ]
    }
}
