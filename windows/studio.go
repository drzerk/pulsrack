package main

import (
	"encoding/json"
	"fmt"
	"os"
	"path/filepath"
	"strconv"
	"strings"
)

// Empty banks should not serialize 256 x 768 unused steps on every edit.
func (p ProjectSlot) MarshalJSON() ([]byte, error) {
	if !p.Filled {
		return json.Marshal(map[string]string{"code": p.Code})
	}
	type slot ProjectSlot
	return json.Marshal((*slot)(&p))
}

type revision struct {
	label string
	data  []byte
}

func labels(stack []revision) []string {
	out := []string{}
	for i := len(stack) - 1; i >= 0; i-- {
		out = append(out, stack[i].label)
	}
	return out
}
func (s *StudioState) capture(label string) revision {
	b, _ := json.Marshal(s)
	return revision{label, b}
}
func (s *StudioState) remember(r revision) {
	s.redo = nil
	size := len(r.data)
	for _, item := range s.undo {
		size += len(item.data)
	}
	for len(s.undo) > 0 && (len(s.undo) >= 24 || size > 64<<20) {
		size -= len(s.undo[0].data)
		s.undo[0] = revision{}
		s.undo = s.undo[1:]
	}
	s.undo = append(s.undo, r)
}

// Only musical data is restored. MIDI authorization, ports and tour are session preferences.
func (s *StudioState) restore(raw []byte) bool {
	var p StudioState
	if json.Unmarshal(raw, &p) != nil || !validProject(&p) {
		return false
	}
	s.LiveKit, s.LivePattern, s.LiveA4 = p.LiveKit, p.LivePattern, p.LiveA4
	s.ProjectA, s.ProjectB = p.ProjectA, p.ProjectB
	s.Snapshots, s.KitsLibrary = p.Snapshots, p.KitsLibrary
	s.Setlist, s.SetlistTitle = p.Setlist, p.SetlistTitle
	s.SelectedTrack = clamp(p.SelectedTrack, 1, 12)
	if s.SendHistory == nil {
		s.SendHistory = p.SendHistory
	}
	return true
}
func validProject(p *StudioState) bool {
	if p.LiveKit.Name == "" || p.LivePattern.BPM < 30 || p.LivePattern.BPM > 300 {
		return false
	}
	for i, t := range p.LiveKit.Tracks {
		n := p.LivePattern.Tracks[i].Length
		if t.Number != i+1 || n < 1 || n > 64 || t.Trig == nil || t.Synth == nil || t.Sample == nil || t.Filter == nil || t.Amp == nil || t.LFO == nil {
			return false
		}
	}
	for i, v := range p.LiveA4.Voices {
		if v.Number != i+1 {
			return false
		}
	}
	return true
}
func (s *StudioState) move(from, to *[]revision) error {
	n := len(*from) - 1
	if n < 0 {
		return fmt.Errorf("Verlauf leer")
	}
	r := (*from)[n]
	current := s.capture(r.label)
	if !s.restore(r.data) {
		return fmt.Errorf("Version ungültig")
	}
	(*from)[n] = revision{}
	*from = (*from)[:n]
	*to = append(*to, current)
	s.StatusMessage = "Lokal zurückgesetzt · " + r.label
	return nil
}
func (s *StudioState) loadTour() {
	b, _ := os.ReadFile(filepath.Join(s.dataDir, "tour-v1"))
	if n, e := strconv.Atoi(string(b)); e == nil && n >= -1 {
		s.tour = n
	}
}
func (s *StudioState) setTour(value string) error {
	n, e := strconv.Atoi(value)
	if e != nil || n < -1 || n > 100 {
		return fmt.Errorf("Ungültiger Abschnitt")
	}
	if e = os.WriteFile(filepath.Join(s.dataDir, "tour-v1"), []byte(value), 0600); e == nil {
		s.tour = n
	}
	return e
}
func (s *StudioState) edit(cmd string, a map[string]string) error {
	index, err := strconv.Atoi(a["index"])
	invalid := fmt.Errorf("Ungültige Auswahl oder Wert")
	value, ve := strconv.Atoi(a["value"])
	switch cmd {
	case "device read", "device send":
		return s.hardware(cmd, a)
	case "device import":
		return s.importFrame(a)
	case "backup restore":
		return s.recoverBackup(a["file"])
	case "undo":
		return s.move(&s.undo, &s.redo)
	case "redo":
		return s.move(&s.redo, &s.undo)
	case "mix balance":
		for i, peak := range []int{110, 98, 84, 92, 91, 88, 84, 82, 76, 80, 74, 78} {
			t := &s.LiveKit.Tracks[i]
			if !t.Locked && !t.Muted && t.Level > 0 {
				t.Level = (t.Level + peak) / 2
			}
		}
		s.StatusMessage = "Auto-Mix · Pegel an Spurrollen angenähert"
	case "pattern edit":
		if err != nil || index < 0 || index >= 12 {
			return invalid
		}
		t := &s.LivePattern.Tracks[index]
		step, e := strconv.Atoi(a["step"])
		if e != nil || step < 0 || step >= 64 {
			return invalid
		}
		st := &t.Steps[step]
		if ve != nil && a["key"] != "condition" && a["key"] != "accent" {
			return invalid
		}
		switch a["key"] {
		case "length":
			t.Length = clamp(value, 1, 64)
		case "swing":
			s.LivePattern.Swing = clamp(value, 50, 80)
		case "velocity":
			st.Velocity = clamp(value, 1, 127)
		case "note":
			st.Note = clamp(value, -24, 24)
		case "micro":
			st.Micro = clamp(value, -23, 23)
		case "accent":
			st.Accent = !st.Accent
		case "condition":
			switch a["value"] {
			case "100%", "25%", "50%", "75%", "1:2", "2:2", "1:4":
				st.Condition = a["value"]
			default:
				return invalid
			}
		case "cutoff", "volume":
			var lock *int
			if value >= 0 {
				v := min(127, value)
				lock = &v
			}
			if a["key"] == "cutoff" {
				st.Cutoff = lock
			} else {
				st.Volume = lock
			}
		default:
			return invalid
		}
		s.StatusMessage = fmt.Sprintf("Spur %d · Schritt %d", index+1, step+1)
	case "voice edit":
		if err != nil || index < 0 || index > 3 || ve != nil {
			return invalid
		}
		v := &s.LiveA4.Voices[index]
		dest := map[string]*int{"cutoff": &v.Cutoff, "reso": &v.Reso, "envMod": &v.EnvMod, "attack": &v.Attack, "decay": &v.Decay, "chorus": &v.Chorus, "delay": &v.Delay, "reverb": &v.Reverb}[a["key"]]
		if dest == nil {
			return invalid
		}
		*dest = clamp(value, 0, 127)
		s.StatusMessage = "Four · " + v.Name + " lokal bearbeitet"
	case "project save", "project load":
		if err != nil || index < 0 || index >= 128 {
			return invalid
		}
		p := &s.ProjectA[index]
		if a["side"] == "B" {
			p = &s.ProjectB[index]
		} else if a["side"] != "A" {
			return invalid
		}
		if cmd == "project save" {
			*p = ProjectSlot{p.Code, s.LiveKit.Name, s.LiveA4.Name, *cloneKit(s.LiveKit), s.LivePattern, s.LiveA4, true}
		} else {
			if !p.Filled {
				return invalid
			}
			s.LiveKit, s.LivePattern, s.LiveA4 = *cloneKit(p.Kit), p.Pattern, p.A4Kit
		}
		s.StatusMessage = "Projekt " + a["side"] + " · " + p.Code
	case "set load":
		if err != nil || index < 0 || index >= len(s.Setlist) {
			return invalid
		}
		part := s.Setlist[index]
		s.LiveKit, s.LivePattern, s.LiveA4 = *cloneKit(part.Kit), part.Pattern, part.A4Kit
		s.StatusMessage = part.Title
	case "library save":
		name := strings.TrimSpace(a["title"])
		if name == "" || len(name) > 120 {
			return invalid
		}
		s.LiveKit.Name = name
		s.KitsLibrary = append(s.KitsLibrary, *cloneKit(s.LiveKit))
		s.StatusMessage = "Kit gesichert · " + name
	case "library load":
		if err != nil || index < 0 || index >= len(s.KitsLibrary) {
			return invalid
		}
		s.LiveKit = *cloneKit(s.KitsLibrary[index])
		s.StatusMessage = "Kit geladen · " + s.LiveKit.Name
	default:
		return fmt.Errorf("unbekannter Befehl %q", cmd)
	}
	return nil
}

