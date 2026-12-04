import Foundation
import SwiftData
import PulsrackKit

/// Earlier states of Kits and Patterns.
extension AppModel {
    private static let versionsPerSubject = 100

    private static func encoded(_ value: some Encodable) -> Data? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return try? encoder.encode(value)
    }

    func versions(of subject: UUID? = nil) -> [VersionDocument] {
        let all = (try? container.mainContext.fetch(FetchDescriptor<VersionDocument>(sortBy: [SortDescriptor(\.createdAt, order: .reverse)]))) ?? []
        guard let subject else { return all }
        return all.filter { $0.subjectID == subject }
    }

    @discardableResult
    func keepVersion(kit: RytmKit, reason: String) -> Bool {
        keep(subject: kit.id, isPattern: false, title: kit.name, reason: reason, payload: Self.encoded(kit))
    }

    @discardableResult
    func keepVersion(pattern: RytmPattern, reason: String) -> Bool {
        keep(subject: pattern.id, isPattern: true, title: pattern.name, reason: reason, payload: Self.encoded(pattern))
    }

    func keepVersions(reason: String) {
        keepVersion(kit: liveKit, reason: reason)
        keepVersion(pattern: livePattern, reason: reason)
    }

    private func keep(subject: UUID, isPattern: Bool, title: String, reason: String, payload: Data?) -> Bool {
        guard let payload else { return false }
        let earlier = versions(of: subject).filter { $0.isPattern == isPattern }
        guard earlier.first?.payloadJSON != payload else { return false }
        let context = container.mainContext
        context.insert(VersionDocument(subjectID: subject, isPattern: isPattern, title: title, reason: reason, payload: payload))
        for old in earlier.dropFirst(Self.versionsPerSubject - 1) { context.delete(old) }
        do { try context.save() } catch { statusMessage = "Version konnte nicht gesichert werden: \(error.localizedDescription)" }
        return true
    }

    /// Brings back a whole version, or one track of a Kit version. What is there now becomes a version first.
    func restore(_ version: VersionDocument, track: Int? = nil) {
        if let kit = version.kit {
            guard !liveKit.isLocked else { statusMessage = "Das Kit ist gesperrt. Nichts geändert."; return }
            keepVersion(kit: liveKit, reason: "Vor dem Zurückholen")
            pushUndoSnapshot()
            if let track {
                liveKit = KitDiff.restoring(track: track, from: kit, into: liveKit)
                statusMessage = track == 13 ? "Effekte zurückgeholt" : "Spur \(track) zurückgeholt"
            } else {
                if liveKit.id != kit.id { selectedKitDocID = nil }
                liveKit = kit
                statusMessage = "Kit „\(kit.name)“ zurückgeholt"
            }
            persistActiveKitIfBound()
        } else if let pattern = version.pattern {
            keepVersion(pattern: livePattern, reason: "Vor dem Zurückholen")
            pushUndoSnapshot()
            livePattern = pattern
            statusMessage = "Pattern „\(pattern.name)“ zurückgeholt"
        }
    }
}
