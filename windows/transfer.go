package main

import (
	"bytes"
	"encoding/base64"
	"fmt"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"time"
)

type receiver interface {
	Request(in, out int, data []byte) ([]byte, error)
}
type target struct {
	in, out, track int
	kind           SysExObject
	ports          string
}
type transfer struct {
	target
	seen *SysExDump
}

func (s *StudioState) destination(a map[string]string) (target, error) {
	k, e := strconv.Atoi(a["kind"])
	if e != nil || k < 0 || k > 2 {
		return target{}, fmt.Errorf("Objekt fehlt")
	}
	t := target{in: s.MIDIInPort, out: s.MIDIOutPort, kind: SysExObject(k)}
	if t.kind == SysExSound {
		t.track = s.SelectedTrack - 1
	}
	for _, set := range []struct {
		id    int
		ports []MIDIPort
	}{{t.in, s.midi.Inputs()}, {t.out, s.midi.Outputs()}} {
		name := ""
		for _, port := range set.ports {
			if port.ID == set.id {
				name = port.Name
			}
		}
		if set.id < 0 || !strings.Contains(strings.ToLower(name), "rytm") {
			return t, fmt.Errorf("Rytm-Ein- und Ausgang wählen")
		}
		t.ports += name + " "
	}
	return t, nil
}
func (s *StudioState) fetch(t target) (*SysExDump, error) {
	m, ok := s.midi.(receiver)
	if !ok {
		return nil, fmt.Errorf("Kein WinMM-Empfang auf diesem System")
	}
	frame, e := m.Request(t.in, t.out, WorkingRequest(t.kind, byte(t.track)))
	if e != nil {
		return nil, e
	}
	d, e := decodeFrame(frame)
	if e != nil {
		return nil, e
	}
	if !d.IsWorking || d.Object != t.kind || t.kind == SysExSound && int(d.Number) != t.track {
		return nil, fmt.Errorf("Antwort gehört zu anderem Objekt")
	}
	return d, nil
}

func (s *StudioState) hardware(cmd string, a map[string]string) error {
	// One confirmed attempt per unlock, including failures before the first byte.
	defer func() { s.ReadOnly = true }()
	t, e := s.destination(a)
	if e != nil {
		return e
	}
	if cmd == "device read" {
		s.device = transfer{}
		d, e := s.fetch(t)
		if e != nil {
			return e
		}
		s.ReadOnly = true
		s.loadDump(d, t.track)
		s.device = transfer{t, d}
		s.StatusMessage = d.Object.Title() + " aus Arbeitsspeicher geladen"
		return nil
	}
	if s.ReadOnly || a["confirm"] != "working" || s.device.seen == nil || s.device.target != t {
		return fmt.Errorf("Erst denselben Arbeitsspeicher holen und bewusst freigeben")
	}
	next, e := s.patch(*s.device.seen, t.track)
	if e != nil {
		return e
	}
	if file := a["restore"]; file != "" {
		valid := false
		for _, item := range s.SendHistory {
			if item.BackupFile == file {
				valid = true
			}
		}
		if !valid || filepath.Base(file) != file || !strings.HasSuffix(file, ".syx") {
			return fmt.Errorf("Unbekannte Sicherung")
		}
		raw, err := os.ReadFile(filepath.Join(s.dataDir, "Backups", file))
		if err != nil {
			return err
		}
		d, err := decodeFrame(raw)
		if err != nil || !d.IsWorking || d.Object != t.kind || d.Number != next.Number || len(d.Raw) != len(next.Raw) {
			return fmt.Errorf("Sicherung passt nicht zum Ziel")
		}
		next = *d
	}
	before, e := s.fetch(t)
	if e != nil {
		return e
	}
	if before.Number != next.Number || !bytes.Equal(before.Raw, s.device.seen.Raw) {
		return fmt.Errorf("Gerät wurde verändert. Abbruch, bitte neu holen")
	}
	if bytes.Equal(next.Raw, before.Raw) {
		return fmt.Errorf("Keine übertragbaren Änderungen")
	}
	dir := filepath.Join(s.dataDir, "Backups")
	name := fmt.Sprintf("%s-%s-%s.syx", t.kind.Title(), backupTimestamp(), randomToken()[:10])
	f, e := os.OpenFile(filepath.Join(dir, name), os.O_WRONLY|os.O_CREATE|os.O_EXCL, 0600)
	if e != nil {
		return e
	}
	_, e = f.Write(EncodeSysEx(*before))
	if e == nil {
		e = f.Sync()
	}
	closeErr := f.Close()
	if e != nil || closeErr != nil {
		return fmt.Errorf("Sicherung fehlgeschlagen, nichts gesendet")
	}
	s.device = transfer{}
	e = s.midi.Send(t.out, EncodeSysEx(next), s.ReadOnly)
	if e == nil {
		time.Sleep(180 * time.Millisecond)
		var back *SysExDump
		back, e = s.fetch(t)
		if e == nil && (back.Number != next.Number || !bytes.Equal(back.Raw, next.Raw)) {
			e = fmt.Errorf("Rücklesedaten weichen ab")
		}
	}
	if e != nil {
		s.ReadOnly = true
		s.StatusMessage = fmt.Sprintf("Unbestätigt (%v). Nur Lesen aktiv. Sicherung: %s", e, name)
	} else {
		s.device = transfer{t, &next}
		s.ReadOnly = true
		if a["restore"] != "" {
			s.loadDump(&next, t.track)
		}
		s.StatusMessage = "Gesendet und rückgelesen · Sicherung: " + name
	}
	s.SendHistory = append(s.SendHistory, SendRecord{backupTimestamp(), t.kind.Title(), s.StatusMessage, name})
	return nil
}

