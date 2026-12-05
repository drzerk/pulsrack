import AVFoundation
import SwiftUI
import PulsrackKit

// MARK: - Record: every input on its own track, MIDI beside it

struct RecordWorkspaceView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let recorder = model.recorder
        VStack(spacing: Space.xs) {
            transport(recorder)
                .gridProbe("record-transport", area: "record-page")
            Group {
                if recorder.lanes.isEmpty {
                    ContentUnavailableView {
                        Label("Kein Audio-Eingang", systemImage: "mic.slash")
                    } description: {
                        Text("Verbinde den Rytm per USB und suche erneut. Einzelspuren brauchen Overbridge; ohne gibt es nur einen Stereo-Eingang.")
                    } actions: {
                        Button("Erneut suchen") { recorder.refresh() }.buttonStyle(.borderedProminent)
                    }
                } else {
                    tracks(recorder)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(StudioSurface.card)
            .gridProbe("record-tracks", area: "record-page")
        }
        .padding(Space.sm)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .gridArea("record-page", inset: Space.sm)
        .task {
            recorder.refresh()
            // Meters start by themselves only once permission is given, never as a surprise question.
            if !Store.isOverridden, AVCaptureDevice.authorizationStatus(for: .audio) == .authorized { await recorder.startMonitoring() }
        }
        .onDisappear { recorder.stopMonitoring() }
    }

    private func transport(_ recorder: Recorder) -> some View {
        @Bindable var recorder = recorder
        return VStack(spacing: Space.sm) {
            HStack(spacing: Space.md) {
                Button {
                    model.toggleRecording()
                } label: {
                    Label(recorder.isRecording ? "Stopp" : "Aufnahme", systemImage: recorder.isRecording ? "stop.fill" : "record.circle")
                        .frame(width: 96)
                }
                .buttonStyle(.borderedProminent)
                .tint(StudioSurface.red)
                .controlSize(.large)
                .disabled(recorder.lanes.isEmpty)

                TimelineView(.periodic(from: .now, by: 0.25)) { context in
                    let seconds = recorder.recordingSince.map { max(0, Int(context.date.timeIntervalSince($0))) } ?? 0
                    Text(String(format: "%02d:%02d:%02d", seconds / 3600, seconds / 60 % 60, seconds % 60))
                        .font(.title.monospacedDigit().weight(.medium))
                        .foregroundStyle(recorder.isRecording ? StudioSurface.red : .primary)
                }

                Spacer(minLength: Space.sm)

                Picker("Eingang", selection: Binding(get: { recorder.deviceID ?? 0 }, set: { recorder.select($0) })) {
                    ForEach(recorder.devices) { Text("\($0.name) (\($0.channelNames.count) ch)").tag($0.id) }
                }
                .frame(maxWidth: 320)
                .disabled(recorder.isRecording)
                Button("Erneut suchen", systemImage: "arrow.clockwise") { recorder.refresh() }
                    .labelStyle(.iconOnly)
                    .help("Erneut nach Audio-Eingängen suchen")
                    .disabled(recorder.isRecording)
            }
            HStack(spacing: Space.lg) {
                Toggle("MIDI aufnehmen", isOn: $recorder.includeMIDI)
                    .help("Noten und Regler vom MIDI-Eingang aus den Einstellungen landen in MIDI.mid")
                Toggle("Geräte starten und stoppen", isOn: $recorder.drivesSequencer)
                    .help("Sendet MIDI Start und Stop. Am Rytm muss Transport-Empfang eingeschaltet sein.")
                Spacer(minLength: Space.sm)
                Button(recorder.isMonitoring ? "Meter aus" : "Meter an") {
                    if recorder.isMonitoring { recorder.stopMonitoring() } else { Task { await recorder.startMonitoring() } }
                }
                .disabled(recorder.isRecording || recorder.lanes.isEmpty)
                Button("Alle scharf") { for i in recorder.lanes.indices { recorder.lanes[i].isArmed = true } }
                    .disabled(recorder.isRecording)
                Button("Alle aus") { for i in recorder.lanes.indices { recorder.lanes[i].isArmed = false } }
                    .disabled(recorder.isRecording)
                Button("Aufnahmen zeigen") { recorder.revealTakes() }
            }
            .toggleStyle(.checkbox)
            .disabled(false)
            if !recorder.message.isEmpty {
                Text(recorder.message)
                    .font(.studio)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if let device = recorder.device, device.channelNames.count <= 2, device.name.localizedCaseInsensitiveContains("rytm") {
                Label("Nur ein Stereo-Eingang. Für Einzelspuren stell die USB-Konfiguration des Rytm auf Overbridge und starte Overbridge.",
                      systemImage: "info.circle")
                    .font(.studio)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(Space.md)
        .background(StudioSurface.cardHeader)
    }

    private func tracks(_ recorder: Recorder) -> some View {
        ScrollView {
            VStack(spacing: 2) {
                ForEach(Array(recorder.lanes.enumerated()), id: \.element.id) { index, lane in
                    audioRow(recorder, index: index, lane: lane)
                }
                if recorder.includeMIDI {
                    ForEach(Array(Set(recorder.midi.filter(\.isNoteOn).map(\.channel))).sorted(), id: \.self) { channel in
                        midiRow(recorder, channel: channel)
                    }
                }
            }
            .padding(Space.xs)
        }
    }

    private func audioRow(_ recorder: Recorder, index: Int, lane: RecordLane) -> some View {
        HStack(spacing: Space.sm) {
            Button {
                recorder.lanes[index].isArmed.toggle()
            } label: {
                Image(systemName: lane.isArmed ? "record.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(lane.isArmed ? StudioSurface.red : .secondary)
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(.plain)
            .disabled(recorder.isRecording)
            .accessibilityLabel("\(lane.name) scharf schalten")
            .accessibilityAddTraits(lane.isArmed ? .isSelected : [])

            VStack(alignment: .leading, spacing: 0) {
                TextField("Spurname", text: Binding(get: { lane.name }, set: { recorder.lanes[index].name = $0 }))
                    .textFieldStyle(.plain)
                    .font(.studio.weight(.semibold))
                    .disabled(recorder.isRecording)
                Text(lane.channels.count == 2 ? "Stereo \(lane.channels[0] + 1)+\(lane.channels[1] + 1)" : "Mono \(lane.channels[0] + 1)")
                    .font(.studioSmall)
                    .foregroundStyle(.secondary)
            }
            .frame(width: 144, alignment: .leading)

            meter(recorder.peaks.indices.contains(index) ? recorder.peaks[index] : 0)
                .frame(width: 96, height: 8)

            waveform(recorder.history.indices.contains(index) ? recorder.history[index] : [], armed: lane.isArmed)
        }
        .padding(.horizontal, Space.sm)
        .frame(height: 48)
        .background(StudioSurface.tileDark.opacity(lane.isArmed ? 1 : 0.45), in: RoundedRectangle(cornerRadius: Radius.xs))
    }

    /// Decibels from -60 to 0.
    private func meter(_ peak: Float) -> some View {
        let db = peak > 0 ? 20 * log10(Double(peak)) : -90
        let share = min(max((db + 60) / 60, 0), 1)
        return Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(StudioSurface.encoderWell))
            let color = db > -1 ? StudioSurface.red : db > -12 ? StudioSurface.amber : StudioSurface.green
            context.fill(Path(CGRect(x: 0, y: 0, width: size.width * share, height: size.height)), with: .color(color))
        }
        .accessibilityLabel("Pegel")
        .accessibilityValue(db <= -60 ? "silent" : "\(Int(db)) decibels")
    }

    private func waveform(_ peaks: [Float], armed: Bool) -> some View {
        Canvas { context, size in
            let middle = size.height / 2
            context.fill(Path(CGRect(x: 0, y: middle, width: size.width, height: 1)), with: .color(StudioSurface.hairline))
            guard !peaks.isEmpty else { return }
            // New material enters at the right until the take fills the track, then the take is squeezed to fit.
            let step = size.width / CGFloat(max(peaks.count, 600))
            var path = Path()
            for (i, peak) in peaks.enumerated() {
                let height = max(1, CGFloat(sqrt(peak)) * (size.height - 8))
                path.addRect(CGRect(x: CGFloat(i) * step, y: middle - height / 2, width: max(1, step), height: height))
            }
            context.fill(path, with: .color(armed ? StudioSurface.cyan : StudioSurface.slate))
        }
        .frame(maxWidth: .infinity)
        .background(StudioSurface.encoderWell)
        .accessibilityHidden(true)
    }

    private func midiRow(_ recorder: Recorder, channel: Int) -> some View {
        let notes = recorder.midi.filter { $0.isNoteOn && $0.channel == channel }
        let length = max(recorder.midi.last?.time ?? 0, 10)
        return HStack(spacing: Space.sm) {
            Image(systemName: "pianokeys").frame(width: 24, height: 24).foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 0) {
                Text(model.midiTrackName(channel)).font(.studio.weight(.semibold))
                Text("MIDI \(channel + 1) · \(notes.count) Noten").font(.studioSmall).foregroundStyle(.secondary)
            }
            .frame(width: 248, alignment: .leading)
            Canvas { context, size in
                var path = Path()
                for note in notes {
                    let x = CGFloat(note.time / length) * (size.width - 4)
                    let y = (1 - CGFloat(note.bytes[1]) / 127) * (size.height - 4)
                    path.addRect(CGRect(x: x, y: y, width: 4, height: 4))
                }
                context.fill(path, with: .color(StudioSurface.violet))
            }
            .frame(maxWidth: .infinity)
            .background(StudioSurface.encoderWell)
        }
        .padding(.horizontal, Space.sm)
        .frame(height: 40)
        .background(StudioSurface.tileDark, in: RoundedRectangle(cornerRadius: Radius.xs))
    }
}

extension AppModel {
    func midiTrackName(_ channel: Int) -> String {
        let base = Int(midiProfile.trackBaseChannel)
        let index = channel - base
        if liveKit.tracks.indices.contains(index) { return "\(index + 1) \(liveKit.tracks[index].role.code)" }
        return channel == Int(midiProfile.fxChannel) ? "FX" : "Kanal \(channel + 1)"
    }

    func toggleRecording() {
        Task {
            if recorder.isRecording {
                recorder.stop(bpm: livePattern.bpm, midiOutput: midiProfile.selectedOutputID) { [self] in midiTrackName($0) }
            } else {
                sidebar = .record
                if recorder.deviceID == nil { recorder.refresh() }
                await recorder.start(midiInput: midiProfile.selectedInputID, midiOutput: midiProfile.selectedOutputID,
                                     bpm: livePattern.bpm) { [self] in midiTrackName($0) }
            }
            statusMessage = recorder.message
        }
    }
}
