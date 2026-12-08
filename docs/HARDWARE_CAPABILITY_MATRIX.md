# Was sich wie steuern lässt

Stand 2026-12-08. An echter Hardware bestätigt: Modell und OS-Version am Four (2026-12-05) und Rytm MKII (2026-12-08), außerdem das Lesen des aktiven Rytm-Kits und Patterns sowie das Schreiben und Rücklesen eines Rytm-Kits und Patterns (2026-12-08). Quellen-IDs stehen in `SOURCE_REGISTRY.md`.

Status: **dok** dokumentiert und extern steuerbar · **bed** nur unter Bedingungen · **les** nur lesbar · **lokal** nur am Gerät (kein externer Weg in den Quellen) · **exp** undokumentiert · **offen** noch nicht verifiziert.

Pulsrack: **ja** eingebaut, **teil**, **nein**.

## Beide Geräte

| Funktion | Weg | Status | Pulsrack | Quelle |
|---|---|---|---|---|
| Noten spielen | Note | bed (RECEIVE NOTES) | ja | E1, E2 |
| Parameter live | CC, NRPN | bed (RECEIVE CC/NRPN) | ja | E1 C, E2 D |
| Clock empfangen | MIDI Clock | bed (CLOCK RECEIVE) | ja (Senden); Rytm bei 120 BPM bestätigt | E1, E2 |
| Start, Stop, Continue, Song Position | Echtzeit-MIDI | bed (TRANSPORT RECEIVE) | teil (ohne Song Position); Start/Stopp am Rytm bestätigt | E1, E2 |
| Pattern wählen | Program Change | bed (PRG CH RECEIVE) | ja; A08/A07 am Rytm bestätigt | E1, E2 |
| Kit, Sound, Pattern, Song, Global übertragen | SysEx Dump, am Gerät ausgelöst | dok, Format undokumentiert | siehe unten | E1, E2 |
| Modell und OS-Version abfragen | SysEx | exp, nur Lesen; Four und Rytm bestätigt | ja | C2 |
| Samples übertragen | Transfer | dok | nein | E1 |
| Mehrspur-Audio | Overbridge oder USB Audio | bed (USB Config) | teil (Aufnahme über CoreAudio) | E1, E2 |
| Steuer-API von Overbridge | – | offen | nein | – |
| OS-Update | Transfer | dok | nein, absichtlich | E1, E2 |

## Analog Rytm MKII

| Funktion | Weg | Status | Pulsrack | Quelle |
|---|---|---|---|---|
| Synth-, Sample-, Filter-, Amp-, LFO-, FX-Parameter | CC, NRPN | bed | ja | E1 C |
| Maschine wählen | CC 15 / NRPN 1:103 | bed | offen | E1 C |
| Mute, Solo, Pegel | CC 94, 93, 95 | bed | teil | E1 C |
| Scene wählen | CC 92 | bed | offen | E1 C |
| 12 Performance-Makros | CC 35–37, 39–47 | bed | ja | E1 C |
| Euclid-Parameter | CC 86–91, 117 | bed | offen | E1 C |
| Arbeitsspeicher: Kit, Pattern, Sound holen | SysEx-Anfrage | exp, les | ja, OS 1.50–1.72; Kit und Pattern am Gerät gelesen | C1 |
| Arbeitsspeicher: Kit, Pattern, Sound schreiben | SysEx | exp | ja, mit Sicherung davor; Kit und Pattern am Gerät bestätigt | C1 |
| Gespeicherte Plätze lesen | SysEx-Anfrage | exp, les | teil (Sound-Pool) | C1 |
| Trigs, P-Locks, Bedingungen, Microtiming, Retrig | nur im Pattern-Dump | exp | ja (Format C1); Microtiming und P-Lock-Erhalt am Rytm bestätigt | C1 |
| Sound Locks, Song Mode | Dump oder lokal | offen | nein | E1 |
| Stimmen: 3/4, 7/8, 9/10, 11/12 teilen sich eine | Hardware | dok | offen | E1 |
| Globale Stimmung | – | nicht gefunden | nein | E1 |

## Analog Four MKII

| Funktion | Weg | Status | Pulsrack | Quelle |
|---|---|---|---|---|
| Synth-, FX-, CV-Track-Parameter | CC, NRPN | bed | teil (Synth und FX) | E2 D |
| Performance-Parameter A–J | CC 3, 4, 8, 9, 11, 64–68 | bed | offen | E2 D |
| Mute, Pegel | CC 94, 95 | bed | teil | E2 D |
| Sequenz von Pulsrack spielen lassen | Note im Takt | bed (RECEIVE NOTES) | ja, mit eigener Clock | E2 |
| Arpeggiator, Parameter Locks, Sound Locks am Sequencer | lokal; im Pattern-Dump offen | offen | nur in der App | E2 |
| Sounds per SysEx | Dump | exp | nein (Import von Bibliotheken offen) | C3 |
| Kits und Patterns per SysEx | Dump | offen | nein | C4 |
| Master Tune (432 Hz) | Global-Menü | lokal | nein | E2 12.8.6 |
| CV-Ausgänge | CV | offen, elektrisch ungeprüft | nein | E2 |