// Select a single object from a dump or project without sending any bytes.
func (s *StudioState) importFrame(a map[string]string) error {
	data, e := base64.StdEncoding.DecodeString(a["data"])
	if e != nil {
		return e
	}
	k, e := strconv.Atoi(a["kind"])
	slot, se := strconv.Atoi(a["slot"])
	if e != nil || se != nil || slot < 1 || slot > 128 || k < 0 || k > 2 {
		return fmt.Errorf("Ungültige Auswahl")
	}
	single := bytes.Count(data, []byte{247}) == 1
	for len(data) > 0 {
		end := bytes.IndexByte(data, 247)
		if end < 0 || end < 10 {
			return fmt.Errorf("Unvollständige SysEx-Datei")
		}
		frame := data[:end+1]
		data = data[end+1:]
		if frame[6] != SysExObject(k).StoredID() && frame[6] != SysExObject(k).WorkingID() {
			continue
		}
		if frame[6] == SysExObject(k).StoredID() && int(frame[9]) != slot-1 && !single {
			continue
		}
		d, e := decodeFrame(frame)
		if e != nil {
			return e
		}
		idx := 0
		if d.Object == SysExSound {
			idx = s.SelectedTrack - 1
		}
		s.ReadOnly = true
		s.loadDump(d, idx)
		s.fileDump = d
		s.fileTrack = idx
		s.StatusMessage = fmt.Sprintf("%s %d aus Datei geladen · lokal", d.Object.Title(), int(d.Number)+1)
		return nil
	}
	return fmt.Errorf("Objekt nicht gefunden")
}

func (s *StudioState) exportFrame(source string) ([]byte, error) {
	d, track := s.fileDump, s.fileTrack
	if source == "device" {
		d, track = s.device.seen, s.device.track
	}
	if d == nil {
		return nil, fmt.Errorf("Zuerst den gewünschten Dump laden")
	}
	out, e := s.patch(*d, track)
	if e != nil {
		return nil, e
	}
	return EncodeSysEx(out), nil
}
