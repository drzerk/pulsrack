import Foundation

/// One part of a live set: how much pressure it has, who plays, and what to do on stage.
public struct LivePhase: Sendable, Equatable {
    public var name: String
    /// 1 is bare, 5 is the peak.
    public var energy: Int
    /// The drum tracks (1...12) that play.
    public var tracks: Set<Int>
    public var bpmOffset: Double
    public var note: String
}

/// How a live act builds: one idea, brought in layer by layer, taken away, and brought back bigger.
public enum LiveArc {
    private static let kick = 1

    public static let phases: [LivePhase] = [
        LivePhase(name: "Intro", energy: 1, tracks: [1, 9], bpmOffset: 0,
                  note: "Nur Kick und Hat. Filter langsam öffnen, dem Raum Zeit geben."),
        LivePhase(name: "Aufbau", energy: 2, tracks: [1, 9, 3, 6], bpmOffset: 0,
                  note: "Zwei neue Elemente, nacheinander, jeweils zu Beginn einer Phrase."),
        LivePhase(name: "Groove", energy: 3, tracks: [1, 9, 3, 6, 4, 10], bpmOffset: 0,
                  note: "Clap und offene Hat. Den Groove stehen lassen, nur kleine Bewegungen."),
        LivePhase(name: "Break", energy: 2, tracks: [4, 10, 7, 12], bpmOffset: 0,
                  note: "Kick raus. Delay und Reverb aufziehen, Spannung halten."),
        LivePhase(name: "Höhepunkt", energy: 5, tracks: Set(1...12), bpmOffset: 1,
                  note: "Drop auf die Eins: Kick zurück, alles offen. Effekte vorher zurücknehmen."),
        LivePhase(name: "Abbau", energy: 3, tracks: [1, 9, 3, 6, 4, 10], bpmOffset: 1,
                  note: "Schicht für Schicht wegnehmen, den Druck nicht abreißen lassen."),
        LivePhase(name: "Ausklang", energy: 1, tracks: [1, 9, 6], bpmOffset: 0,
                  note: "Platz für den Übergang ins nächste Stück."),
    ]

    /// The idea as it sounds in `phase`: tracks that rest lose their trigs. `base` stays as it was.
    public static func pattern(_ base: RytmPattern, for phase: LivePhase) -> RytmPattern {
        var out = base
        out.id = UUID()
        out.name = KitTitle.clean(phase.name, fallback: base.name)
        out.bpm = min(max(base.bpm + phase.bpmOffset, 30), 300)
        let there = playing(base)
        var wanted = phase.tracks.intersection(there)
        // A small idea may have none of the phase's tracks. Rather than silence: all it has, without the kick where the phase has none.
        if wanted.isEmpty { wanted = phase.tracks.contains(kick) ? there : there.subtracting([kick]) }
        for i in out.tracks.indices where !wanted.contains(out.tracks[i].trackNumber) {
            out.tracks[i].euclideanEnabled = false
            for s in out.tracks[i].steps.indices { out.tracks[i].steps[s].isEnabled = false }
        }
        return out
    }

    /// The tracks that have a trig inside their length.
    public static func playing(_ pattern: RytmPattern) -> Set<Int> {
        Set(pattern.tracks.filter { track in track.steps.prefix(track.length).contains { $0.isEnabled } }.map(\.trackNumber))
    }

    /// What in this order of entries would weaken a set. Empty if nothing stands out.
    public static func review(_ entries: [(title: String, pattern: RytmPattern)]) -> [String] {
        var out: [String] = []
        let sounding = entries.map { playing($0.pattern) }
        for (i, entry) in entries.enumerated() where sounding[i].isEmpty {
            out.append("„\(entry.title)“ hat keine Trigs und bleibt stumm.")
        }
        for i in entries.indices.dropFirst() {
            let here = sounding[i], before = sounding[i - 1], name = "„\(entries[i].title)“"
            let jump = entries[i].pattern.bpm - entries[i - 1].pattern.bpm
            if abs(jump) > 4 { out.append("\(name): Tempo springt um \(Int(abs(jump).rounded())) BPM.") }
            let isDrop = !before.contains(kick) && here.contains(kick)
            let added = here.subtracting(before).count
            if !here.isEmpty && here == before && jump == 0 { out.append("\(name) klingt wie der Teil davor. Der Idee fehlen Spuren für diesen Schritt.") }
            if !isDrop && !before.isEmpty && added > 4 { out.append("\(name): \(added) neue Spuren auf einmal. Bring sie nacheinander.") }
            if !here.isEmpty && !before.isEmpty && !here.contains(kick) && !before.contains(kick) {
                out.append("\(name): zweiter Teil in Folge ohne Kick. Der Floor verliert den Halt.")
            }
        }
        if entries.count >= 4, let most = sounding.map(\.count).max(), most > 2 {
            if sounding[0].count == most { out.append("Der Einstieg ist schon so voll wie der Höhepunkt. Da ist kein Platz zum Aufbauen.") }
            if !sounding.dropFirst().contains(where: { !$0.isEmpty && !$0.contains(kick) }) {
                out.append("Kein Break ohne Kick: Dem Set fehlt der Moment, aus dem ein Drop entsteht.")
            }
        }
        return out
    }

    /// The rules an AI is given. People change them to their own way of playing.
    public static let rules = """
    Ein Live-Set erzählt einen Bogen: Intro, Aufbau, Groove, Break, Höhepunkt, Abbau, Ausklang.
    Eine Idee trägt das Set. Kit und Kernsounds bleiben, Spannung entsteht durch Dazunehmen und Wegnehmen.
    Pro Schritt ändert sich wenig, höchstens ein bis zwei neue Elemente, zu Beginn einer Phrase (16 oder 32 Takte).
    Vor dem Höhepunkt kommt ein Break ohne Kick. Der Drop bringt die Kick auf die Eins zurück.
    Tempo ändert sich kaum, höchstens wenige BPM.
    Lieber weniger Spuren mit Platz als alles gleichzeitig. Tiefen gehören der Kick und dem Bass.
    """
}
