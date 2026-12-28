import Foundation
import PulsrackKit

/// Supported AI Providers for the integrated Live-Act Hardware Co-Pilot.
enum AIProviderKind: String, CaseIterable, Codable, Identifiable {
    case gemini = "Google Gemini"
    case openai = "OpenAI"
    case anthropic = "Anthropic Claude"
    case ollama = "Local Ollama / LM Studio"

    var id: String { rawValue }

    var defaultModel: String {
        switch self {
        case .gemini: "gemini-2.5-flash"
        case .openai: "gpt-4o"
        case .anthropic: "claude-sonnet-4-5"
        case .ollama: "qwen2.5-coder:14b"
        }
    }

    var defaultEndpoint: String {
        switch self {
        case .gemini: "https://generativelanguage.googleapis.com/v1beta"
        case .openai: "https://api.openai.com/v1/chat/completions"
        case .anthropic: "https://api.anthropic.com/v1/messages"
        case .ollama: "http://127.0.0.1:11434/v1/chat/completions"
        }
    }

    var envKeyName: String {
        switch self {
        case .gemini: "GEMINI_API_KEY"
        case .openai: "OPENAI_API_KEY"
        case .anthropic: "ANTHROPIC_API_KEY"
        case .ollama: ""
        }
    }
}

struct AIChatTurn: Identifiable, Equatable {
    enum Role: String { case user, assistant, tool }
    let id = UUID()
    var role: Role
    var text: String
    var toolBadges: [String] = []
}

/// Built-in Multi-Provider AI Hardware Conductor driving BOTH Analog Rytm & Analog Four in real time.
@Observable
final class AICoPilotController {
    static let shared = AICoPilotController()

    var provider: AIProviderKind {
        didSet {
            UserDefaults.standard.set(provider.rawValue, forKey: "ai.provider")
            if modelName.isEmpty { modelName = provider.defaultModel }
            endpointURL = provider.defaultEndpoint
        }
    }
    var modelName: String {
        didSet { UserDefaults.standard.set(modelName, forKey: "ai.model.\(provider.rawValue)") }
    }
    var endpointURL: String {
        didSet { UserDefaults.standard.set(endpointURL, forKey: "ai.endpoint.\(provider.rawValue)") }
    }
    /// Kept in the keychain. A key from the environment is only used, never saved.
    var apiKey: String {
        didSet {
            guard !isLoadingKey, apiKey != oldValue else { return }
            keyProblem = Self.keys.save(apiKey, for: provider.rawValue) ? nil
                : "Der Schlüsselbund hat den API-Key nicht angenommen. Er gilt nur bis zum Beenden."
        }
    }
    private(set) var keyProblem: String?
    @ObservationIgnored private var isLoadingKey = false

    /// Tests and snapshots never touch the real keychain.
    private static let keys: APIKeys = Store.isOverridden ? APIKeys(vault: MemoryVault()) : APIKeys(vault: KeychainVault(service: "com.benjaminerk.pulsrack.api-keys"))

    private static func storedKey(for provider: AIProviderKind) -> String {
        if let key = keys.key(for: provider.rawValue, movingFrom: .standard) { return key }
        return provider.envKeyName.isEmpty ? "" : (ProcessInfo.processInfo.environment[provider.envKeyName] ?? "")
    }

    var isBusy: Bool = false
    var messages: [AIChatTurn] = [
        AIChatTurn(
            role: .assistant,
            text: "Bereit für Rytm + Analog Four Live-Steuerung. Nutze Schnell-Makros unten oder schreibe z. B.: „134 BPM Hypnotic Techno in F-Moll: Rytm Kick auf SY Raw, 5/16 Hats & Analog Four Dub-Chords“."
        ),
    ]

    private init() {
        let savedProv = AIProviderKind(rawValue: UserDefaults.standard.string(forKey: "ai.provider") ?? "") ?? .gemini
        self.provider = savedProv
        let savedModel = UserDefaults.standard.string(forKey: "ai.model.\(savedProv.rawValue)")
        self.modelName = (savedModel == "claude-sonnet-5-5" ? nil : savedModel) ?? savedProv.defaultModel
        self.endpointURL = UserDefaults.standard.string(forKey: "ai.endpoint.\(savedProv.rawValue)") ?? savedProv.defaultEndpoint
        self.apiKey = Self.storedKey(for: savedProv)
    }

