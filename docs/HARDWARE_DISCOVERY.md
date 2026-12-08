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
