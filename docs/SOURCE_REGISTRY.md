# Quellen

Abgerufen am 2026-12-05, soweit nicht anders angegeben. Zuverlässigkeit: A = Hersteller, B = offener Code, gegen echte Daten geprüft, C = offener Code oder Community, hier nicht geprüft.

| ID | Titel | URL | Stand | Gerät / OS | Aussage | Zuv. |
|----|-------|-----|-------|-----------|---------|------|
| E1 | Analog Rytm MKII User Manual | https://www.elektron.se/media/2026/10/Analog-Rytm-MKII-User-Manual_ENG_OS1.74_260930.pdf | 2026-09-24 | AR MKII, 1.74 | CC/NRPN (Anhang C), Sync, Program Change, SysEx Dump, USB Config, geteilte Stimmen | A |
| E2 | Analog Four MKII User Manual | https://www.elektron.se/media/2026/10/Analog-Four-MKII-User-Manual_ENG_OS1.56_260930.pdf | 2026-09-30 | A4 MKII, 1.56 | CC/NRPN (Anhang D), Sync, Port Config, SysEx Dump, Master Tune (12.8.6) | A |
| E3 | Analog Rytm MKII Support & Downloads | https://www.elektron.se/support-downloads/analog-rytm-mkii | OS 1.74, 2026-10-01 | AR MKII | Aktuelle OS-Version, Transfer 1.10.3 | A |
| E4 | Analog Four MKII Support & Downloads | https://www.elektron.se/support-downloads/analog-four-mkii | OS 1.56, 2026-10-01 | A4 MKII | Aktuelle OS-Version | A |
| E5 | Analog Rytm MKII OS Release Notes | https://www.elektron.se/release-notes/analog-rytm-mkii-os-release-notes | 2026-10-01 | AR | 1.73/1.74: Outbox 8 und Fehlerbehebungen; Formatänderungen werden nicht genannt | A |
| C1 | libanalogrytm (MIT) | https://github.com/bsp2/libanalogrytm | früher in diesem Projekt genutzt | AR bis OS 1.70 | Aufbau der Kit-, Sound- und Pattern-Dumps; gegen einen eigenen Projekt-Dump geprüft | B |
| C2 | Elektroid (GPL-3.0), `src/connectors/elektron.c`, `res/elektron/devices.json` | https://github.com/dagargo/elektroid | Commit cc097859ef | Elektron allgemein | Abfrage von Gerätenummer, Name und OS-Version; Nummern: AR 8/16, A4 4/14 | C |
| C3 | elektron-analog-four-sound-sysex | https://github.com/kimasendorf/elektron-analog-four-sound-sysex | nur Suchtreffer | A4 | Rekonstruiertes Sound-Format; noch nicht ausgewertet | C |
| C4 | digi-roll-studio | https://github.com/zooloo303/digi-roll-studio | nur Suchtreffer | A4 | Laut README eigenes Pattern-Protokoll für den Four; noch nicht ausgewertet | C |
| C5 | rytm-rs | https://github.com/alisomay/rytm-rs | nur Suchtreffer | AR, 1.70 | Weitere Implementierung der Rytm-Formate; noch nicht ausgewertet | C |
| C6 | rytm-fw-re | https://github.com/ethernet8023/rytm-fw-re | nur Suchtreffer | AR MKII, 1.74 | Ersatz-Firmware. Wird hier nicht verwendet | C |

## Widersprüche und Lücken

- Pulsrack kennt Rytm-Dumps bis OS 1.72, aktuell ist 1.74 (E3). Ob sich das Format geändert hat, sagt keine Quelle.
- Die Identitätsabfrage (C2) ist von Elektron nicht dokumentiert.
