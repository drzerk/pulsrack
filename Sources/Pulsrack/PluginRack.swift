import AppKit
@preconcurrency import AudioToolbox
@preconcurrency import AVFoundation
@preconcurrency import CoreAudioKit
import Observation
import PulsrackKit

struct PluginRef: Codable, Equatable {
    var type: UInt32
    var subtype: UInt32
    var manufacturer: UInt32
    var name: String
    var state: Data?

    var description: AudioComponentDescription {
        AudioComponentDescription(componentType: type, componentSubType: subtype, componentManufacturer: manufacturer,
                                  componentFlags: 0, componentFlagsMask: 0)
    }
}

/// What one drum track carries on the Mac.
struct RackChannel: Codable, Equatable {
    var instrument: PluginRef?
    var effects: [PluginRef?] = [nil, nil]
    /// The name of the audio input that feeds the channel.
    var input: String?
    var gain: Float = 1
    var isMuted = false
    var clip: MIDIClip?
    var playsOnRytm = false
}

/// Slot 0 is the instrument, 1 and 2 are the effects.
struct RackSlot: Hashable {
    var channel: Int
    var slot: Int
}

/// Audio Units on every drum track: instruments play MIDI, effects process what comes in.
@MainActor
@Observable
final class PluginRack {
    private(set) var channels = Array(repeating: RackChannel(), count: 12)
    private(set) var isRunning = false
    private(set) var isPlaying = false
    var message = ""

    @ObservationIgnored private var engine = AVAudioEngine()
    @ObservationIgnored private var units: [RackSlot: AVAudioUnit] = [:]
    @ObservationIgnored private var posts: [Int: AVAudioMixerNode] = [:]
    @ObservationIgnored private var attached: [AVAudioNode] = []
    @ObservationIgnored private let player = ClipPlayer()
    @ObservationIgnored private var editors: [RackSlot: NSWindow] = [:]
    @ObservationIgnored private var inputRate = 48_000.0
    @ObservationIgnored private var rings: [Int: AudioRing] = [:]

    private var fileURL: URL { Store.url.deletingPathExtension().appendingPathExtension("rack.json") }

    init() {
        if let data = try? Data(contentsOf: fileURL), let saved = try? JSONDecoder().decode([RackChannel].self, from: data), saved.count == 12 {
            channels = saved
        }
    }

    /// Installed Audio Units, instruments or effects, sorted by maker and name.
    static func components(instruments: Bool) -> [AVAudioUnitComponent] {
        let types = instruments ? [kAudioUnitType_MusicDevice] : [kAudioUnitType_Effect, kAudioUnitType_MusicEffect]
        return types.flatMap { type in
            AVAudioUnitComponentManager.shared().components(matching: AudioComponentDescription(
                componentType: type, componentSubType: 0, componentManufacturer: 0, componentFlags: 0, componentFlagsMask: 0))
        }
        .sorted { ($0.manufacturerName, $0.name) < ($1.manufacturerName, $1.name) }
    }

    func change(_ channel: Int, _ edit: (inout RackChannel) -> Void) {
        guard channels.indices.contains(channel) else { return }
        let before = channels[channel]
        edit(&channels[channel])
        posts[channel]?.outputVolume = channels[channel].isMuted ? 0 : channels[channel].gain
        if before.input != channels[channel].input && isRunning { rebuild() }
        if isPlaying && (before.clip != channels[channel].clip || before.playsOnRytm != channels[channel].playsOnRytm) { stopPlaying() }
        save()
    }

    // MARK: Plugins

    private func ref(_ slot: RackSlot) -> PluginRef? {
        slot.slot == 0 ? channels[slot.channel].instrument : channels[slot.channel].effects[slot.slot - 1]
    }

    private func store(_ ref: PluginRef?, in slot: RackSlot) {
        if slot.slot == 0 { channels[slot.channel].instrument = ref } else { channels[slot.channel].effects[slot.slot - 1] = ref }
    }

    /// Puts a plugin into a slot, or empties it. Returns false if it cannot run here.
    @discardableResult
    func setPlugin(_ component: AVAudioUnitComponent?, in slot: RackSlot) async -> Bool {
        editors.removeValue(forKey: slot)?.close()
        let wasRunning = isRunning
        pause()
        units[slot] = nil
        store(nil, in: slot)
        var worked = true
        if let component {
            let description = component.audioComponentDescription
            let ref = PluginRef(type: description.componentType, subtype: description.componentSubType,
                                manufacturer: description.componentManufacturer, name: component.name)
            if let unit = await load(ref) {
                units[slot] = unit
                store(ref, in: slot)
                message = "\(component.name) auf Spur \(slot.channel + 1)"
            } else {
                worked = false
            }
        }
        save()
        if wasRunning { await start(inputRate: inputRate) }
        return worked
    }

