import Foundation

/// One part of the show: who plays, for how long, and what the hands do.
public struct ShowPart: Sendable, Equatable {
    /// 1...8, about ten minutes each at 80 minutes.
    public var phase: Int
    public var name: String
    /// 1 is bare, 5 is the peak.
    public var energy: Int
    public var bars: Int
    public var bpm: Double
    /// Rytm tracks 1...12.
    public var drums: Set<Int>
    /// Analog Four voices: 1 bass, 2 stab, 3 lead, 4 pad.
    public var voices: Set<Int>
    public var goal: String
    public var hands: String
    public var free: String

    public var notes: String { "Ziel: \(goal)\nVon Hand: \(hands)\nSpielraum: \(free)" }
}

/// A long set for both instruments in eight phases. The assignment of the Four's voices and the macro
/// advice are a starting point, not the artist's own way of playing.
public enum LiveShow {
    public static let voiceNames = ["Bass", "Stab", "Lead", "Fläche"]
    public static let drumNames = ["BD", "SD", "RS", "CP", "BT", "LT", "MT", "HT", "CH", "OH", "CY", "CB"]
    /// The Rytm tracks that share a voice (manual, track pairs).
    public static let sharedVoices = [(3, 4), (7, 8), (9, 10), (11, 12)]
    private static let kick = 1
    public static let standardMinutes = 80.0

    private static func part(_ phase: Int, _ name: String, _ energy: Int, _ bars: Int, _ bpm: Double, _ drums: Set<Int>, _ voices: Set<Int>,
                             _ goal: String, _ hands: String, _ free: String) -> ShowPart {
        ShowPart(phase: phase, name: name, energy: energy, bars: bars, bpm: bpm, drums: drums, voices: voices, goal: goal, hands: hands, free: free)
    }

