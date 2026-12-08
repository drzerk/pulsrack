# Geräteerkennung

## Rechner (2026-12-05)

macOS 26.7.3, x86_64 · Swift 6.3.2 · Python 3.15.2 · Node 24.22.1 · Ableton Live 12 Suite · Elektron Transfer 1.10.3 · Overbridge 2.26.10 (`/Applications/Elektron/`).

An diesem Tag waren **keine MIDI-Anschlüsse** und kein Elektron-Gerät am USB zu sehen. Audio-Interfaces wurden nicht erfasst.

## So funktioniert die Erkennung

Menü Geräte > Geräte erkennen (⌥⌘E), Einstellungen > MIDI & Gerät, oder `pulsrack midi discover`, danach `pulsrack midi status --json`.

1. Nur Anschlüsse, deren Name nach Elektron aussieht und die Ein- und Ausgang haben.
2. Zwei Lesefragen: Gerät (Typ 0x01), OS-Version (Typ 0x02). Undokumentiert, nach Elektroid.
3. Antwortet das Gerät: bestätigt. Sonst: nur am Namen vermutet.
4. Ergebnis in `~/Library/Application Support/Pulsrack/hardware-profile.json`.

Über DIN an einem Interface wie dem mioXL tragen die Anschlüsse nicht den Gerätenamen; solche Anschlüsse werden nicht befragt.

## Stand der Prüfung

| Prüfung | Art |
|---|---|
| Verpackung, Anfragen, Antworten, stumme Anschlüsse | simuliert (Unit-Tests, Selbsttest) |
| „Nur Lesen“ lässt nur Anfragen durch | Unit-Tests, ohne Gerät |
| Antwort eines echten Analog Four MKII | **bestätigt an Hardware** |
| Antwort eines echten Rytm MKII (OS 1.72) | **bestätigt an Hardware** |
| Kit aus dem Rytm-Arbeitsspeicher lesen | **bestätigt an Hardware** |
| Pattern aus dem Rytm-Arbeitsspeicher lesen | **bestätigt an Hardware** |
| Kit in den Rytm-Arbeitsspeicher schreiben und zurücklesen | **bestätigt an Hardware** |
| Pattern in den Rytm-Arbeitsspeicher schreiben und zurücklesen | **bestätigt an Hardware** |
| Clock 120 BPM, Start und Stopp an der Rytm | **am Gerät beobachtet** |
| Pattern A08 wählen und A07 wiederherstellen | **am Gerät beobachtet** |

## Hardwaretest 2026-12-05

Analog Four MKII per USB, „Nur Lesen“ an, Overbridge Engine lief nebenher. `pulsrack midi discover` bekam Antwort: Name „Analog Four“, Gerätenummer 14, OS **1.55B** (aktuell laut Elektron: 1.56). Gerätenummer 14 passt zu Elektroids Liste. Gesendet wurden nur die zwei Lesefragen.

## Erster Test an der Hardware

1. Beide Geräte per USB anschließen, USB CONFIG auf USB MIDI (oder USB AUDIO/MIDI). Transfer und Overbridge-Editoren schließen.
2. „Nur Lesen“ angeschaltet lassen.
3. Geräte erkennen. Erwartet: zwei bestätigte Einträge mit OS-Version.
4. Beim Rytm „Anschlüsse übernehmen“, dann „Kit holen“.
5. Takt: wie in `MIDI_PROTOCOL.md` einstellen, „Nur Lesen“ aus, „Pulsrack gibt den Takt“ an, Start, Stopp, dann Pattern A02 wählen. Vorher das Projekt am Gerät speichern und die Lautstärke niedrig stellen.
6. Ergebnis hier mit Datum eintragen.

## Hardwaretest 2026-12-08

Analog Rytm MKII per USB, „Nur Lesen“ an. `pulsrack midi discover` bestätigte Name „Analog Rytm“ und OS **1.72**. Danach antwortete die Rytm auf `pulsrack midi sync --pull` mit dem aktiven Kit „KIT 7“ (Dump-Format OS 1.70). Es wurde nichts an die Rytm geschrieben.

## Hardwaretest 2026-12-08, Fortsetzung

`Pattern holen` empfing ein Pattern mit 12 Spuren, je 16 Schritten und 120 BPM. Das Kit „KIT 7“ wurde vor dem Schreibtest als gültige 2998-Byte-SysEx-Datei gesichert. Ein zweiter, automatisch angelegter Dump war bytegleich. Spur 12 wurde im Arbeitsspeicher von Pegel 55 auf 56 geändert, an die Rytm gesendet und mit Pegel 56 zurückgelesen. Danach wurde Pegel 55 zurückgeschrieben. Der erneut von der Rytm gelesene Kit-Dump ist bytegleich mit der Sicherung vor dem Test. Pattern-Schreiben, P-Locks und Sound-Dumps wurden nicht an Hardware geprüft.

Beim anschließenden Transportcheck hörte Pulsrack Clock von der Rytm, während Pulsracks eigene Clock lief. Pulsracks Clock wurde ausgeschaltet; Start/Stopp und Pattern-Wahl wurden noch nicht geprüft.

## Hardwaretest 2026-12-08, Transport

Nach CLOCK SEND und TRANSPORT SEND aus sowie CLOCK RECEIVE und TRANSPORT RECEIVE an der Rytm hörte Pulsrack keine zweite Clock mehr. Pulsrack sendete bei 120 BPM Start und Stopp; die Rytm startete, stoppte und zeigte 120 BPM (am Gerät beobachtet). Program Change wählte A08; die Rytm zeigte A08. Danach wurde der vorherige Platz A07 angefordert und an der Rytm bestätigt. Zum Schluss: Pulsrack gestoppt, Clock aus, „Nur Lesen“ wieder an. Jitter, Langzeitstabilität und Kabelabzug bleiben offen.

## Hardwaretest 2026-12-08, Pattern-Schreiben

A07 wurde bei ausgeschalteter Clock erneut gelesen. Ein unverändertes „Pattern senden“ legte zuerst den 14988-Byte-Original-Dump in „Backups“ ab und meldete korrekt, dass nichts zu schreiben ist. Der Dump enthält 10 P-Lock-Spuren mit 30 Werten. Danach wurde das Microtiming des aktiven BD-Trigs auf Schritt 1 lokal von 0 auf 1 gesetzt, in den Rytm-Arbeitsspeicher geschrieben und erneut gelesen. Im Rohdump änderte sich genau ein Byte (Offset 308, 192 → 193); der komplette P-Lock-Bereich blieb bytegleich. Nach Rücksetzen auf 0, erneutem Schreiben und Lesen war der ganze Pattern-Dump wieder bytegleich mit dem Original (SHA-256 `a694f3c77644456860cd28f103227b0e28b720919282ea8799161261bc135600`). Pulsrack steht auf A07, Stopp, Clock aus und „Nur Lesen“ an. Das gezielte Bearbeiten einzelner P-Lock-Werte am Gerät bleibt ungeprüft.
