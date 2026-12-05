import SwiftUI
import PulsrackKit

/// The lock and the device search at the top of Settings > MIDI & Gerät.
struct DeviceSettings: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model

        Section("Schutz der Geräte") {
            Toggle("Nur Lesen", isOn: $model.midiReadOnly)
            Text(model.midiReadOnly
                 ? "Pulsrack fragt Geräte nur ab. Regler, Pads, Transport und Senden bleiben ohne Wirkung am Gerät."
                 : "Pulsrack darf senden. Vor jedem Dump wird der alte Stand gelesen und gesichert.")
                .font(.studio)
                .foregroundStyle(.secondary)
        }

        Section("Geräte erkennen") {
            if let devices = model.discoveredDevices {
                if devices.isEmpty {
                    Text("Keine Elektron-Anschlüsse gefunden.")
                        .foregroundStyle(.secondary)
                }
                ForEach(devices) { device in
                    DeviceRow(device: device)
                }
            }
            HStack {
                Text("Fragt nur an Elektron-Anschlüssen nach Modell und OS-Version.")
                    .font(.studio)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Geräte erkennen") { model.discoverDevices() }
                    .controlSize(.small)
                    .disabled(model.isDiscovering || model.isSysExBusy)
            }
        }
    }
}

private struct DeviceRow: View {
    @Environment(AppModel.self) private var model
    let device: DiscoveredDevice

    var body: some View {
        LabeledContent {
            if device.isConfirmed, device.kind != .other {
                Button("Anschlüsse übernehmen") { model.useDevice(device) }
                    .controlSize(.small)
            }
        } label: {
            Label(device.name ?? device.portName, systemImage: device.isConfirmed ? "checkmark.seal.fill" : "questionmark.circle")
            Text(detail)
        }
    }

    private var detail: String {
        guard device.isConfirmed else { return "Keine Antwort. Nur am Anschlussnamen vermutet, nicht bestätigt." }
        let version = device.osVersion.map { "OS \($0)" } ?? "OS unbekannt"
        return "\(version) · \(FirmwareSupport.of(device.kind, version: device.osVersion).text)"
    }
}

struct DeviceCommands: Commands {
    let model: AppModel
    @Environment(\.openSettings) private var openSettings

    var body: some Commands {
        CommandMenu("Geräte") {
            Toggle("Nur Lesen", isOn: Bindable(model).midiReadOnly)
                .keyboardShortcut("w", modifiers: [.command, .option])
            Button("Geräte erkennen") {
                model.settingsTab = .midi
                openSettings()
                model.discoverDevices()
            }
            .keyboardShortcut("e", modifiers: [.command, .option])
        }
    }
}
