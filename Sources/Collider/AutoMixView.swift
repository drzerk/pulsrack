import SwiftUI
import ColliderKit

/// Matches the track levels for playing live: measures what the inputs hear, shows the new faders, and only then applies them.
struct AutoMixView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var profile = MixProfile.club
    @State private var suggestions: [MixSuggestion] = []
    @State private var message = "Let the Rytm play a pattern that uses every track, then measure."
    @State private var measuring: Task<Void, Never>?
    @State private var assignments: [Int: [Int]] = [:]

    var body: some View {
        @Bindable var recorder = model.recorder
        VStack(alignment: .leading, spacing: Space.md) {
            Text("Auto Mix for Live").font(.title3.weight(.semibold))
            HStack(spacing: Space.md) {
                Picker("Target", selection: $profile) {
                    ForEach(MixProfile.allCases) { Text($0.rawValue).tag($0) }
                }
                .frame(maxWidth: 280)
                Picker("Input", selection: Binding(get: { recorder.deviceID ?? 0 }, set: { recorder.select($0); assign() })) {
                    ForEach(recorder.devices) { Text("\($0.name) (\($0.channelNames.count) ch)").tag($0.id) }
                }
            }
            DisclosureGroup("Which input carries which track (\(assignments.values.filter { !$0.isEmpty }.count) assigned)") {
                ScrollView {
                    VStack(spacing: Space.xs) {
                        ForEach(Array(recorder.lanes.enumerated()), id: \.element.id) { index, lane in
                            HStack {
                                Text(lane.name).frame(width: 160, alignment: .leading)
                                Menu(label(assignments[index] ?? [])) {
                                    ForEach(model.liveKit.tracks) { track in
                                        Toggle("\(track.trackNumber) \(track.role.code)", isOn: Binding(
                                            get: { assignments[index]?.contains(track.trackNumber) ?? false },
                                            set: { on in
                                                var list = assignments[index] ?? []
                                                list.removeAll { $0 == track.trackNumber }
                                                if on { list.append(track.trackNumber) }
                                                assignments[index] = list.sorted()
                                            }))
                                    }
                                }
                            }
                        }
                    }
                }
                .frame(height: 120)
            }
            Toggle("Start and stop the Rytm while measuring", isOn: $recorder.drivesSequencer)
            HStack {
                if measuring == nil {
                    Button("Measure 20 Seconds") { measure() }
                        .buttonStyle(.borderedProminent)
                        .disabled(recorder.lanes.isEmpty || recorder.isRecording)
                    Button("Without Measuring: Balance by Role") {
                        suggestions = AutoMix.byRole(model.liveKit, profile: profile)
                        message = "A starting point from the track roles only. Nothing was heard."
                    }
                } else {
                    Button("Stop Measuring") { measuring?.cancel() }
                }
            }
            Text(message).font(.studio).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Table(suggestions) {
                TableColumn("Track") { Text("\($0.track) \(model.liveKit.tracks[$0.track - 1].role.code)") }
                TableColumn("Heard") { Text($0.measured.map { String(format: "%.1f dB", $0) } ?? "–").monospacedDigit() }
                TableColumn("Level") { Text("\($0.oldLevel) → \($0.newLevel)").monospacedDigit().fontWeight($0.oldLevel == $0.newLevel ? .regular : .bold) }
                TableColumn("") { Text($0.note).foregroundStyle(.secondary) }
            }
            .frame(minHeight: 232)
            HStack {
                Text("Apply, then measure again to refine. ⌘Z restores the old mix.").font(.studioSmall).foregroundStyle(.secondary)
                Spacer()
                Button("Close", role: .cancel) { measuring?.cancel(); dismiss() }.keyboardShortcut(.cancelAction)
                Button("Apply Levels") {
                    model.applyMix(suggestions)
                    suggestions = []
                    message = "Applied. Measure again to check the result."
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!suggestions.contains { $0.oldLevel != $0.newLevel } || measuring != nil)
            }
        }
        .padding(Space.margin)
        .frame(width: 640)
        .noInitialFocus()
        .task {
            recorder.refresh()
            assign()
        }
        .onChange(of: profile) { suggestions = [] }
        .onDisappear {
            measuring?.cancel()
            if model.sidebar != .record { recorder.stopMonitoring() }
        }
    }

    private func label(_ tracks: [Int]) -> String {
        tracks.isEmpty ? "No track" : tracks.map { model.liveKit.tracks[$0 - 1].role.code }.joined(separator: " + ")
    }

    private func assign() {
        assignments = Dictionary(uniqueKeysWithValues: model.recorder.lanes.enumerated().map { ($0.offset, AutoMix.tracks(inLane: $0.element.name)) })
    }

    private func measure() {
        guard assignments.values.contains(where: { !$0.isEmpty }) else {
            message = "No input is assigned to a track. Open the assignment list. Single tracks need Overbridge."
            return
        }
        measuring = Task {
            defer { measuring = nil }
            let result = await model.recorder.measure(seconds: 20, midiOutput: model.midiProfile.selectedOutputID) {
                message = "Listening… \($0) s"
            }
            guard let result else {
                message = Task.isCancelled ? "Stopped." : model.recorder.message
                return
            }
            var heard: [Int: Double] = [:]
            for (index, value) in result.enumerated() {
                guard let value else { continue }
                for track in assignments[index] ?? [] { heard[track] = max(value, heard[track] ?? -200) }
            }
            suggestions = AutoMix.balance(model.liveKit, measured: heard, profile: profile)
            message = heard.isEmpty ? "Heard nothing. Is the pattern playing and the right input chosen?"
                : "Heard \(heard.count) tracks. Tracks sharing one output are measured together."
        }
    }
}

