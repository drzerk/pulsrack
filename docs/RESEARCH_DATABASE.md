# Recherche-Notizen

Quellen-IDs stehen in `SOURCE_REGISTRY.md`.

## Sync und Pattern-Wahl (E1 14.4.1, E2 12.3.1)

Beide Geräte: CLOCK RECEIVE/SEND, TRANSPORT RECEIVE/SEND (Play, Stop, Continue, Song Position), PRG CH RECEIVE/SEND mit eigenem Kanal. Mit Clock- und Transport-Empfang wartet das Gerät nach Start bis zu 16 s auf Clock.

## Steuerung per MIDI (E1, E2)

- Externe Parametersteuerung braucht am Gerät RECEIVE CC/NRPN, Noten brauchen RECEIVE NOTES.
- Rytm Anhang C: Trig-, Euclid-, Kit-, Performance- (12), Synth-, Sample-, Filter-, Amp-, LFO- und FX-Parameter; Scene wählen über CC 92, Mute CC 94, Spurpegel CC 95.
- Four Anhang D: Track-, Synth-, FX- und CV-Parameter; zehn Performance-Parameter A bis J.

## SysEx (E1 14.5, E2 12.5)

Kits, Sounds, Patterns, Songs und Globals lassen sich vom Gerät senden und am Gerät empfangen, auch als ganzes Projekt. Samples gehen nur über Transfer. Das Format dokumentiert Elektron nicht.

## USB (E1 14.8.2, E2 12.8.2)

OVERBRIDGE, USB MIDI oder USB AUDIO/MIDI; immer nur eines.

## Stimmung

- Four: MASTER TUNE stellt die analogen Oszillatoren global ein, Standard 440,0 Hz (E2 12.8.6). Eine Fernsteuerung dafür ist nicht belegt.
- Rytm: Im Text von E1 wurde keine globale Stimmung gefunden. Tonale Sounds über TUN oder Sample-Fine-Tune, Samples gegebenenfalls umrechnen. 432 Hz sind rund −31,8 Cent. Skalierung der Parameter noch nicht gemessen.

## Stimmen des Rytm (E1)

Die Spuren 3/4, 7/8, 9/10 und 11/12 teilen sich je eine Stimme.