    func switchProvider(_ next: AIProviderKind) {
        provider = next
        let savedModel = UserDefaults.standard.string(forKey: "ai.model.\(next.rawValue)")
        modelName = (savedModel == "claude-sonnet-5-5" ? nil : savedModel) ?? next.defaultModel
        endpointURL = UserDefaults.standard.string(forKey: "ai.endpoint.\(next.rawValue)") ?? next.defaultEndpoint
        isLoadingKey = true
        apiKey = Self.storedKey(for: next)
        isLoadingKey = false
        keyProblem = nil
    }

    /// Sends a natural-language prompt to the chosen LLM backend (or smart offline fallback if no API key/server is reachable) and executes structured hardware commands directly on `AppModel`.
    func sendPrompt(_ prompt: String, model: AppModel) {
        let trimmed = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !isBusy else { return }
        messages.append(AIChatTurn(role: .user, text: trimmed))
        isBusy = true

        let activeProvider = provider
        let activeModel = modelName
        let activeEndpoint = endpointURL
        let activeKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let brief = CoPilotBrief.text(request: trimmed, state: buildStudioContext(model: model),
                                      style: UserDefaults.standard.string(forKey: CoPilotBrief.styleKey) ?? "",
                                      examples: CoPilotBrief.examples(model: model),
                                      // Without the greeting and without the request just added.
                                      history: Array(messages.dropFirst().dropLast()), review: model.setReview)
        let system = Self.systemInstruction + "\n\nHow this artist plays a live set. Think in these terms:\n" + CoPilotBrief.rules

        Task {
            do {
                if activeProvider != .ollama && activeKey.isEmpty {
                    let offlineTurn = executeSmartLocalConductor(prompt: trimmed, model: model, notePrefix: "Offline-Dirigent (kein API-Key gesetzt — unter Einstellungen > AI hinterlegbar):")
                    messages.append(offlineTurn)
                    isBusy = false
                    return
                }
                let planJSON = try await queryProviderForActionPlan(
                    provider: activeProvider,
                    modelName: activeModel,
                    endpoint: activeEndpoint,
                    apiKey: activeKey,
                    system: system,
                    fullUser: brief
                )
                let turn = applyActionPlanJSON(planJSON, fallbackPrompt: trimmed, model: model)
                messages.append(turn)
            } catch {
                let fallback = executeSmartLocalConductor(
                    prompt: trimmed,
                    model: model,
                    notePrefix: "Lokale Live-Engine ausgeführt (\(error.localizedDescription)):"
                )
                messages.append(fallback)
            }
            isBusy = false
        }
    }

    private func buildStudioContext(model: AppModel) -> String {
        let rMachines = model.liveKit.tracks.map { "T\($0.trackNumber)(\($0.role.code))=\($0.machine.shortCode)" }.joined(separator: ", ")
        return """
        RigMode: \(model.rigMode.rawValue), BPM: \(Int(model.livePattern.bpm)), Key: \(model.musicalRoot.label) \(model.musicalScale.rawValue)
        Rytm Kit '\(model.liveKit.name)': [\(rMachines)]
        Analog Four Kit '\(model.liveA4Kit.name)', Polyphony=\(model.liveA4Kit.polyphonyAllocation)
        Available commands: \(AgentCommands.all.map(\.name).filter(CoPilotBrief.allowed.contains).joined(separator: ", "))
        """
    }