    private static let standard: [ShowPart] = [
        part(1, "Dunkel", 1, 64, 135, [1], [4], "Raum aufmachen: Kick und eine Fläche.",
             "Fläche am Four langsam einblenden, Filter fast zu.", "Reverb-Send der Fläche."),
        part(1, "Erster Puls", 1, 112, 135, [1, 9], [4], "Die Hat setzt den Puls.",
             "Hat leise dazu, über 32 Takte öffnen.", "Decay der Hat."),
        part(1, "Unterstrom", 2, 160, 135, [1, 9, 6], [1, 4], "Der Bass taucht unter der Kick auf.",
             "Bass-Filter in 64 Takten einen Spalt öffnen.", "Overdrive am Bass in kleinen Schritten."),
        part(2, "Groove", 2, 128, 135, [1, 9, 6, 3], [1, 4], "Der Groove steht.",
             "Rim dazu, sonst nichts anfassen.", "Einzelne Rim-Mutes über vier Takte."),
        part(2, "Backbeat", 3, 144, 135, [1, 9, 6, 3, 4], [1, 4], "Clap bringt den Körper dazu.",
             "Clap auf die Eins einer 32er-Phrase.", "Delay-Würfe auf einzelne Claps."),
        part(2, "Erstes Zeichen", 3, 64, 135, [1, 9, 6, 3, 4], [1, 2], "Der Stab kündigt Melodie an.",
             "Fläche raus, Stab trocken dazu.", "Delay-Send des Stabs."),
        part(3, "Verdichtung", 3, 112, 136, [1, 9, 6, 3, 4, 10], [1, 2], "Offene Hat, mehr Zug.",
             "Offene Hat dazu, Tempo ist jetzt 136.", "Filter der Percussion."),
        part(3, "Erster Break", 2, 16, 136, [3, 4, 7], [2, 4], "Zum ersten Mal ohne Kick.",
             "Kick und Bass muten, Delay aufziehen.", "Delay-Feedback, vor der Eins zurück."),
        part(3, "Druck", 4, 216, 136, [1, 9, 6, 3, 4, 10, 5, 12], [1, 2], "Alles Rhythmische greift ineinander.",
             "Tom und Percussion nacheinander, je 64 Takte.", "Mutes in der Percussion, Kick bleibt."),
        part(4, "Öffnung", 2, 32, 136, [3, 10], [3, 4], "Die Melodie bekommt den Raum.",
             "Fast alles raus, Lead und Fläche.", "Resonanz am Lead, vorsichtig."),
        part(4, "Motiv", 3, 128, 136, [1, 9, 6, 3], [1, 3, 4], "Das Motiv läuft gegen den Takt.",
             "Kick zurück, Lead-Filter halb offen.", "Lautstärke des Lead atmen lassen."),
        part(4, "Entfaltung", 3, 176, 136, [1, 9, 6, 3, 4, 10], [1, 2, 3], "Melodie und Groove zusammen.",
             "Stab dazu, Fläche raus.", "LFO-Tiefe am Lead."),
        part(5, "Anlauf", 4, 64, 137, [1, 9, 6, 3, 4, 10, 8], [1, 2, 3], "Spannung sammeln.",
             "Filter über 64 Takte öffnen.", "Hat-Decay länger."),
        part(5, "Schwebe", 2, 48, 137, [8, 11, 12], [3, 4], "48 Takte ohne Boden.",
             "Kick und Bass raus, Reverb auf. In den letzten Takten Höhen und Delay zurücknehmen.", "Eine Pause von einem Takt vor der Eins."),
        part(5, "Gipfel eins", 5, 232, 137, [1, 2, 4, 6, 9, 10, 5, 3, 12], [1, 2, 3], "Erster Höhepunkt.",
             "Drop auf die Eins, Effekte trocken.", "Performance-Regler in Wellen."),
        part(6, "Absturz", 1, 64, 136, [6, 7], [4], "Dunkel und eng.",
             "Alles zu, nur Tiefe und Fläche.", "Rauschen als Übergang."),
        part(6, "Herzschlag", 2, 64, 136, [1, 6, 7], [1, 4], "Die Kick kommt leise wieder.",
             "Kick mit geschlossenem Filter.", "Kick-Filter langsam auf."),
        part(6, "Wiederaufbau", 3, 32, 136, [1, 6, 9, 3], [1, 4], "Schicht für Schicht.",
             "Alle 8 Takte eine Sache.", "Reihenfolge frei."),
        part(6, "Fahrt", 3, 176, 136, [1, 6, 9, 3, 4, 10], [1, 2, 4], "Hypnose vor dem zweiten Anstieg.",
             "Wenig ändern, lange laufen lassen.", "Microtiming per Hand ist hier tabu."),
        part(7, "Zweiter Anlauf", 4, 112, 138, [1, 9, 6, 3, 4, 10, 2], [1, 2, 3], "Härter als der erste.",
             "Tempo 138, Snare dazu.", "Verzerrung am Rytm, Pegel beachten."),
        part(7, "Atemzug", 2, 32, 138, [7, 8, 12], [3, 4], "Der letzte große Break.",
             "32 Takte, Spannung halten.", "Delay-Zeit nicht verstellen, nur Send."),
        part(7, "Gipfel zwei", 5, 200, 138, Set(1 ... 12), [1, 2, 3], "Hier ist es am lautesten.",
             "Alles da. Weniger drehen, mehr stehen lassen.", "Kurze Mutes der Kick auf Phrasenende."),
        part(8, "Nachglühen", 4, 128, 137, [1, 2, 4, 6, 9, 10], [1, 3], "Weiter treiben, etwas dunkler.",
             "Stab raus, Höhen leicht zu.", "Lead-Variation."),
        part(8, "Rückzug", 3, 96, 137, [1, 4, 6, 9], [1, 3, 4], "Die Schichten gehen in Gegenreihenfolge.",
             "Alle 32 Takte etwas weg.", "Fläche zurückholen."),
        part(8, "Letzte Welle", 3, 48, 137, [1, 9, 6, 10], [1, 4], "Abschied.",
             "Bass-Filter schließen.", "Reverb auf die Hat."),
        part(8, "Ende", 1, 72, 137, [1], [4], "Nur noch Kick und Fläche, dann Stille.",
             "Kick raus, Fläche ausklingen lassen.", "Länge nach Gefühl."),
    ]

    public static func minutes(_ parts: [ShowPart]) -> Double {
        parts.reduce(0) { $0 + Double($1.bars) * 4 / $1.bpm }
    }

    /// The show stretched or shortened to `minutes` (40...180), every part still a multiple of eight bars.
    public static func parts(minutes: Double = standardMinutes) -> [ShowPart] {
        let factor = min(max(minutes, 40), 180) / standardMinutes
        return standard.map { part in
            var out = part
            out.bars = max(8, Int((Double(part.bars) * factor / 8).rounded()) * 8)
            return out
        }
    }

    // MARK: - Analog Four

    /// The Four's four sounds for the show. Oscillators sit at their neutral pitch; the notes carry the key.
    public static func fourKit(root: MusicalRoot) -> A4Kit {
        var kit = A4Kit(name: "SHOW \(root.label)")
        let flavors: [A4Flavor] = [.subBass, .dubChord, .berlinLead, .warmPad]
        for (index, flavor) in flavors.enumerated() {
            var draft = kit
            for other in 0 ..< 4 where other != index { draft.tracks[other].isLocked = true }
            var voice = A4Generator.applyFlavor(flavor, to: draft, root: .c, seed: UInt64(40 + index)).tracks[index]
            voice.set("osc1.tun", 64)
            // The stab keeps a fifth on its second oscillator.
            voice.set("osc2.tun", index == 1 ? 71 : 64)
            voice.name = voiceNames[index]
            voice.roleLabel = voiceNames[index]
            kit.tracks[index] = voice
        }
        return kit
    }

