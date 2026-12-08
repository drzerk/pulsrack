# Takt, Transport, Pattern-Wahl

## Taktgeber

Genau einer. Zwei Möglichkeiten:

**Pulsrack gibt den Takt** (⌥⌘K). An Rytm und Four unter MIDI CONFIG > SYNC:
CLOCK RECEIVE an, TRANSPORT RECEIVE an, CLOCK SEND aus, TRANSPORT SEND aus.
Pulsrack leitet empfangene Clock nie weiter. Kommt vom MIDI-Eingang des Rytm trotzdem Clock an, warnt die App. Den Eingang des Four prüft sie nicht.

**Ein Gerät gibt den Takt.** Pulsracks Clock bleibt aus. Beispiel: Rytm sendet Clock und Transport per DIN an den Four (Rytm CLOCK SEND und TRANSPORT SEND an, Four die beiden RECEIVE an).

## Was gesendet wird

| Nachricht | Bytes | Hinweis |
|---|---|---|
| Clock | F8, 24 je Viertel | an CoreMIDI mit Zeitstempel, 120 ms im Voraus |
| Start / Continue / Stop | FA / FB / FC | Start und Continue direkt vor dem nächsten F8 |
| Pattern wählen | Cn 0–127 = A01–H16 | Kanal je Gerät einstellbar, am Gerät PRG CH RECEIVE (Rytm-Handbuch 8.6 und 14.4) |

Im Pattern-Modus SEQUENTIAL wechselt das Gerät erst am Ende des laufenden Patterns; DIRECT START und DIRECT JUMP wechseln sofort (Handbuch 11.2).

Die Geräte melden nichts zurück: „gesendet“ heißt nicht „angekommen“.

## Nur Lesen

Sperrt alles oben. Läuft der Transport beim Sperren, sendet Pulsrack zuerst Stopp und beendet die Clock. Dasselbe beim Beenden der App.

## Ungemessen

An der Rytm wurden 120 BPM, Start, Stopp und Program Change A08/A07 am 2026-12-08 beobachtet. Offen: Jitter und Stabilität, Tempoanzeige beider Geräte bei 136 BPM, gleichzeitiger Start, 80 Minuten ohne Auseinanderlaufen und Verhalten beim Abziehen des Kabels.