    private nonisolated static let systemInstruction = """
    You are the embedded Live-Act Hardware Conductor inside Pulsrack for Elektron Analog Rytm MKII (OS 1.70, 12 drum voices, 34 machines) and Elektron Analog Four MKII (4 analog synth voices + FX + CV).
    Respond ONLY with a single valid JSON object (no markdown fences) of the form:
    {
      "reply": "Short German studio confirmation of what you programmed on Rytm and Analog Four",
      "actions": [
        {"command": "tracks update", "args": {"track": "1", "machine": "SY Raw", "level": "116"}},
        {"command": "params set", "args": {"track": "1", "page": "filter", "param": "FRQ", "value": "76"}},
        {"command": "pattern generate", "args": {"bpm": "134", "groove": "techno", "track": "9", "pulses": "5", "steps": "16", "humanize": "true"}},
        {"command": "a4 flavor", "args": {"flavor": "Dub Chords", "root": "F", "scale": "Minor"}},
        {"command": "flavor roll", "args": {"flavor": "Subs"}}
      ]
    }
    Valid commands:
    - "tracks update": track (1..12), machine (BD Hard, BD Silky, SY Raw, SY Chip, SY Dual VCO, SD Natural,SD Acoustic, BD Acoustic, HH Lab, CP Classic, UT Noise, UT Impulse, etc.), level (0..127), mute (true/false), lock (true/false)
    - "params set": track (1..13), page (trig, synth, sample, filter, amp, lfo, delay, reverb, distortion, compressor), param (TUN, DEC, FRQ, RES, OVR, DEL, REV, DEP, etc.), value (int)
    - "flavor roll": flavor (Subs, Tonal, Snap, Dark, Dirty, Sparkle), swap-machines (true/false)
    - "pattern generate": bpm (60..220), groove (techno, electro, breakbeat, idm, house, boombap), track (1..12), pulses (0..64), steps (1..64), rotate (0..63), humanize (true/false)
    - "pattern steps": track (1..12), steps ("1,5,9,13"), clear-first (true/false), velocity (1..127), condition (100%, 50%, 1:2, FILL)
    - "a4 flavor": flavor (Acid 303, Dub Chords, Sub Bass, Berlin Lead, Warm Pad, FM Pluck), root (C, C#, D, D#, E, F, F#, G, G#, A, A#, B), scale (Minor, Phrygian, Dorian, Major, Chromatic)
    - "macros update": roll-scenes (true), roll-perf (true), scene (0..12), perf (1..12), depth (0..127), commit (true)
    - "snapshots morph": slot-a (1..12), slot-b (1..12), percent (0..100)
    - "kits new": title
    - "set build": title, arc ("classic": Intro, Aufbau, Groove, Break, Höhepunkt, Abbau, Ausklang; "waves": a long set of about 1580 bars in rising waves with breaks in bar blocks)
    - "set new": title (an empty setlist)
    - "set add": title, note (adds the current Kit and Pattern as the next entry; program them first)
    - "set show": no args
    To make a set, first program one strong idea, then use "set build". Use "set new" and "set add" only for a different arc.
    """

