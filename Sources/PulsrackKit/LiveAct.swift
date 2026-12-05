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
    /// How long the part lasts, if the arc says.
    public var bars: Int? = nil

    public init(name: String, energy: Int, tracks: Set<Int>, bpmOffset: Double, note: String, bars: Int? = nil) {
        self.name = name
        self.energy = energy
        self.tracks = tracks
        self.bpmOffset = bpmOffset
        self.note = note
        self.bars = bars
    }
}

/// The shapes a set can be built in.
public enum LiveArcKind: String, CaseIterable, Sendable {
    case classic, waves

    public var title: String {
        switch self {
        case .classic: "Ein Bogen"
        case .waves: "Wellen"
        }
    }

    public var phases: [LivePhase] { self == .classic ? LiveArc.phases : LiveArc.waves }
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

    private static func part(_ name: String, _ energy: Int, _ bars: Int, _ tracks: Set<Int>, _ note: String) -> LivePhase {
        LivePhase(name: name, energy: energy, tracks: tracks, bpmOffset: 0, note: note, bars: bars)
    }

    /// A long set in waves, each landing a bit higher: one steady tempo, breaks in blocks of bars, the peak at
    /// about three quarters. The proportions come from measuring a 50 minute hardware live set.
    public static let waves: [LivePhase] = [
        part("Anfang", 1, 64, [1, 9], "Kick und Hat. Nichts überstürzen."),
        part("Aufschichten", 2, 112, [1, 9, 6, 3], "Alle 32 Takte höchstens eine Sache dazu."),
        part("Erster Groove", 2, 192, [1, 9, 6, 3, 4], "Die Kick bleibt durch. Bewegung nur über Filter und kleine Mutes."),
        part("Erster Break", 2, 24, [3, 4, 7], "Zum ersten Mal die Kick raus."),
        part("Welle 2", 3, 104, [1, 9, 6, 3, 4, 10], "Offene Hat dazu, der Groove landet höher als vorher."),
        part("Kurzer Break", 2, 8, [9, 10, 4, 7], "Nur acht Takte, dann mit mehr Druck zurück."),
        part("Welle 3", 3, 48, [1, 9, 6, 4, 10, 2], "Kurz und direkt."),
        part("Break lang", 2, 32, [4, 7, 12, 3], "32 Takte Raum. Effekte aufziehen."),
        part("Zwischenspiel", 3, 32, [1, 9, 6, 12, 3], "Kick kurz zurück, noch nicht alles zeigen."),
        part("Dunkler Break", 1, 32, [6, 7], "Filter zu. Es wird eng und dunkel."),
        part("Öffnen", 3, 64, [1, 9, 10, 6, 7, 3], "Filter und Höhen langsam auf, in den letzten 32 Takten ganz offen und grell."),
        part("Schnitt", 3, 4, [10, 11, 4], "Bass weg, wenige Takte. Höhen vor der Eins zurücknehmen."),
        part("Drop", 4, 80, [1, 2, 4, 6, 9, 10, 5], "Lauter, aber wieder dunkler: Der Druck kommt von unten."),
        part("Atempause", 3, 24, [4, 7, 8, 12], "Kick raus, Spannung halten."),
        part("Lange Welle", 4, 216, [1, 2, 4, 6, 9, 10, 5, 12], "Der Kern des Sets. In Ruhe variieren."),
        part("Break 16", 3, 16, [10, 12, 8, 4], "16 Takte, dann weiter."),
        part("Anlauf", 4, 64, [1, 2, 4, 6, 9, 10, 8], "Druck sammeln, noch Platz lassen."),
        part("Abtauchen", 2, 8, [7, 8], "Acht Takte dunkel."),
        part("Spitze", 5, 120, Set(1...12), "Jetzt alles. Hier ist es am lautesten."),
        part("Break in der Spitze", 3, 32, [2, 4, 7, 8, 11, 12], "32 Takte ohne Kick, mitten im Höhepunkt."),
        part("Spitze zurück", 5, 96, Set(1...11), "Die Eins wieder mit voller Wucht."),
        part("Alles weg", 2, 8, [4, 10, 11], "Der härteste Schnitt: kein Bass."),
        part("Nachbrenner", 4, 80, [1, 2, 4, 6, 9, 10, 5], "Ein Stück leiser als die Spitze, weiter treiben."),
        part("Letzter Break", 2, 48, [3, 7, 8, 12], "Der längste Break. Abschied vorbereiten."),
        part("Finale", 3, 72, [1, 2, 4, 9, 10], "Noch einmal die Kick, dann hart beenden."),
    ]

    /// The note of each phase, with its length and start time at `bpm` where the arc gives lengths.
    public static func stageNotes(_ phases: [LivePhase], bpm: Double) -> [String] {
        var start = 0
        return phases.map { phase in
            guard let bars = phase.bars, bpm > 0 else { return phase.note }
            let seconds = Int((Double(start) * 240 / bpm).rounded())
            start += bars
            return "\(bars) Takte, ab \(seconds / 60):\(String(format: "%02d", seconds % 60)). \(phase.note)"
        }
    }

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
    /// `four` says per entry what the Analog Four plays; a change there is a change too.
    public static func review(_ entries: [(title: String, pattern: RytmPattern)], four: [A4Pattern?] = []) -> [String] {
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
            let fourMoves = four.indices.contains(i) && four[i]?.tracks != four[i - 1]?.tracks
            if !here.isEmpty && here == before && jump == 0 && !fourMoves { out.append("\(name) klingt wie der Teil davor. Der Idee fehlen Spuren für diesen Schritt.") }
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
    Lange Sets laufen in Wellen, jede landet etwas höher. Breaks dauern 8, 16, 32 oder 48 Takte, die Spitze liegt bei etwa drei Vierteln.
    Lieber weniger Spuren mit Platz als alles gleichzeitig. Tiefen gehören der Kick und dem Bass.
    """
}
