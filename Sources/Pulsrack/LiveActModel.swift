import SwiftData
import SwiftUI
import PulsrackKit

extension AppModel {
    /// A new setlist that takes the current Kit and Pattern through the whole arc. Existing sets stay.
    @discardableResult
    func buildSetFromCurrent(title: String? = nil, arc: LiveArcKind = .classic) -> SetlistDocument? {
        let base = livePattern
        guard !LiveArc.playing(base).isEmpty else {
            statusMessage = "Das Pattern hat noch keine Trigs. Baue zuerst eine Idee, aus der das Set entsteht."
            return nil
        }
        let phases = arc.phases
        let entries = zip(phases, LiveArc.stageNotes(phases, bpm: base.bpm)).map { phase, note in
            SetEntry(title: phase.name, note: note, kit: liveKit, pattern: LiveArc.pattern(base, for: phase))
        }
        let list = createSetlist()
        list.title = KitTitle.clean(title ?? "", fallback: arc == .classic ? "Live-Set \(liveKit.name)" : "\(arc.title) \(liveKit.name)")
        list.entries = entries
        saveLibrary()
        setEntrySelection = entries.first?.id
        statusMessage = "„\(list.title)“ mit \(entries.count) Teilen angelegt"
        return list
    }

    /// A show for both instruments: the Rytm from the current Kit and Pattern, the Four generated in the current key.
    @discardableResult
    func buildShowFromCurrent(title: String? = nil, minutes: Double = 80) -> SetlistDocument? {
        let base = livePattern
        guard !LiveArc.playing(base).isEmpty else {
            statusMessage = "Das Pattern hat noch keine Trigs. Baue zuerst eine Idee, aus der die Show entsteht."
            return nil
        }
        let parts = LiveShow.parts(minutes: minutes)
        let fourKit = LiveShow.fourKit(root: musicalRoot)
        var start = 0.0
        let entries = parts.map { part in
            let phase = LivePhase(name: part.name, energy: part.energy, tracks: part.drums, bpmOffset: 0, note: part.goal)
            var pattern = LiveArc.pattern(base, for: phase)
            pattern.bpm = part.bpm
            let at = Int(start.rounded())
            start += Double(part.bars) * 240 / part.bpm
            let head = "Phase \(part.phase) · \(part.bars) Takte · ab \(at / 60):\(String(format: "%02d", at % 60))"
            return SetEntry(a4Kit: fourKit, a4Pattern: LiveShow.fourPattern(for: part, root: musicalRoot, scale: musicalScale, base: base),
                            bars: part.bars, title: part.name, note: "\(head)\n\(part.notes)", kit: liveKit, pattern: pattern)
        }
        let list = createSetlist()
        let total = Int(LiveShow.minutes(parts).rounded())
        list.title = KitTitle.clean(title ?? "", fallback: "Show \(total) min \(liveKit.name)")
        list.entries = entries
        saveLibrary()
        setEntrySelection = entries.first?.id
        let conflicts = LiveShow.voiceConflicts(base)
        statusMessage = "„\(list.title)“ mit \(entries.count) Teilen angelegt" + (conflicts.isEmpty ? "" : ". Achtung: \(conflicts[0])")
        return list
    }

    var setReview: [String] {
        Self.review(activeSetlist?.entries ?? [])
    }

    static func review(_ entries: [SetEntry]) -> [String] {
        LiveArc.review(entries.map { ($0.title, $0.pattern) }, four: entries.map(\.a4Pattern))
    }
}

/// What the co-pilot is told beyond the current request.
enum CoPilotBrief {
    static let rulesKey = "ai.liveRules"
    static let styleKey = "ai.style"
    private static let turnsRemembered = 8

    static var rules: String {
        let own = UserDefaults.standard.string(forKey: rulesKey) ?? ""
        return own.isEmpty ? LiveArc.rules : own
    }

    /// The commands a model may call. Nothing that deletes, reads or writes files, or sends to a device.
    static let allowed: Set<String> = [
        "tracks update", "params set", "flavor roll", "pattern generate", "pattern steps", "a4 flavor",
        "macros update", "snapshots morph", "kits new", "kits duplicate", "set new", "set add", "set build", "set show",
    ]

    static func text(request: String, state: String, style: String, examples: [String], history: [AIChatTurn], review: [String]) -> String {
        var parts = ["Current Studio State:\n" + state]
        if !style.isEmpty { parts.append("The artist's own style, follow it:\n" + style) }
        if !examples.isEmpty { parts.append("Kits the artist rates highly, as a reference for taste:\n" + examples.joined(separator: "\n")) }
        if !review.isEmpty { parts.append("Weak spots in the current setlist:\n" + review.joined(separator: "\n")) }
        let recent = history.suffix(turnsRemembered)
        if !recent.isEmpty {
            parts.append("Conversation so far:\n" + recent.map { "\($0.role == .user ? "Artist" : "You"): \($0.text.prefix(600))" }.joined(separator: "\n"))
        }
        parts.append("User Request:\n" + request)
        return parts.joined(separator: "\n\n")
    }

    static func examples(model: AppModel) -> [String] {
        let all = (try? model.container.mainContext.fetch(FetchDescriptor<KitDocument>(sortBy: [SortDescriptor(\.updatedAt, order: .reverse)]))) ?? []
        return all.filter { $0.isFavorite || $0.rating >= 4 }
            .sorted { $0.rating > $1.rating }
            .prefix(5)
            .map { "'\($0.title)'\($0.tags.isEmpty ? "" : " [\($0.tags)]"): \($0.summary)" }
    }
}

struct CoPilotBriefSettings: View {
    @AppStorage(CoPilotBrief.styleKey) private var style = ""
    @AppStorage(CoPilotBrief.rulesKey) private var rules = ""

    var body: some View {
        Section {
            field("Dein Stil", text: $style, prompt: "z. B. 134–138 BPM, Kick vorn, dunkle Hats, wenig Hall", lines: 2...3)
            field("Deine Live-Regeln", text: Binding(get: { rules.isEmpty ? LiveArc.rules : rules }, set: { rules = $0 == LiveArc.rules ? "" : $0 }),
                  prompt: "", lines: 6...12)
            Button("Regeln zurücksetzen") { rules = "" }
                .disabled(rules.isEmpty)
        } header: {
            Text("So spielst du")
        } footer: {
            Text("Stil, Regeln, deine bestbewerteten Kits (Namen, Tags, Maschinen) und der letzte Gesprächsverlauf gehen mit jeder Anfrage an den gewählten Anbieter.")
        }
    }

    /// Long text reads from the left, under its name.
    private func field(_ title: String, text: Binding<String>, prompt: String, lines: ClosedRange<Int>) -> some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            Text(title)
            TextField(title, text: text, prompt: Text(prompt), axis: .vertical)
                .labelsHidden()
                .multilineTextAlignment(.leading)
                .lineLimit(lines)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

extension SetEntry {
    /// What to switch on and off when moving from `before` to this entry.
    func changes(after before: SetEntry) -> String {
        LiveShow.changes(drums: (LiveArc.playing(before.pattern), LiveArc.playing(pattern)),
                         voices: (before.a4Pattern.map(LiveShow.playingVoices) ?? [], a4Pattern.map(LiveShow.playingVoices) ?? []))
    }
}