    private nonisolated func queryProviderForActionPlan(
        provider: AIProviderKind,
        modelName: String,
        endpoint: String,
        apiKey: String,
        system: String,
        fullUser: String
    ) async throws -> String {
        var request: URLRequest

        switch provider {
        case .gemini:
            let base = endpoint.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            guard let url = URL(string: "\(base)/models/\(modelName):generateContent") else {
                throw URLError(.badURL)
            }
            guard APIKeys.allowsTransport(to: url, hasAPIKey: !apiKey.isEmpty) else {
                throw NSError(domain: "AICoPilot", code: NSURLErrorAppTransportSecurityRequiresSecureConnection,
                              userInfo: [NSLocalizedDescriptionKey: "HTTPS erforderlich, wenn ein API-Key an einen entfernten Server gesendet wird."])
            }
            request = URLRequest(url: url)
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            // In a header, not in the address, where it could end up in logs.
            request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")
            let body: [String: Any] = [
                "systemInstruction": ["parts": [["text": system]]],
                "contents": [["role": "user", "parts": [["text": fullUser]]]],
                "generationConfig": ["responseMimeType": "application/json", "temperature": 0.4],
            ]
            request.httpBody = try JSONSerialization.data(withJSONObject: body)

        case .openai, .ollama:
            guard let url = URL(string: endpoint) else { throw URLError(.badURL) }
            guard APIKeys.allowsTransport(to: url, hasAPIKey: !apiKey.isEmpty) else {
                throw NSError(domain: "AICoPilot", code: NSURLErrorAppTransportSecurityRequiresSecureConnection,
                              userInfo: [NSLocalizedDescriptionKey: "HTTPS erforderlich, wenn ein API-Key an einen entfernten Server gesendet wird."])
            }
            request = URLRequest(url: url)
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            if !apiKey.isEmpty {
                request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
            }
            let body: [String: Any] = [
                "model": modelName,
                "messages": [
                    ["role": "system", "content": system],
                    ["role": "user", "content": fullUser],
                ],
                "temperature": 0.4,
            ]
            request.httpBody = try JSONSerialization.data(withJSONObject: body)

        case .anthropic:
            guard let url = URL(string: endpoint) else { throw URLError(.badURL) }
            guard APIKeys.allowsTransport(to: url, hasAPIKey: !apiKey.isEmpty) else {
                throw NSError(domain: "AICoPilot", code: NSURLErrorAppTransportSecurityRequiresSecureConnection,
                              userInfo: [NSLocalizedDescriptionKey: "HTTPS erforderlich, wenn ein API-Key an einen entfernten Server gesendet wird."])
            }
            request = URLRequest(url: url)
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
            request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
            let body: [String: Any] = [
                "model": modelName,
                "max_tokens": 4096,
                "system": system,
                "messages": [["role": "user", "content": fullUser]],
            ]
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
        }

        request.timeoutInterval = 25
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            let status = (response as? HTTPURLResponse)?.statusCode ?? -1
            throw NSError(domain: "AICoPilot", code: status, userInfo: [NSLocalizedDescriptionKey: "HTTP \(status)"])
        }

