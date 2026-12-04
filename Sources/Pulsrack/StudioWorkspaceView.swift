import AVFoundation
import SwiftUI
import UniformTypeIdentifiers
import PulsrackKit

extension AppModel {
    func startRack() {
        Task {
            if rack.needsInput {
                if recorder.deviceID == nil { recorder.refresh() }
                guard await recorder.startMonitoring() else { statusMessage = recorder.message; return }
            }
            await rack.start(inputRate: recorder.inputRate ?? 48_000)
            recorder.isNeededByRack = rack.isRunning && rack.needsInput
            recorder.setFeed(rack.isRunning ? rack.feed() : nil)
            if rack.isRunning {
                await RytmMIDIService.shared.connectInput(uniqueID: midiProfile.selectedInputID)
                await RytmMIDIService.shared.listen("rack", rack.liveNotes(baseChannel: Int(midiProfile.trackBaseChannel)))
            }
            statusMessage = rack.message
        }
    }

    func stopRack() {
        recorder.setFeed(nil)
        rack.stop()
        recorder.isNeededByRack = false
        if sidebar != .record && sidebar != .mixer { recorder.stopMonitoring() }
        Task { await RytmMIDIService.shared.listen("rack", nil) }
        statusMessage = rack.message
    }

    func setRackPlugin(_ component: AVAudioUnitComponent?, in slot: RackSlot) {
        Task {
            let running = rack.isRunning
            await rack.setPlugin(component, in: slot)
            if running { startRack() }
            statusMessage = rack.message
        }
    }

    private func readClip(_ url: URL) -> MIDIClip? {
        guard let data = try? Data(contentsOf: url), data.count < 4_000_000,
              let clip = MIDIImport.clip(from: data, name: url.deletingPathExtension().lastPathComponent) else {
            statusMessage = "\(url.lastPathComponent) ist keine MIDI-Datei mit Noten."
            return nil
        }
        return clip
    }

    /// A MIDI file into the Pattern. Without a track, a drum part spreads over the drum tracks and anything else goes to the selected one.
    func importMIDI(_ url: URL, track: Int? = nil) {
        guard let clip = readClip(url) else { return }
        let target = track ?? (MIDIImport.looksLikeDrums(clip) ? nil : selectedDrumTrack.trackNumber)
        writeClip(clip, track: target)
    }

    func writeClip(_ clip: MIDIClip, track: Int?) {
        let result = MIDIImport.place(clip, into: livePattern, track: track)
        guard result.placed > 0 else {
            statusMessage = "Keine Note aus „\(clip.name)“ passt. Ist die Spur gesperrt?"
            return
        }
        keepVersion(pattern: livePattern, reason: "Vor einem MIDI-Import")
        pushUndoSnapshot()
        livePattern = result.pattern
        statusMessage = "„\(clip.name)“: \(result.placed) Noten auf Spur \(result.tracks.map(String.init).joined(separator: ", "))"
            + (result.left > 0 ? ", \(result.left) passten nicht" : "")
    }

    /// A MIDI file onto a track of the studio page: the track plays it, and it can be written into the Pattern.
    func assignClip(_ url: URL, channel: Int) {
        guard let clip = readClip(url) else { return }
        rack.change(channel) { $0.clip = clip }
        statusMessage = "„\(clip.name)“ liegt auf Spur \(channel + 1)"
    }
}

extension FilePanels {
    static func openMIDI(_ title: String) -> URL? {
        let panel = NSOpenPanel()
        panel.title = title
        panel.allowedContentTypes = [.midi]
        return panel.runModal() == .OK ? panel.url : nil
    }
}

// MARK: - Studio: MIDI clips and Audio Units per drum track

struct StudioWorkspaceView: View {
    @Environment(AppModel.self) private var model
    @State private var instruments: [AVAudioUnitComponent] = []
    @State private var effects: [AVAudioUnitComponent] = []

    var body: some View {
        VStack(spacing: Space.xs) {
            header
                .gridProbe("studio-header", area: "studio-page")
            ScrollView {
                VStack(spacing: 2) {
                    ForEach(0..<12, id: \.self) { row($0) }
                }
            }
            .gridProbe("studio-tracks", area: "studio-page")
        }
        .padding(Space.sm)
        .gridArea("studio-page", inset: Space.sm)
        .task {
            instruments = PluginRack.components(instruments: true)
            effects = PluginRack.components(instruments: false)
            if !Store.isOverridden, AVCaptureDevice.authorizationStatus(for: .audio) == .authorized { model.recorder.refresh() }
            if model.recorder.devices.isEmpty { model.recorder.refresh() }
        }
    }

    private var header: some View {
        let rack = model.rack
        return HStack(spacing: Space.md) {
            Button(rack.isRunning ? "Rack stoppen" : "Rack starten", systemImage: rack.isRunning ? "power.circle.fill" : "power.circle") {
                if rack.isRunning { model.stopRack() } else { model.startRack() }
            }
            .buttonStyle(.borderedProminent)
            Button(rack.isPlaying ? "Stopp" : "Loop spielen", systemImage: rack.isPlaying ? "stop.fill" : "play.fill") {
                if rack.isPlaying { rack.stopPlaying() } else { rack.play(pattern: model.livePattern, midi: model.midiProfile) }
            }
            .disabled(!rack.isRunning)
            Text("\(Int(model.livePattern.bpm.rounded())) BPM").monospacedDigit().foregroundStyle(.secondary)
            Text(rack.message.isEmpty ? "Audio Units: \(instruments.count) Instrumente, \(effects.count) Effekte. Zieh eine .mid-Datei auf eine Spur." : rack.message)
                .font(.studio)
                .foregroundStyle(.secondary)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button("Drum-MIDI ins Pattern importieren…") {
                if let url = FilePanels.openMIDI("Drum-Part ins Pattern importieren") { model.importMIDI(url) }
            }
        }
        .padding(Space.sm)
        .background(StudioSurface.cardHeader)
    }