    private func load(_ ref: PluginRef) async -> AVAudioUnit? {
        do {
            // In its own process, so a crashing plugin does not take Pulsrack with it.
            let unit = try await AVAudioUnit.instantiate(with: ref.description, options: .loadOutOfProcess)
            if let state = ref.state,
               let plist = try? PropertyListSerialization.propertyList(from: state, format: nil) as? [String: Any] {
                unit.auAudioUnit.fullState = plist
            }
            if let format = AVAudioFormat(standardFormatWithSampleRate: inputRate, channels: 2) {
                if unit.auAudioUnit.outputBusses.count > 0 { try unit.auAudioUnit.outputBusses[0].setFormat(format) }
                if ref.type != kAudioUnitType_MusicDevice, unit.auAudioUnit.inputBusses.count > 0 {
                    try unit.auAudioUnit.inputBusses[0].setFormat(format)
                }
            }
            return unit
        } catch {
            message = "\(ref.name) läuft hier nicht: \(error.localizedDescription)"
            return nil
        }
    }

    func isLoaded(_ slot: RackSlot) -> Bool { units[slot] != nil }

    /// Opens the plugin's own window.
    func openEditor(_ slot: RackSlot) async {
        if units[slot] == nil, let saved = ref(slot) { units[slot] = await load(saved) }
        guard let unit = units[slot] else { return }
        if let window = editors[slot] {
            window.makeKeyAndOrderFront(nil)
            return
        }
        let controller: NSViewController = await withCheckedContinuation { continuation in
            unit.auAudioUnit.requestViewController { controller in
                nonisolated(unsafe) let received = controller
                let finish: @MainActor () -> Void = {
                    if let received {
                        continuation.resume(returning: received)
                    } else {
                        let generic = AUGenericViewController()
                        generic.auAudioUnit = unit.auAudioUnit
                        continuation.resume(returning: generic)
                    }
                }
                if Thread.isMainThread {
                    MainActor.assumeIsolated(finish)
                } else {
                    DispatchQueue.main.async { MainActor.assumeIsolated(finish) }
                }
            }
        }
        let window = NSWindow(contentViewController: controller)
        window.title = "T\(slot.channel + 1) · \(ref(slot)?.name ?? "Plugin")"
        window.styleMask = [.titled, .closable, .resizable]
        window.isReleasedWhenClosed = false
        editors[slot] = window
        window.center()
        window.makeKeyAndOrderFront(nil)
    }

    // MARK: Engine

    /// Loads what is saved but not yet running, wires the channels and starts the audio.
    func start(inputRate: Double) async {
        self.inputRate = inputRate
        for channel in 0..<12 {
            for slot in 0...2 {
                let place = RackSlot(channel: channel, slot: slot)
                if units[place] == nil, let saved = ref(place) { units[place] = await load(saved) }
            }
        }
        rebuild()
    }

    private func pause() {
        stopPlaying()
        guard isRunning else { return }
        engine.stop()
        isRunning = false
    }

    private func rebuild() {
        pause()
        for node in attached { engine.detach(node) }
        attached = []
        posts = [:]
        rings = [:]
        guard let format = AVAudioFormat(standardFormatWithSampleRate: outputRate, channels: 2) else { return }
        func attach(_ node: AVAudioNode) {
            engine.attach(node)
            attached.append(node)
        }
        for (index, channel) in channels.enumerated() {
            let instrument = units[RackSlot(channel: index, slot: 0)]
            let ring = channel.input == nil ? nil : AudioRing()
            let source = ring?.node(sampleRate: inputRate)
            guard instrument != nil || source != nil else { continue }
            let pre = AVAudioMixerNode(), post = AVAudioMixerNode()
            attach(pre)
            attach(post)
            var bus = 0
            if let instrument {
                attach(instrument)
                engine.connect(instrument, to: pre, fromBus: 0, toBus: bus, format: format)
                bus += 1
            }
            if let source, let ring {
                attach(source)
                engine.connect(source, to: pre, fromBus: 0, toBus: bus, format: source.outputFormat(forBus: 0))
                rings[index] = ring
            }
            var last: AVAudioNode = pre
            for slot in 1...2 {
                guard let effect = units[RackSlot(channel: index, slot: slot)] else { continue }
                attach(effect)
                engine.connect(last, to: effect, format: format)
                last = effect
            }
            engine.connect(last, to: post, format: format)
            engine.connect(post, to: engine.mainMixerNode, format: format)
            post.outputVolume = channel.isMuted ? 0 : channel.gain
            posts[index] = post
        }
        guard !posts.isEmpty else {
            message = "Gib mindestens einer Spur ein Instrument oder einen Audio-Eingang."
            return
        }
        do {
            try engine.start()
            isRunning = true
            message = "Rack läuft: \(posts.count) Spuren bei \(Int(outputRate)) Hz"
        } catch {
            message = "Audio-Ausgabe startet nicht: \(error.localizedDescription)"
        }
    }

    private var outputRate: Double {
        let rate = engine.outputNode.outputFormat(forBus: 0).sampleRate
        return rate > 0 ? rate : 48_000
    }

    /// Routes input buffers to the channels that listen to them. Safe to call from the input's queue.
    func feed() -> @Sendable (AVAudioPCMBuffer, [RecordLane]) -> Void {
        let targets = rings.map { (name: channels[$0.key].input ?? "", ring: $0.value) }
        return Self.router(targets)
    }

