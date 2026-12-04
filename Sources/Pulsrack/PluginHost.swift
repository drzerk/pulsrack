@preconcurrency import AudioToolbox
@preconcurrency import AVFoundation
import PulsrackKit

/// A short stereo buffer between the input's queue and the output's render thread.
nonisolated final class AudioRing: @unchecked Sendable {
    // Reason for @unchecked Sendable: all stored state is only touched while `lock` is held.
    private let lock = NSLock()
    private var left = [Float](repeating: 0, count: 32_768)
    private var right = [Float](repeating: 0, count: 32_768)
    private var readAt = 0
    private var writeAt = 0
    /// More than this waiting is latency; the oldest is dropped.
    private let longest = 4096

    func write(_ buffer: AVAudioPCMBuffer, channels: [Int]) {
        guard let data = buffer.floatChannelData, let first = channels.first, first < Int(buffer.format.channelCount) else { return }
        let second = channels.count > 1 && channels[1] < Int(buffer.format.channelCount) ? channels[1] : first
        lock.withLock {
            for frame in 0..<Int(buffer.frameLength) {
                left[writeAt % left.count] = data[first][frame]
                right[writeAt % right.count] = data[second][frame]
                writeAt += 1
            }
            if writeAt - readAt > max(longest, Int(buffer.frameLength) * 2) { readAt = writeAt - max(longest / 2, Int(buffer.frameLength)) }
        }
    }

    func read(into list: UnsafeMutablePointer<AudioBufferList>, frames: Int) {
        let buffers = UnsafeMutableAudioBufferListPointer(list)
        guard buffers.count >= 2, let l = buffers[0].mData?.assumingMemoryBound(to: Float.self),
              let r = buffers[1].mData?.assumingMemoryBound(to: Float.self) else { return }
        // The render thread never waits: if the writer holds the lock, this block is silent.
        guard lock.try() else {
            for frame in 0..<frames { l[frame] = 0; r[frame] = 0 }
            return
        }
        defer { lock.unlock() }
        for frame in 0..<frames {
            if readAt < writeAt {
                l[frame] = left[readAt % left.count]
                r[frame] = right[readAt % right.count]
                readAt += 1
            } else {
                l[frame] = 0
                r[frame] = 0
            }
        }
    }

    /// Outside the main actor: the block runs on the audio thread.
    func node(sampleRate: Double) -> AVAudioSourceNode? {
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2) else { return nil }
        return AVAudioSourceNode(format: format) { [self] _, _, count, list in
            read(into: list, frames: Int(count))
            return noErr
        }
    }
}

/// Plays clips into instruments, in a loop, from its own queue so the interface cannot make it stutter.
nonisolated final class ClipPlayer: @unchecked Sendable {
    // Reason for @unchecked Sendable: state is only touched on `queue` after `start`.
    struct Voice {
        var instrument: AVAudioUnitMIDIInstrument?
        var clip: MIDIClip
        /// Also play the note on the Rytm, on this MIDI channel.
        var rytmChannel: UInt8?
    }

    private struct Event {
        var beat: Double
        var voice: Int
        var note: UInt8
        var velocity: UInt8
    }

    private let queue = DispatchQueue(label: "pulsrack.clips", qos: .userInteractive)
    private var timer: DispatchSourceTimer?
    private var voices: [Voice] = []
    private var events: [Event] = []
    private var length = 4.0
    private var bpm = 120.0
    private var started: UInt64 = 0
    private var next = 0
    private var round = 0
    private var destination: Int32?

    func start(_ voices: [Voice], bpm: Double, destination: Int32?) {
        queue.sync {
            halt()
            self.voices = voices
            self.bpm = min(max(bpm, 20), 400)
            self.destination = destination
            length = voices.map(\.clip.lengthInBeats).max() ?? 4
            events = voices.enumerated().flatMap { index, voice in
                voice.clip.notes.flatMap { note in
                    let key = UInt8(min(max(note.note, 0), 127))
                    return [Event(beat: note.start, voice: index, note: key, velocity: UInt8(min(max(note.velocity, 1), 127))),
                            Event(beat: min(note.start + note.length, length - 0.01), voice: index, note: key, velocity: 0)]
                }
            }
            .sorted { ($0.beat, $0.velocity) < ($1.beat, $1.velocity) }
            guard !events.isEmpty else { return }
            started = DispatchTime.now().uptimeNanoseconds
            next = 0
            round = 0
            let timer = DispatchSource.makeTimerSource(flags: .strict, queue: queue)
            timer.schedule(deadline: .now(), repeating: .milliseconds(2), leeway: .milliseconds(1))
            timer.setEventHandler { [weak self] in self?.tick() }
            self.timer = timer
            timer.resume()
        }
    }

    func stop() { queue.sync { halt() } }

    private func tick() {
        let beat = Double(DispatchTime.now().uptimeNanoseconds - started) / 1_000_000_000 * bpm / 60
        while !events.isEmpty, Double(round) * length + events[next].beat <= beat {
            send(events[next])
            next += 1
            if next == events.count {
                next = 0
                round += 1
            }
        }
    }

    private func send(_ event: Event) {
        let voice = voices[event.voice]
        if event.velocity > 0 {
            voice.instrument?.startNote(event.note, withVelocity: event.velocity, onChannel: 0)
        } else {
            voice.instrument?.stopNote(event.note, onChannel: 0)
        }
        if let channel = voice.rytmChannel {
            let bytes: [UInt8] = [(event.velocity > 0 ? 0x90 : 0x80) | channel, event.note, event.velocity]
            let destination = destination
            Task { await RytmMIDIService.shared.sendBytes(bytes, to: destination) }
        }
    }

    private func halt() {
        timer?.cancel()
        timer = nil
        // Every note that may still sound is released.
        for event in events where event.velocity == 0 { send(event) }
        events = []
    }
}
