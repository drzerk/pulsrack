# Vor einer öffentlichen Pulsrack-Version

Stand: 2026-12-05. Die App ist eine private Beta. Jede Zeile braucht ein protokolliertes Ergebnis mit Datum, Geräte-OS und Anschlussart. Ein erfolgreicher simulierter Test zählt nicht als Hardware-Nachweis.

## Geräte und Daten

- [ ] Rytm MKI und MKII: Modell und OS erkennen, Kit/Pattern/Sound lesen, schreiben, erneut lesen; vorherige Dumps aus „Backups“ wiederherstellen. Mindestens OS 1.72 und das aktuelle OS 1.74 prüfen. Bei erkanntem, ungeprüftem OS bleibt Schreiben gesperrt.
- [ ] Four MKII: Noten, Transport, Program Change und Sound-CCs am Gerät abhören und prüfen. Das Senden von Four-Sounds hat derzeit keine Lesebestätigung und wird deshalb nur als MIDI-Übergabe gemeldet.
- [ ] USB-MIDI und DIN-MIDI, jeweils mit und ohne Overbridge, testen. Geräte während Lesen, Schreiben und Spielen trennen und wieder verbinden. Eine fehlende Antwort darf nie als Erfolg erscheinen.
- [ ] Datenmigration einer echten älteren Sitzung, Import des Collider-Archivs und Wiederherstellung aus Sicherungen auf einer Kopie der Nutzerdaten prüfen.

## Eine echte Show

- [ ] 80 Minuten mit Rytm und Four spielen: Start, Stopp, Tempo, Wechsel aller Teile, Mutes und Four-Noten. Tatsächliche Taktlage am Anfang, nach 40 und nach 80 Minuten messen und dokumentieren.
- [ ] Schlafen des Macs, Kabelabzug, Neustart der App und zweite Clock während einer Probe prüfen. Nach einem Fehler muss die nächste sichere Handlung auf der Bühne klar sein.
- [ ] Auf einem kleinen Bildschirm und am Standardfenster in Hell und Dunkel prüfen, ob Status, nächste Aktion, Notizen und Bedienelemente lesbar sind.

## Musikalischer Beta-Test

- [ ] Mindestens fünf Rytm/Four-Spieler bauen aus eigenem Material ein Set und spielen es. Aufzeichnen: Zeit bis zum ersten brauchbaren Teil, tatsächlich genutzte generierte Teile, manuelle Korrekturen und Stellen, an denen die App im Weg war.
- [ ] Flavors, Grooves und Übergänge anhand dieser Sessions überarbeiten. Eine neue Funktion kommt erst hinzu, wenn sie einen beobachteten Engpass löst.

## Auslieferung

- [ ] Debug- und Release-Build, Unit-Tests, Selbsttest, Layoutprüfung und aktuelle Hell/Dunkel-Snapshots auf Intel und Apple Silicon durchführen.
- [ ] Mit Apple-Developer-Zertifikat signieren und notarieren, auf einem zweiten Mac installieren, Aktualisierung und Deinstallation prüfen. `build.sh` signiert derzeit bei fehlendem Zertifikat nur ad hoc und notarisiert nicht.
- [ ] Unterstützte OS-Versionen, Anschlussarten, Backup-Ort und Grenzen des Four-Sendens in der Nutzerhilfe nennen.