extension AppModel {
    /// A track level, also sent to the Rytm so the change is heard at once.
    func setTrackLevel(_ trackNumber: Int, _ level: Int) {
        let index = trackNumber - 1
        guard liveKit.tracks.indices.contains(index) else { return }
        let value = RytmParameter.clamp(level, min: 0, max: 127)
        guard liveKit.tracks[index].level != value else { return }
        liveKit.tracks[index].level = value
        let bytes = RytmMIDICodec.ccBytes(channel: midiProfile.channel(forTrack: trackNumber), controller: 95, value: UInt8(value))
        let destination = midiProfile.selectedOutputID
        Task { await RytmMIDIService.shared.sendBytes(bytes, to: destination) }
    }

    func applyMix(_ suggestions: [MixSuggestion]) {
        pushUndoSnapshot()
        for suggestion in suggestions where suggestion.oldLevel != suggestion.newLevel {
            setTrackLevel(suggestion.track, suggestion.newLevel)
        }
        persistActiveKitIfBound()
        statusMessage = "Auto Mix set \(suggestions.filter { $0.oldLevel != $0.newLevel }.count) track levels"
    }
}

extension AppModel {
    private func signal(lane index: Int) -> Signal? {
        guard recorder.peaks.indices.contains(index), recorder.holds.indices.contains(index) else { return nil }
        return Signal(peak: recorder.peaks[index], hold: recorder.holds[index])
    }

    /// What the input carrying this track hears. Nil without such an input.
    func trackSignal(_ trackNumber: Int) -> Signal? {
        recorder.lanes.firstIndex { AutoMix.tracks(inLane: $0.name).contains(trackNumber) }.flatMap { signal(lane: $0) }
    }

    /// The main mix: the input called Main, else the first stereo input, else the first input.
    var mainSignal: Signal? {
        let index = recorder.lanes.firstIndex { $0.name.uppercased().hasPrefix("MAIN") }
            ?? recorder.lanes.firstIndex { $0.channels.count == 2 } ?? (recorder.lanes.isEmpty ? nil : 0)
        return index.flatMap { signal(lane: $0) }
    }

    func toggleMeters() {
        if recorder.isMonitoring {
            recorder.stopMonitoring()
            statusMessage = "VU meters off"
        } else {
            Task {
                recorder.refresh()
                await recorder.startMonitoring()
                let fed = recorder.lanes.contains { !AutoMix.tracks(inLane: $0.name).isEmpty }
                statusMessage = !recorder.isMonitoring ? recorder.message
                    : fed ? "VU meters on: \(recorder.device?.name ?? "")"
                    : "VU meters show the main signal only. Single tracks need an input per track (Overbridge)."
            }
        }
    }
}
