import SwiftData
import SwiftUI
import ColliderKit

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
                HStack {
                    Text("VERSIONS · \(shown.count)").font(.studio.weight(.heavy).monospacedDigit())
                    Spacer()
                    Toggle("All Kits and Patterns", isOn: $model.historyAllSubjects).toggleStyle(.checkbox)
                    Button("Keep Version Now") {
                        model.keepVersions(reason: "Kept by hand")
                        model.statusMessage = "Version kept"
                    }
                }
                .controlSize(.small)
                .padding(Space.sm)
                .background(StudioSurface.cardHeader)
                if shown.isEmpty {
                    ContentUnavailableView("No Versions Yet", systemImage: "clock.arrow.circlepath",
                                           description: Text("Collider keeps one every minute while you work, before loading from the Rytm and when you quit."))
                        .frame(maxHeight: .infinity)
                } else {
                    Table(shown, selection: $model.historySelection) {
                        TableColumn("When") { Text($0.createdAt.formatted(date: .abbreviated, time: .standard)).monospacedDigit() }
                        TableColumn("Name") { Text($0.title).fontWeight(.semibold) }
                        TableColumn("Kind") { Text($0.isPattern ? "Pattern" : "Kit") }.width(64)
                        TableColumn("Why") { Text($0.reason).foregroundStyle(.secondary) }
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
    }

    @ViewBuilder
    private var detail: some View {
        if let version = selected {
            let changes = changes(since: version)
            VStack(alignment: .leading, spacing: Space.sm) {
                Text(version.title).font(.headline)
                Text(changes.isEmpty ? "Same as now." : "\(changes.count) differences. Left: this version. Right: now.")
                    .font(.studio).foregroundStyle(.secondary)
                Button(version.isPattern ? "Restore This Pattern" : "Restore This Kit") { model.restore(version) }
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
                                    Button("Restore Only This") { model.restore(version, track: track) }.controlSize(.mini)
                                }
                            }
                        }
                    }
                }
                .scrollContentBackground(.hidden)
            }
        } else {
            ContentUnavailableView("Pick a Version", systemImage: "arrow.uturn.backward",
                                   description: Text("See what changed since, and bring back all of it or a single track."))
                .frame(maxHeight: .infinity)
        }
    }

    private func title(of track: Int) -> String {
        switch track {
        case 0: "General"
        case 13: "Effects"
        default: "Track \(track) \(model.liveKit.tracks[track - 1].role.code)"
        }
    }

    /// From the version to what is on screen now.
    private func changes(since version: VersionDocument) -> [Change] {
        if let kit = version.kit { return KitDiff.changes(from: kit, to: model.liveKit) }
        if let pattern = version.pattern { return KitDiff.changes(from: pattern, to: model.livePattern) }
        return []
    }
}