    /// What the Four plays in `part`. The bass keeps off the steps where the kick of `base` sits.
    public static func fourPattern(for part: ShowPart, root: MusicalRoot, scale: MusicalScale, base: RytmPattern) -> A4Pattern {
        var pattern = A4Pattern(name: part.name, bpm: part.bpm)
        for index in pattern.tracks.indices {
            pattern.tracks[index] = RytmTrackSequence(trackNumber: index + 1, length: 16)
        }
        let degrees = scale.intervals
        func note(_ degree: Int, octave: Int = 0) -> Int {
            root.rawValue + degrees[degree % degrees.count] + 12 * (octave + degree / degrees.count)
        }
        func put(_ track: Int, _ step: Int, _ offset: Int, velocity: Int, length: Int) {
            pattern.tracks[track].steps[step] = RytmStepTrig(stepIndex: step, isEnabled: true, noteOffset: offset, velocity: velocity, length: length)
        }

        if part.voices.contains(1) {
            let kickTrack = base.tracks[kick - 1]
            let kickSteps = Set((0 ..< 32).filter { part.drums.contains(kick) && kickTrack.steps[$0 % max(1, kickTrack.length)].isEnabled })
            let shapes = [[2, 10], [2, 6, 10, 14], [2, 3, 6, 10, 11, 14], [2, 3, 6, 7, 10, 11, 14], [2, 3, 6, 7, 10, 11, 14, 15]]
            let shape = shapes[min(max(part.energy, 1), 5) - 1]
            pattern.tracks[0].length = 32
            for step in shape.flatMap({ [$0, $0 + 16] }) where !kickSteps.contains(step) {
                // The second bar turns at its end; later phases turn higher.
                let turn = step >= 30 && part.phase >= 3
                let jump = part.energy >= 4 && step % 8 == 7
                put(0, step, note(turn ? 1 + part.phase % 2 : 0, octave: jump ? 1 : 0), velocity: step % 4 == 2 ? 112 : 88, length: 12)
            }
        }
        if part.voices.contains(2) {
            let steps = part.energy <= 2 ? [10] : part.energy == 3 ? [3, 10] : [3, 10, 13]
            for step in steps { put(1, step, note(part.phase % 3 == 0 ? 3 : 0), velocity: step == 10 ? 104 : 82, length: 10) }
        }
        if part.voices.contains(3) {
            // Twelve steps against sixteen: the motif comes round every three bars.
            pattern.tracks[2].length = 12
            let motifs = [[0, 2, 4, 1, 6], [0, 4, 2, 5, 1], [4, 2, 0, 6, 3]]
            let motif = motifs[part.phase % motifs.count]
            let steps = part.energy <= 2 ? [0, 5, 8] : [0, 3, 5, 8, 10]
            for (index, step) in steps.enumerated() { put(2, step, note(motif[index]), velocity: index == 0 ? 108 : 86, length: 10) }
        }
        if part.voices.contains(4) {
            pattern.tracks[3].length = 64
            put(3, 0, note(0), velocity: 80, length: 127)
            put(3, 32, note(part.phase % 2 == 0 ? 5 : 3), velocity: 76, length: 127)
        }
        return pattern
    }

    public static func playingVoices(_ pattern: A4Pattern) -> Set<Int> {
        Set(pattern.tracks.prefix(4).filter { $0.activeTrigCount > 0 }.map(\.trackNumber))
    }

    /// What changes from one part to the next, for the stage.
    public static func changes(drums: (Set<Int>, Set<Int>), voices: (Set<Int>, Set<Int>)) -> String {
        func names(_ set: Set<Int>, _ all: [String]) -> [String] { set.sorted().compactMap { all.indices.contains($0 - 1) ? all[$0 - 1] : nil } }
        let added = names(drums.1.subtracting(drums.0), drumNames) + names(voices.1.subtracting(voices.0), voiceNames)
        let gone = names(drums.0.subtracting(drums.1), drumNames) + names(voices.0.subtracting(voices.1), voiceNames)
        let text = [added.isEmpty ? nil : "Dazu: " + added.joined(separator: ", "),
                    gone.isEmpty ? nil : "Weg: " + gone.joined(separator: ", ")].compactMap { $0 }
        return text.isEmpty ? "Gleiche Spuren, nur Bewegung" : text.joined(separator: " · ")
    }

    /// Trigs in `base` that fall on the same step of two tracks sharing one voice.
    public static func voiceConflicts(_ base: RytmPattern) -> [String] {
        sharedVoices.compactMap { pair in
            let a = base.tracks[pair.0 - 1], b = base.tracks[pair.1 - 1]
            let clashes = (0 ..< 64).count { a.steps[$0 % max(1, a.length)].isEnabled && b.steps[$0 % max(1, b.length)].isEnabled }
            return clashes == 0 ? nil : "\(drumNames[pair.0 - 1]) und \(drumNames[pair.1 - 1]) teilen sich eine Stimme: \(clashes) von 64 Steps fallen zusammen."
        }
    }
}