func (s *StudioState) backups() []string {
	files, _ := os.ReadDir(filepath.Join(s.dataDir, "Backups"))
	names := []string{}
	for i := len(files) - 1; i >= 0; i-- {
		f := files[i]
		if f.Type().IsRegular() && strings.HasPrefix(f.Name(), "Studio-") && strings.HasSuffix(f.Name(), ".json") {
			names = append(names, f.Name())
		}
	}
	return names
}
func (s *StudioState) backup() error {
	b, e := json.Marshal(s)
	if e != nil {
		return e
	}
	f, e := os.CreateTemp(filepath.Join(s.dataDir, "Backups"), "Studio-"+backupTimestamp()+"-*.json")
	if e != nil {
		return e
	}
	_, e = f.Write(b)
	closeErr := f.Close()
	if e != nil || closeErr != nil {
		os.Remove(f.Name())
		return fmt.Errorf("Sicherung fehlgeschlagen")
	}
	s.StatusMessage = "Gesichert · " + filepath.Base(f.Name())
	return nil
}
func (s *StudioState) recoverBackup(name string) error {
	for _, file := range s.backups() {
		if file != name {
			continue
		}
		b, e := os.ReadFile(filepath.Join(s.dataDir, "Backups", file))
		if e != nil {
			return e
		}
		if !s.restore(b) {
			return fmt.Errorf("Sicherung beschädigt")
		}
		s.StatusMessage = "Sicherung geladen · " + file
		return nil
	}
	return fmt.Errorf("Sicherung nicht gefunden")
}