    private nonisolated static func router(_ targets: [(name: String, ring: AudioRing)]) -> @Sendable (AVAudioPCMBuffer, [RecordLane]) -> Void {
        { buffer, lanes in
            for target in targets {
                if let lane = lanes.first(where: { $0.name == target.name }) { target.ring.write(buffer, channels: lane.channels) }
            }
        }
    }

    func stop() {
        pause()
        message = "Rack gestoppt"
        save()
    }

    var needsInput: Bool { channels.contains { $0.input != nil } }

    // MARK: Playing

    /// Loops every track's clip, or what the Pattern track plays where a track has an instrument but no clip.
    func play(pattern: RytmPattern, midi: RytmMIDIProfile) {
        guard isRunning else { return }
        let voices: [ClipPlayer.Voice] = channels.enumerated().compactMap { index, channel in
            let instrument = units[RackSlot(channel: index, slot: 0)] as? AVAudioUnitMIDIInstrument
            guard instrument != nil || channel.playsOnRytm else { return nil }
            let clip = channel.clip ?? MIDIImport.clip(of: pattern.tracks[index])
            guard !clip.notes.isEmpty, !channel.isMuted else { return nil }
            return ClipPlayer.Voice(instrument: instrument, clip: clip,
                                    rytmChannel: channel.playsOnRytm ? midi.channel(forTrack: index + 1) : nil)
        }
        guard !voices.isEmpty else {
            message = "Nichts zu spielen: Eine Spur braucht Noten und ein Instrument, oder „Auf dem Rytm spielen“."
            return
        }
        player.start(voices, bpm: pattern.bpm, destination: midi.selectedOutputID)
        isPlaying = true
    }

    func stopPlaying() {
        guard isPlaying else { return }
        player.stop()
        isPlaying = false
    }

    /// Notes arriving from the Rytm play the instrument on the same track.
    func liveNotes(baseChannel: Int) -> @Sendable (TimeInterval, [UInt8]) -> Void {
        var instruments: [Int: AVAudioUnitMIDIInstrument] = [:]
        for index in 0..<12 { instruments[baseChannel + index] = units[RackSlot(channel: index, slot: 0)] as? AVAudioUnitMIDIInstrument }
        return Self.player(NoteTargets(instruments: instruments))
    }

    private nonisolated static func player(_ targets: NoteTargets) -> @Sendable (TimeInterval, [UInt8]) -> Void {
        { _, bytes in
            guard bytes.count == 3, let instrument = targets.instruments[Int(bytes[0] & 0x0F)] else { return }
            switch bytes[0] & 0xF0 {
            case 0x90 where bytes[2] > 0: instrument.startNote(bytes[1], withVelocity: bytes[2], onChannel: 0)
            case 0x90, 0x80: instrument.stopNote(bytes[1], onChannel: 0)
            default: break
            }
        }
    }

    // MARK: Saving

    func save() {
        for (slot, unit) in units {
            guard var saved = ref(slot), let state = unit.auAudioUnit.fullState else { continue }
            saved.state = try? PropertyListSerialization.data(fromPropertyList: state, format: .binary, options: 0)
            store(saved, in: slot)
        }
        do { try JSONEncoder().encode(channels).write(to: fileURL, options: .atomic) } catch {
            message = "Rack konnte nicht gespeichert werden: \(error.localizedDescription)"
        }
    }

    // MARK: Test

    /// Renders offline instead of to the speakers, so the self-test can listen. Returns the loudest sample.
    func renderPeak(channel: Int, note: UInt8) async -> Float {
        pause()
        engine = AVAudioEngine()
        attached = []
        guard let format = AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 2) else { return 0 }
        do { try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 4096) } catch { return 0 }
        await start(inputRate: 48_000)
        defer {
            pause()
            for node in attached { engine.detach(node) }
            attached = []
            engine = AVAudioEngine()
        }
        guard isRunning, let instrument = units[RackSlot(channel: channel, slot: 0)] as? AVAudioUnitMIDIInstrument,
              let buffer = AVAudioPCMBuffer(pcmFormat: engine.manualRenderingFormat, frameCapacity: 4096) else { return 0 }
        instrument.startNote(note, withVelocity: 120, onChannel: 0)
        var peak: Float = 0
        for _ in 0..<12 {
            guard (try? engine.renderOffline(4096, to: buffer)) == .success, let data = buffer.floatChannelData else { break }
            for frame in 0..<Int(buffer.frameLength) { peak = max(peak, abs(data[0][frame])) }
        }
        instrument.stopNote(note, onChannel: 0)
        return peak
    }
}

/// The instruments a MIDI thread may play. Starting and stopping notes is safe from any thread.
private nonisolated struct NoteTargets: @unchecked Sendable {
    // Reason for @unchecked Sendable: the map is built once and only read afterwards.
    var instruments: [Int: AVAudioUnitMIDIInstrument]
}
