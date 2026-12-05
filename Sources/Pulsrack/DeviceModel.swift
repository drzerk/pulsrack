import Foundation
import PulsrackKit

/// "Nur Lesen" and asking the connected instruments who they are.
extension AppModel {
    static let readOnlyKey = "midi.readOnly"

    /// On unless the user turned it off. Test runs with their own store always start locked.
    static var storedReadOnly: Bool {
        Store.isOverridden ? true : UserDefaults.standard.object(forKey: readOnlyKey) as? Bool ?? true
    }

    static let readOnlyRefusal = "„Nur Lesen“ ist an. Nichts gesendet. Ausschalten: ⌥⌘W oder Einstellungen > MIDI & Gerät."

    /// False, with the reason in the status line, while nothing may be written.
    var mayWrite: Bool {
        if midiReadOnly { statusMessage = Self.readOnlyRefusal }
        return !midiReadOnly
    }

    /// A named, confirmed Rytm with a newer OS may still be read; its dump layout is unverified for writes.
    var mayWriteRytmDump: Bool {
        guard mayWrite else { return false }
        let device = discoveredDevices?.first(where: {
            $0.kind == .rytm && $0.isConfirmed && $0.outputID == midiProfile.selectedOutputID
        })
        if midiOutputs.contains(where: { $0.id == midiProfile.selectedOutputID && ElektronDeviceKind.guess(portName: $0.name) == .rytm }),
           device?.osVersion == nil {
            statusMessage = "Rytm zuerst mit „Geräte erkennen“ bestätigen. Nichts gesendet."
            return false
        }
        if let device, !FirmwareSupport.of(.rytm, version: device.osVersion).allowsDumpWrite {
            statusMessage = "Rytm OS \(device.osVersion ?? "unbekannt") ist für Dump-Schreiben ungeprüft. Nichts gesendet."
            return false
        }
        return true
    }

    func readOnlyChanged() {
        let on = midiReadOnly
        if !Store.isOverridden { UserDefaults.standard.set(on, forKey: Self.readOnlyKey) }
        onTransport { model in
            // Stop and end the clock while that may still be sent.
            if model.midiReadOnly { await model.transport.halt() }
            await RytmMIDIService.shared.setReadOnly(model.midiReadOnly)
            await model.applyTransport()
        }
        statusMessage = on
            ? "„Nur Lesen“ an: Pulsrack fragt nur ab und ändert nichts an den Geräten."
            : "„Nur Lesen“ aus: Pulsrack darf an die Geräte senden."
    }

    var hardwareProfileURL: URL { Store.url.deletingLastPathComponent().appending(path: "hardware-profile.json") }

    func discoverDevices() {
        // Never on real ports from a test run.
        guard !Store.isOverridden else { return }
        Task {
            await discover(inputs: await RytmMIDIService.shared.availableInputs(),
                           outputs: await RytmMIDIService.shared.availableOutputs()) {
                await RytmMIDIService.shared.ask($0, pair: $1, accept: $2)
            }
        }
    }

    func discover(inputs: [MIDIEndpointDescriptor], outputs: [MIDIEndpointDescriptor], ask: ElektronAsk) async {
        guard !isDiscovering else { return }
        guard !isSysExBusy else {
            statusMessage = "Es läuft gerade eine Übertragung. Suche danach noch einmal."
            return
        }
        isDiscovering = true
        isSysExBusy = true
        defer { isDiscovering = false; isSysExBusy = false }
        statusMessage = "Suche Elektron-Geräte…"
        let found = await DeviceDiscovery.run(MIDIPortPair.elektron(inputs: inputs, outputs: outputs), ask: ask)
        discoveredDevices = found
        let confirmed = found.filter(\.isConfirmed).count
        statusMessage = found.isEmpty
            ? "Keine Elektron-Anschlüsse gefunden. Ist das Gerät per USB verbunden und eingeschaltet?"
            : "\(confirmed) von \(found.count) Elektron-Anschlüssen haben geantwortet."
        do {
            let profile = HardwareProfile(checkedAt: .now, devices: found)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            encoder.dateEncodingStrategy = .iso8601
            try encoder.encode(profile).write(to: hardwareProfileURL, options: .atomic)
        } catch {
            statusMessage += " Das Geräteprofil konnte nicht gespeichert werden: \(error.localizedDescription)"
        }
    }

    /// Takes a found device's ports as the ones Pulsrack uses for that instrument.
    func useDevice(_ device: DiscoveredDevice) {
        switch device.kind {
        case .rytm:
            midiProfile.selectedOutputID = device.outputID
            midiProfile.selectedInputID = device.inputID
            if let id = device.deviceID { midiProfile.hardwareModel = id == 8 ? .mk1 : .mk2 }
        case .four:
            a4MIDIOutputID = device.outputID
        case .other:
            return
        }
        statusMessage = "\(device.name ?? device.portName): Anschlüsse übernommen"
    }
}

struct HardwareProfile: Codable {
    var checkedAt: Date
    var devices: [DiscoveredDevice]
}