    private func row(_ index: Int) -> some View {
        let channel = model.rack.channels[index]
        let track = model.liveKit.tracks[index]
        return HStack(spacing: Space.sm) {
            VStack(alignment: .leading, spacing: 0) {
                Text("\(index + 1) \(track.role.code)").font(.studio.weight(.bold))
                Text(track.sound.name).font(.studioSmall).foregroundStyle(.secondary).lineLimit(1)
            }
            .frame(width: 96, alignment: .leading)

            Picker("Audio-Eingang", selection: Binding(get: { channel.input ?? "" }, set: { name in model.rack.change(index) { $0.input = name.isEmpty ? nil : name }; if model.rack.isRunning { model.startRack() } })) {
                Text("Kein Eingang").tag("")
                ForEach(model.recorder.lanes) { Text($0.name).tag($0.name) }
                if let input = channel.input, !model.recorder.lanes.contains(where: { $0.name == input }) { Text("\(input) (missing)").tag(input) }
            }
            .labelsHidden()
            .frame(width: 128)

            slot(RackSlot(channel: index, slot: 0), title: "Instrument", ref: channel.instrument, choices: instruments)
            slot(RackSlot(channel: index, slot: 1), title: "Effekt 1", ref: channel.effects[0], choices: effects)
            slot(RackSlot(channel: index, slot: 2), title: "Effekt 2", ref: channel.effects[1], choices: effects)

            clipArea(index, channel)

            Slider(value: Binding(get: { Double(channel.gain) }, set: { v in model.rack.change(index) { $0.gain = Float(v) } }), in: 0...1.5) { Text("Lautstärke") }
                .labelsHidden()
                .frame(width: 80)
            Toggle("M", isOn: Binding(get: { channel.isMuted }, set: { v in model.rack.change(index) { $0.isMuted = v } }))
                .toggleStyle(.button)
                .accessibilityLabel("Mute")
        }
        .controlSize(.small)
        .padding(.horizontal, Space.sm)
        .frame(height: 48)
        .background(StudioSurface.card, in: RoundedRectangle(cornerRadius: Radius.xs))
    }

    private func slot(_ place: RackSlot, title: String, ref: PluginRef?, choices: [AVAudioUnitComponent]) -> some View {
        HStack(spacing: 2) {
            Menu(ref?.name ?? title) {
                if ref != nil {
                    Button("Plugin-Fenster öffnen") { Task { await model.rack.openEditor(place) } }
                    Button("Entfernen") { model.setRackPlugin(nil, in: place) }
                    Divider()
                }
                ForEach(Array(Set(choices.map(\.manufacturerName))).sorted(), id: \.self) { maker in
                    Menu(maker) {
                        ForEach(choices.filter { $0.manufacturerName == maker }, id: \.self) { component in
                            Button(component.name) { model.setRackPlugin(component, in: place) }
                        }
                    }
                }
            }
            if ref != nil {
                Button("\(title) öffnen", systemImage: "slider.horizontal.3") { Task { await model.rack.openEditor(place) } }
                    .labelStyle(.iconOnly)
                    .help("Plugin-Fenster öffnen")
            }
        }
        .frame(width: 144)
    }

    private func clipArea(_ index: Int, _ channel: RackChannel) -> some View {
        HStack(spacing: Space.xs) {
            ZStack(alignment: .leading) {
                Canvas { context, size in
                    let clip = channel.clip ?? MIDIImport.clip(of: model.livePattern.tracks[index])
                    let notes = clip.notes.map(\.note)
                    let low = (notes.min() ?? 48) - 1, high = (notes.max() ?? 48) + 1
                    for note in clip.notes {
                        let x = CGFloat(note.start / clip.lengthInBeats) * size.width
                        let width = max(2, CGFloat(note.length / clip.lengthInBeats) * size.width - 1)
                        let y = CGFloat(high - note.note) / CGFloat(max(1, high - low)) * (size.height - 4)
                        context.fill(Path(CGRect(x: x, y: y, width: width, height: 4)),
                                     with: .color(channel.clip == nil ? StudioSurface.slate : StudioSurface.violet))
                    }
                }
                Text(channel.clip?.name ?? "Pattern")
                    .font(.studioSmall)
                    .padding(.horizontal, Space.xs)
                    .background(StudioSurface.card.opacity(0.8))
            }
            .frame(maxWidth: .infinity, minHeight: 36, maxHeight: 36)
            .background(StudioSurface.encoderWell)
            .dropDestination(for: URL.self) { urls, _ in
                guard let url = urls.first(where: { ["mid", "midi"].contains($0.pathExtension.lowercased()) }) else { return false }
                model.assignClip(url, channel: index)
                return true
            }
            .help("Zieh eine .mid-Datei hierher. Ohne sie spielt die Spur das Pattern.")
            Menu("MIDI") {
                Button("MIDI-Datei laden…") {
                    if let url = FilePanels.openMIDI("MIDI-Datei für Spur \(index + 1)") { model.assignClip(url, channel: index) }
                }
                Button("Ins Pattern schreiben") { if let clip = channel.clip { model.writeClip(clip, track: index + 1) } }
                    .disabled(channel.clip == nil)
                Button("Datei entfernen") { model.rack.change(index) { $0.clip = nil } }
                    .disabled(channel.clip == nil)
                Toggle("Auf dem Rytm spielen", isOn: Binding(get: { channel.playsOnRytm }, set: { v in model.rack.change(index) { $0.playsOnRytm = v } }))
            }
            .fixedSize()
        }
        .frame(maxWidth: .infinity)
    }
}
