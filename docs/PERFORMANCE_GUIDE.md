# Die Show spielen

**Stand:** simuliert geprüft, noch nie an den Geräten gespielt. Die Verteilung der Spuren und die Handgriffe sind ein Vorschlag, nicht deine Spielweise.

Die Bühnenansicht zählt Takte nur, wenn Pulsrack selbst den MIDI-Takt gibt. Ohne laufenden Transport zeigt sie „Bereit“; ohne Pulsrack-Takt gibt sie keinen scheinbar genauen Countdown aus. „Rytm gewählt“ und „Four gewählt“ bezeichnen ausgewählte MIDI-Ausgänge, keine Bestätigung der Geräte.

## Aufbau

Menü Setlist > Show für Rytm und Four bauen (⌥⌘N), oder `pulsrack set build --arc show --minutes 80` (40 bis 180).
Die Rytm-Teile entstehen aus dem aktuellen Kit und Pattern durch Wegnehmen von Spuren. Eine Idee mit allen zwölf Spuren gibt die meiste Entwicklung. Der Four wird in der gewählten Tonart erzeugt.

| Phase | Zeit | Charakter | BPM |
|---|---|---|---|
| 1 | 0–10 | Dunkler Einstieg | 135 |
| 2 | 10–20 | Groove | 135 |
| 3 | 20–30 | Verdichtung, erster Break | 136 |
| 4 | 30–40 | Melodie | 136 |
| 5 | 40–50 | Anlauf, Schwebe, Gipfel eins | 137 |
| 6 | 50–60 | Reduktion und Wiederaufbau | 136 |
| 7 | 60–70 | Gipfel zwei | 138 |
| 8 | 70–80 | Finale | 137 |

## Four

| Spur / Kanal | Rolle | Was sie spielt |
|---|---|---|
| 1 | Bass | Offbeats, nie auf der Kick; wird mit der Energie dichter |
| 2 | Stab | ein bis drei Anschläge, zweiter Oszillator eine Quinte höher |
| 3 | Lead | Motiv über 12 Steps gegen 16 |
| 4 | Fläche | zwei lange Töne über vier Takte |

Pulsrack spielt diese Noten nur, wenn es den Takt gibt und „Pulsrack spielt den Four“ an ist. Microtiming, Bedingungen und Parameter Locks spielt es nicht.

**Als Pattern auf den Four bringen:** Am Four ein leeres Pattern wählen, LIVE RECORDING starten und Pulsrack einen Teil spielen lassen (Port Config: RECEIVE NOTES an, LIVE REC ON TRACK CHANNEL an; Handbuch 12.3.2). Ungetestet.

## Vor dem Auftritt

1. Projekte an beiden Geräten speichern.
2. 432 Hz: am Four Global > MASTER TUNE auf 432,0. Tonale Rytm-Sounds nach Gehör um etwa −32 Cent stimmen.
3. Takt einstellen wie in `MIDI_PROTOCOL.md`; „Pulsrack gibt den Takt“ und „Pulsrack spielt den Four“ an.
4. Teil 1 laden, „Four-Sounds senden“, „Kit senden“.
5. Rytm-Pattern: das volle Pattern laufen lassen und nach den Bühnenangaben muten. Alternative: jeden Teil mit „Pattern senden“ holen, am Rytm in einen Platz speichern und live über „Pattern“ wählen.

## Auf der Bühne

Die Bühnenansicht zeigt Ziel, Handgriffe, Takte bis zum Wechsel und unter „Als Nächstes“, was dazukommt und wegfällt. Du löst den Wechsel mit → aus. Die neuen Four-Noten beginnen auf dem nächsten Takt, die Mutes am Rytm machst du selbst. „Pattern senden“ mitten im Lauf ist ungetestet.

## Makros (Vorschlag, am Gerät zu belegen)

| Makro | Wo | Grenze |
|---|---|---|
| Kick Pressure | Rytm Performance-Pad: Kick Overdrive und Decay | Pegel am Pult beobachten |
| Bass Tension | Four Performance A: Filter Spur 1 | Resonanz unter Selbstoszillation |
| Rhythm Density | Rytm Mutes | – |
| Percussion Complexity | Rytm Performance-Pad: LFO-Tiefe Percussion | – |
| Dark Atmosphere | Four Performance B: Reverb Fläche | Feedback begrenzen |
| Filter Movement | Four Performance C: Filter Spuren 2–3 | – |
| Breakdown / Rebuild | Mutes BD und Bass | Wechsel auf die Eins |
| Transition FX | Rytm Delay-Send und Feedback | Feedback vor der Eins zurück |
| Melodic Intensity | Four Performance D: Pegel und Filter Lead | – |
