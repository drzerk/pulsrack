package main

import (
	"encoding/json"
	"testing"
)

func run(t *testing.T, s *StudioState, cmd string, args ...string) {
	t.Helper()
	a := map[string]string{}
	for i := 0; i < len(args); i += 2 {
		a[args[i]] = args[i+1]
	}
	if _, e := s.ExecuteCommand(cmd, a); e != nil {
		t.Fatalf("%s: %v", cmd, e)
	}
}
func TestTourResumesAcrossRestarts(t *testing.T) {
	dir := t.TempDir()
	for _, n := range []int{0, 7, -1, 0} {
		s := NewStudioState(dir, NewMIDIBackend())
		if s.tour != n || !s.ReadOnly {
			t.Fatal(s.tour)
		}
		next := map[int]string{0: "7", 7: "-1", -1: "0"}[n]
		run(t, s, "tour", "step", next)
		if len(s.undo) != 0 {
			t.Fatal("tour touched history")
		}
	}
}
func TestSlotIsolationAndStepLocks(t *testing.T) {
	s := NewStudioState(t.TempDir(), NewMIDIBackend())
	run(t, s, "pattern edit", "index", "11", "step", "63", "key", "cutoff", "value", "0")
	run(t, s, "voice edit", "index", "3", "key", "delay", "value", "99")
	run(t, s, "project save", "index", "127", "side", "A")
	run(t, s, "project transfer", "sourceSlot", "127", "targetSlot", "127", "direction", "A2B")
	run(t, s, "params set", "track", "1", "page", "filter", "param", "FRQ", "value", "1")
	run(t, s, "pattern edit", "index", "11", "step", "63", "key", "cutoff", "value", "-1")
	if s.ProjectA[0].Kit.Tracks[0].Filter["FRQ"] == 1 || s.KitsLibrary[0].Tracks[0].Filter["FRQ"] == 1 {
		t.Fatal("aliased")
	}
	run(t, s, "project load", "index", "127", "side", "B")
	if s.LiveKit.Tracks[0].Filter["FRQ"] == 1 || *s.LivePattern.Tracks[11].Steps[63].Cutoff != 0 || s.LiveA4.Voices[3].Delay != 99 {
		t.Fatal("slot data lost")
	}
}
func TestRestoreAndHistoryKeepGateLocked(t *testing.T) {
	s := NewStudioState(t.TempDir(), NewMIDIBackend())
	s.ReadOnly = false
	run(t, s, "backup")
	s.ReadOnly = true
	run(t, s, "library save", "title", "edited")
	run(t, s, "backup restore", "file", s.backups()[0])
	if !s.ReadOnly || s.LiveKit.Name == "edited" {
		t.Fatal("restore")
	}
	run(t, s, "undo")
	if !s.ReadOnly || s.LiveKit.Name != "edited" {
		t.Fatal("undo")
	}
	run(t, s, "redo")
	if !s.ReadOnly || s.LiveKit.Name == "edited" {
		t.Fatal("redo")
	}
	if _, err := s.ExecuteCommand("backup restore", map[string]string{"file": "../library.json"}); err == nil {
		t.Fatal("unexpected file")
	}
}
func TestMixAndLibraryPersistence(t *testing.T) {
	dir := t.TempDir()
	s := NewStudioState(dir, NewMIDIBackend())
	s.LiveKit.Tracks[1].Locked = true
	run(t, s, "mix balance")
	run(t, s, "set build", "arc", "classic")
	run(t, s, "set load", "index", "0")
	run(t, s, "library save", "title", "Mix")
	p := NewStudioState(dir, NewMIDIBackend())
	if p.LiveKit.Tracks[1].Level != 100 || p.LiveKit.Tracks[0].Level != 105 || len(p.Setlist) != 6 || p.LiveKit.Name != "Mix" || p.ProjectB[127].Code != "H16" {
		t.Fatal("persistence")
	}
}
func TestProjectImportValidation(t *testing.T) {
	s := NewStudioState(t.TempDir(), NewMIDIBackend())
	if s.importBytesLocked("broken", []byte(`{"liveKit":{"name":"bad"}}`)) == nil {
		t.Fatal("accepted incomplete kit")
	}
	b, _ := json.Marshal(map[string]any{"liveKit": s.LiveKit, "livePattern": s.LivePattern, "liveA4": s.LiveA4})
	if err := s.importBytesLocked("studio.pulsrackproj", b); err != nil {
		t.Fatal(err)
	}
}
