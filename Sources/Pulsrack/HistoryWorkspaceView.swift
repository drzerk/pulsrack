import SwiftData
import SwiftUI
import PulsrackKit

// MARK: - History: earlier states, what changed since, and the way back

struct HistoryWorkspaceView: View {
    @Environment(AppModel.self) private var model
    @Query(sort: \VersionDocument.createdAt, order: .reverse) private var versions: [VersionDocument]

    private var shown: [VersionDocument] {
        model.historyAllSubjects ? versions : versions.filter { $0.subjectID == model.liveKit.id || $0.subjectID == model.livePattern.id }
    }

    private var selected: VersionDocument? { versions.first { $0.persistentModelID == model.historySelection } }

    var body: some View {
        @Bindable var model = model
        HStack(spacing: Space.xs) {
            VStack(spacing: 0) {
                sends
                HStack {
                    Text("VERSIONEN · \(shown.count)").font(.studio.weight(.heavy).monospacedDigit())
                    Spacer()
                    Toggle("Alle Kits und Patterns", isOn: $model.historyAllSubjects).toggleStyle(.checkbox)
                    Button("Version jetzt sichern") {
                        model.keepVersions(reason: "Von Hand gesichert")
                        model.statusMessage = "Version gesichert"
                    }
                }
                .controlSize(.small)
                .padding(Space.sm)
                .background(StudioSurface.cardHeader)
                if shown.isEmpty {
                    ContentUnavailableView("No Versions Yet", systemImage: "clock.arrow.circlepath",
                                           description: Text("Pulsrack sichert beim Arbeiten jede Minute eine, vor dem Laden vom Rytm und beim Beenden."))
                        .frame(maxHeight: .infinity)
                } else {
                    Table(shown, selection: $model.historySelection) {
                        TableColumn("Wann") { Text($0.createdAt.formatted(date: .abbreviated, time: .standard)).monospacedDigit() }
                        TableColumn("Name") { Text($0.title).fontWeight(.semibold) }
                        TableColumn("Art") { Text($0.isPattern ? "Pattern" : "Kit") }.width(64)
                        TableColumn("Anlass") { Text($0.reason).foregroundStyle(.secondary) }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(StudioSurface.card)
            .gridProbe("history-list", area: "history-page", edge: nil)

            detail
                .padding(Space.sm)
                .frame(width: 440)
                .frame(maxHeight: .infinity, alignment: .top)
                .background(StudioSurface.card)
        }
        .padding(Space.sm)
        .gridArea("history-page", inset: Space.sm)
        .onAppear { model.loadSendRecords() }
    }

    @ViewBuilder
    private var sends: some View {
        if !model.sendRecords.isEmpty {
            Text("AN DEN RYTM GESENDET · \(model.sendRecords.count)")
                .font(.studio.weight(.heavy).monospacedDigit())
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(Space.sm)
                .background(StudioSurface.cardHeader)
            Table(model.sendRecords) {
                TableColumn("Wann") { Text($0.date.formatted(date: .abbreviated, time: .standard)).monospacedDigit() }
                TableColumn("Art") { Text(ElektronSysEx.Object(rawValue: $0.object)?.title ?? "?") }.width(64)
                TableColumn("Ergebnis") { Text(result($0.outcome)).foregroundStyle(.secondary) }
                TableColumn("") { record in
                    Button("Zurückholen") { model.undoSend(record) }
                        .controlSize(.mini)
                        .disabled(model.isSysExBusy || !FileManager.default.fileExists(atPath: model.backupURL(of: record).path))
                }
                .width(96)
            }
            .frame(height: 140)
        }
    }

    private func result(_ outcome: VerifiedWrite.Outcome) -> String {
        switch outcome {
        case .verified: "Geprüft"
        case .sendFailed: "Nicht gesendet"
        case .unverified: "Nicht geprüft"
        case .restored: "Zurückgeschrieben"
        case .restoreFailed, .notRestored: "Unklar"
        }
    }

    @ViewBuilder
    private var detail: some View {
        if let version = selected {
            let changes = changes(since: version)
            VStack(alignment: .leading, spacing: Space.sm) {
                Text(version.title).font(.headline)
                Text(changes.isEmpty ? "Wie jetzt." : "\(changes.count) Unterschiede. Links: diese Version. Rechts: jetzt.")
                    .font(.studio).foregroundStyle(.secondary)
                Button(version.isPattern ? "Dieses Pattern zurückholen" : "Dieses Kit zurückholen") { model.restore(version) }
                    .buttonStyle(.borderedProminent)
                    .disabled(changes.isEmpty)
                List {
                    ForEach(Array(Set(changes.map(\.track))).sorted(), id: \.self) { track in
                        Section {
                            ForEach(changes.filter { $0.track == track }) { change in
                                HStack {
                                    Text("\(change.area) \(change.name)").lineLimit(1)
                                    Spacer()
                                    Text("\(change.before) → \(change.after)").monospacedDigit().foregroundStyle(.secondary)
                                }
                                .font(.studio)
                            }
                        } header: {
                            HStack {
                                Text(title(of: track))
                                Spacer()
                                if !version.isPattern && track > 0 {
                                    Button("Nur dies zurückholen") { model.restore(version, track: track) }.controlSize(.mini)
                                }
                            }
                        }
                    }
                }
                .scrollContentBackground(.hidden)
            }
        } else {
            ContentUnavailableView("Pick a Version", systemImage: "arrow.uturn.backward",
                                   description: Text("Sieh, was sich seither geändert hat, und hole alles oder eine einzelne Spur zurück."))
                .frame(maxHeight: .infinity)
        }
    }

    private func title(of track: Int) -> String {
        switch track {
        case 0: "Allgemein"
        case 13: "Effekte"
        default: "Spur \(track) \(model.liveKit.tracks[track - 1].role.code)"
        }
    }

    /// From the version to what is on screen now.
    private func changes(since version: VersionDocument) -> [Change] {
        if let kit = version.kit { return KitDiff.changes(from: kit, to: model.liveKit) }
        if let pattern = version.pattern { return KitDiff.changes(from: pattern, to: model.livePattern) }
        return []
    }
}