        guard let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw URLError(.cannotParseResponse)
        }

        switch provider {
        case .gemini:
            if let cands = obj["candidates"] as? [[String: Any]],
               let content = cands.first?["content"] as? [String: Any],
               let parts = content["parts"] as? [[String: Any]],
               let text = parts.first?["text"] as? String {
                return text
            }
        case .openai, .ollama:
            if let choices = obj["choices"] as? [[String: Any]],
               let msg = choices.first?["message"] as? [String: Any],
               let text = msg["content"] as? String {
                return text
            }
        case .anthropic:
            if let content = obj["content"] as? [[String: Any]],
               let text = content.first?["text"] as? String {
                return text
            }
        }
        throw URLError(.cannotParseResponse)
    }

    private func applyActionPlanJSON(_ rawText: String, fallbackPrompt: String, model: AppModel) -> AIChatTurn {
        let cleaned = rawText
            .replacingOccurrences(of: "```json", with: "")
            .replacingOccurrences(of: "```", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        guard let data = cleaned.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let actions = json["actions"] as? [[String: Any]] else {
            return executeSmartLocalConductor(prompt: fallbackPrompt, model: model, notePrefix: "")
        }

        let badges = run(actions, model: model)
        let reply = (json["reply"] as? String) ?? "Ausgeführt: \(badges.count) Hardware-Aktionen."
        return AIChatTurn(role: .assistant, text: reply, toolBadges: badges)
    }

    /// Runs what a model asked for, as far as it is allowed to.
    func run(_ actions: [[String: Any]], model: AppModel) -> [String] {
        var badges: [String] = []
        for act in actions {
            guard let name = act["command"] as? String,
                  let command = AgentCommands.all.first(where: { $0.name == name }) else { continue }
            guard CoPilotBrief.allowed.contains(name) else {
                badges.append("gesperrt: \(name)")
                continue
            }
            var args = (act["args"] as? [String: Any] ?? [:]).mapValues { "\($0)" }
            // Only the artist confirms.
            args["yes"] = nil
            if (try? command.run(Args(values: args), model)) != nil { badges.append(name) }
        }
        return badges
    }

    /// Deterministic offline Live-Act Conductor so natural prompts & stage macro buttons work even with zero internet!
    func executeSmartLocalConductor(prompt: String, model: AppModel, notePrefix: String) -> AIChatTurn {
        let lower = prompt.lowercased()
        var badges: [String] = []
        model.pushUndoSnapshot()

        // Parse BPM if mentioned (e.g. "134 bpm"). Applied after the genre block, because a groove sets its own tempo.
        var requestedBPM: Double?
        if let bpmMatch = lower.range(of: #"\b(9\d|1\d\d|200)\s*bpm\b"#, options: .regularExpression) {
            let digits = lower[bpmMatch].filter(\.isNumber)
            requestedBPM = Double(digits)
        }

        // Musical Root / Scale detection
        if lower.contains("phryg") { model.musicalScale = .phrygian; badges.append("Scale Phrygian") }
        else if lower.contains("moll") || lower.contains("minor") { model.musicalScale = .minor; badges.append("Scale Minor") }
        else if lower.contains("dorian") || lower.contains("dorisch") { model.musicalScale = .dorian; badges.append("Scale Dorian") }

        if lower.contains("f-moll") || lower.contains(" in f") { model.musicalRoot = .f }
        else if lower.contains("c-moll") || lower.contains(" in c") { model.musicalRoot = .c }
        else if lower.contains("g-moll") || lower.contains(" in g") { model.musicalRoot = .g }

        // Genre / Rytm + Analog Four programming
        if lower.contains("acid") || lower.contains("303") || lower.contains("electro") {
            model.selectedGroove = lower.contains("electro") ? .electro : .techno
            model.applySelectedGroove()
            model.setMachine(.syRaw, forTrack: 1)
            model.rollA4Flavor(.acid303)
            badges += ["Rytm Electro/Techno", "T1 SY Raw", "A4 Acid 303"]
        } else if lower.contains("dub") || lower.contains("chord") || lower.contains("dilla") {
            model.selectedGroove = lower.contains("dilla") ? .boomBap : .deepHouse
            model.applySelectedGroove()
            model.selectedFlavor = .dark
            model.rollSelectedFlavor()
            model.rollA4Flavor(.dubChord)
            model.humanizePattern()
            badges += ["Rytm Dark Flavor", "A4 Dub Chords", "Dilla Humanize"]
        } else if lower.contains("break") || lower.contains("idm") {
            model.selectedGroove = lower.contains("idm") ? .idm : .breakbeat
            model.applySelectedGroove()
            model.setMachine(.hhLab, forTrack: 9)
            model.rollA4Flavor(.fmPluck)
            badges += ["Breakbeat/IDM", "T9 HH Lab", "A4 FM Pluck"]
        } else if lower.contains("breakdown") || lower.contains("filter") {
            model.applyXYFilter(x: 0.35, y: 0.58)
            model.applyXYFX(x: 0.68, y: 0.74)
            badges += ["Filter Sweep", "Dub FX Throw"]
        } else {
            // Default hypnotic techno live setup across Rytm + A4
            model.selectedGroove = .techno
            model.applySelectedGroove()
            model.setMachine(.bdSilky, forTrack: 1)
            model.selectedFlavor = .subs
            model.rollSelectedFlavor()
            model.livePattern.tracks[8].euclideanPulses = 5
            model.livePattern.tracks[8].euclideanSteps = 16
            model.applyEuclideanToSelectedTrack()
            model.rollA4Flavor(.berlinLead)
            badges += ["Techno", "Subs Flavor", "CH 5/16 Euclid", "A4 Berlin Lead"]
        }

        if let requestedBPM {
            model.livePattern.bpm = requestedBPM
            model.liveA4Pattern.bpm = requestedBPM
            badges.append("BPM \(Int(requestedBPM))")
        }

        if lower.range(of: #"\bset\b.*bau|bau.*\bset\b"#, options: .regularExpression) != nil, model.buildSetFromCurrent(arc: lower.contains("welle") ? .waves : .classic) != nil {
            badges.append("Live-Set angelegt")
        }

        let summary = "\(notePrefix.isEmpty ? "" : notePrefix + " ")Rytm (\(model.liveKit.name)) & Analog Four (\(model.liveA4Kit.name)) in \(model.musicalRoot.label) \(model.musicalScale.rawValue) bei \(Int(model.livePattern.bpm)) BPM programmiert."
        return AIChatTurn(role: .assistant, text: summary, toolBadges: badges)
    }
}
