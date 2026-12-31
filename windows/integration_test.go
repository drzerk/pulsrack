package main

import (
	"bytes"
	"context"
	"encoding/json"
	"io"
	"net/http"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

type fakeRytm struct {
	d      SysExDump
	writes int
	drop   bool
}

func (m *fakeRytm) Inputs() []MIDIPort  { return []MIDIPort{{0, "Analog Rytm"}} }
func (m *fakeRytm) Outputs() []MIDIPort { return m.Inputs() }
func (m *fakeRytm) Close()              {}
func (m *fakeRytm) Request(in, out int, q []byte) ([]byte, error) {
	if !bytes.Equal(q, WorkingRequest(m.d.Object, 0)) {
		panic("unexpected request")
	}
	return EncodeSysEx(m.d), nil
}
func (m *fakeRytm) Send(port int, data []byte, ro bool) error {
	if ro {
		panic("locked send")
	}
	d, e := decodeFrame(data)
	if e != nil {
		return e
	}
	if !d.IsWorking {
		panic("stored slot")
	}
	m.writes++
	if !m.drop {
		m.d = *d
	}
	return nil
}
func TestWorkingMemory(t *testing.T) {
	for obj, size := range map[SysExObject]int{SysExKit: 2610, SysExPattern: 13101, SysExSound: 162} {
		m := &fakeRytm{d: SysExDump{Object: obj, IsWorking: true, Raw: make([]byte, size)}}
		s := NewStudioState(t.TempDir(), m)
		s.MIDIInPort = 0
		s.MIDIOutPort = 0
		kind := string('0' + byte(obj))
		run(t, s, "device read", "kind", kind)
		if _, e := s.ExecuteCommand("device send", map[string]string{"kind": kind, "confirm": "working"}); e == nil {
			t.Fatal("locked send")
		}
		s.LiveKit.Tracks[0].Filter["FRQ"] = 75
		s.LivePattern.Tracks[0].Steps[0].Enabled = true
		s.ReadOnly = false
		m.d.Raw[3] = 3
		if _, e := s.ExecuteCommand("device send", map[string]string{"kind": kind, "confirm": "working"}); e == nil || m.writes != 0 {
			t.Fatal("stale send")
		}
		if !s.ReadOnly {
			t.Fatal("failed attempt must relock")
		}
		s.ReadOnly = false
		m.d.Raw[3] = 0
		run(t, s, "device send", "kind", kind, "confirm", "working")
		if !s.ReadOnly || m.writes != 1 || s.device.seen == nil {
			t.Fatal("verification failed")
		}
		name := s.SendHistory[0].BackupFile
		b, e := os.ReadFile(filepath.Join(s.dataDir, "Backups", name))
		if e != nil || !bytes.Equal(b, EncodeSysEx(SysExDump{Object: obj, IsWorking: true, Raw: make([]byte, size)})) {
			t.Fatal("backup differs")
		}
		s.ReadOnly = false
		run(t, s, "device send", "kind", kind, "confirm", "working", "restore", name)
		if !bytes.Equal(EncodeSysEx(m.d), b) {
			t.Fatal("restore failed")
		}
	}
}
func TestBadReadbackLocks(t *testing.T) {
	m := &fakeRytm{d: SysExDump{Object: SysExKit, IsWorking: true, Raw: make([]byte, 2682)}, drop: true}
	s := NewStudioState(t.TempDir(), m)
	s.MIDIInPort = 0
	s.MIDIOutPort = 0
	run(t, s, "device read", "kind", "0")
	s.LiveKit.Tracks[0].Level = 55
	s.ReadOnly = false
	run(t, s, "device send", "kind", "0", "confirm", "working")
	if !s.ReadOnly || s.device.seen != nil || !strings.Contains(s.StatusMessage, "Unbestätigt") {
		t.Fatal("lost write reported as success")
	}
}
func TestProjectFrames(t *testing.T) {
	path := os.Getenv("PULSRACK_TEST_SYX_DUMP")
	if path == "" {
		t.Skip("optional Rytm fixture")
	}
	data, e := os.ReadFile(path)
	if e != nil {
		t.Fatal(e)
	}
	s := NewStudioState(t.TempDir(), NewMIDIBackend())
	var count [3]int
	for len(data) > 0 {
		n := bytes.IndexByte(data, 247) + 1
		if n < 15 {
			t.Fatal("frame truncated")
		}
		frame := data[:n]
		data = data[n:]
		if frame[6] > 0x54 {
			continue
		}
		d, e := decodeFrame(frame)
		if e != nil {
			t.Fatal(e)
		}
		s.loadDump(d, 0)
		out, e := s.patch(*d, 0)
		if e != nil || !bytes.Equal(frame, EncodeSysEx(out)) {
			t.Fatalf("roundtrip %v %d", d.Object, d.Number)
		}
		count[d.Object]++
	}
	if count != [3]int{128, 128, 128} {
		t.Fatal(count)
	}
}

type fakeHTTP func(*http.Request) (*http.Response, error)

func (f fakeHTTP) RoundTrip(r *http.Request) (*http.Response, error) { return f(r) }
func TestCloud(t *testing.T) {
	for _, bpm := range []int{135, 999} {
		in := cloudInput{"test", "rhythm", "dummy"}
		result, e := propose(context.Background(), in, fakeHTTP(func(r *http.Request) (*http.Response, error) {
			b, _ := io.ReadAll(r.Body)
			if bytes.Contains(b, []byte(in.Key)) || r.URL.Host != "api.openai.com" || r.Header.Get("Authorization") != "Bearer dummy" {
				t.Fatal("request")
			}
			p, _ := json.Marshal(suggestion{"test", bpm, 3, 5, 16})
			reply, _ := json.Marshal(map[string]any{"choices": []any{map[string]any{"message": map[string]string{"content": string(p)}}}})
			return &http.Response{StatusCode: 200, Body: io.NopCloser(bytes.NewReader(reply))}, nil
		}))
		if bpm == 135 && (e != nil || result.BPM != 135) || bpm == 999 && e == nil {
			t.Fatal("invalid proposal handling")
		}
	}
}

func TestPatternEditsBothLayouts(t *testing.T) {
	for _, size := range []int{13101, 13205} {
		raw := make([]byte, size)
		l := patternLayout(raw)
		raw[l.locks] = 23
		p := readPattern(raw)
		p.BPM = 141.5
		p.Swing = 63
		p.Tracks[11].Length = 64
		step := StepTrig{Enabled: true, Accent: true, Velocity: 99, Micro: -5, Note: 7, Condition: "1:4"}
		p.Tracks[11].Steps[63] = step
		if e := writePattern(raw, p); e != nil {
			t.Fatal(e)
		}
		q := readPattern(raw)
		if q.BPM != p.BPM || q.Swing != 63 || q.Tracks[11].Length != 64 || q.Tracks[11].Steps[63] != step || raw[l.locks] != 23 {
			t.Fatal("pattern fields", size, q.Tracks[11].Steps[63])
		}
	}
}
