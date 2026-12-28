package main

import (
	"bytes"
	"encoding/json"
	"strings"
	"testing"
)

func TestMIDIWriteGateEnforcesReadOnly(t *testing.T) {
	idReq := IdentityRequest(0x01, 42)
	kitReq := WorkingRequest(SysExKit, 0)
	storedSoundReq := StoredRequest(SysExSound, 7)

	if !MIDIWriteGateAllows(idReq, true) {
		t.Fatal("expected identity read request to pass MIDIWriteGate")
	}
	if !MIDIWriteGateAllows(kitReq, true) {
		t.Fatal("expected working kit read request to pass MIDIWriteGate")
	}
	if !MIDIWriteGateAllows(storedSoundReq, true) {
		t.Fatal("expected stored sound read request to pass MIDIWriteGate")
	}

	// Piggybacked bytes or CC/NRPN/Note/SysEx dump writes must be blocked when readOnly == true
	piggy := append(append([]byte{}, kitReq...), 0x90, 60, 100)
	if MIDIWriteGateAllows(piggy, true) {
		t.Fatal("piggybacked bytes must be rejected by MIDIWriteGate")
	}
	if MIDIWriteGateAllows(CCBytes(0, 74, 64), true) {
		t.Fatal("CC write must be rejected when readOnly is true")
	}
	dump := EncodeSysEx(SysExDump{Object: SysExKit, IsWorking: true, Number: 0, Raw: make([]byte, 128)})
	if MIDIWriteGateAllows(dump, true) {
		t.Fatal("SysEx write dump must be rejected when readOnly is true")
	}
	if !MIDIWriteGateAllows(dump, false) {
		t.Fatal("SysEx write dump should be allowed when readOnly is explicitly unlocked")
	}
}

func TestElektronSysExRoundTripAndDamageRejection(t *testing.T) {
	raw := make([]byte, 2610)
	for i := range raw {
		raw[i] = byte(i % 256)
	}
	frame := EncodeSysEx(SysExDump{Object: SysExKit, IsWorking: true, Number: 3, Raw: raw})
	for _, b := range frame[1 : len(frame)-1] {
		if b >= 0x80 {
			t.Fatalf("found non-7-bit byte 0x%X inside SysEx frame", b)
		}
	}
	parsed, err := ParseSysEx(frame)
	if err != nil {
		t.Fatalf("unexpected parse error: %v", err)
	}
	if parsed.Object != SysExKit || !parsed.IsWorking || parsed.Number != 3 || !bytes.Equal(parsed.Raw, raw) {
		t.Fatal("round-tripped SysEx dump did not match input")
	}

	frame[25] ^= 0x01
	if _, err := ParseSysEx(frame); err == nil {
		t.Fatal("corrupted SysEx frame must be rejected by checksum")
	}
}

func TestAllowsTransportBlocksCleartextRemoteKeys(t *testing.T) {
	if !AllowsTransport("https://api.openai.com/v1/chat/completions", true) {
		t.Fatal("HTTPS endpoint with key should be allowed")
	}
	if !AllowsTransport("http://127.0.0.1:11434/v1/chat/completions", true) {
		t.Fatal("localhost HTTP endpoint should be allowed")
	}
	if AllowsTransport("http://example.com/v1/chat/completions", true) {
		t.Fatal("remote cleartext HTTP endpoint with API key must be blocked")
	}
}

func TestWindowsNeverSendsAFakeKitDumpAndMapsNRPNCorrectly(t *testing.T) {
	st := NewStudioState(t.TempDir(), NewMIDIBackend())
	st.ReadOnly = false
	st.MIDIOutPort = 0
	if _, err := st.ExecuteCommand("midi send kit", nil); err == nil {
		t.Fatal("midi send kit must be refused: the Windows edition cannot build a real Rytm kit dump")
	}
	if b, ok := liveNRPNLSB("filter", "FRQ"); !ok || b != 16+4 {
		t.Fatalf("filter FRQ must map to NRPN LSB 20, got %d ok=%v", b, ok)
	}
	if b, ok := liveNRPNLSB("amp", "VOL"); !ok || b != 24+7 {
		t.Fatalf("amp VOL must map to NRPN LSB 31, got %d ok=%v", b, ok)
	}
	if _, ok := liveNRPNLSB("synth", "TUN"); ok {
		t.Fatal("bipolar synth parameters must not be sent live")
	}
	// A real Rytm dump must be recognised and refused instead of being misread as JSON.
	frame := EncodeSysEx(SysExDump{Object: SysExKit, IsWorking: true, Raw: make([]byte, 2610)})
	st.mu.Lock()
	err := st.importBytesLocked("x.syx", frame)
	st.mu.Unlock()
	if err == nil {
		t.Fatal("binary Rytm dump import must be refused on Windows")
	}
}

func TestEuclideanMorphAndMCPServer(t *testing.T) {
	dir := t.TempDir()
	st := NewStudioState(dir, NewMIDIBackend())
	if !st.ReadOnly {
		t.Fatal("StudioState must start in ReadOnly mode")
	}

	// Lock Track 1 and verify MorphKits preserves it while morphing unlocked Track 2
	st.LiveKit.Tracks[0].Locked = true
	st.LiveKit.Tracks[0].Level = 111
	a := defaultKit("A")
	b := defaultKit("B")
	a.Tracks[0].Level = 10
	b.Tracks[0].Level = 90
	a.Tracks[1].Level = 20
	b.Tracks[1].Level = 100
	MorphKits(&st.LiveKit, a, b, 50)
	if st.LiveKit.Tracks[0].Level != 111 {
		t.Fatalf("locked track 1 changed to %d", st.LiveKit.Tracks[0].Level)
	}
	if st.LiveKit.Tracks[1].Level != 60 {
		t.Fatalf("expected morphed track 2 level 60, got %d", st.LiveKit.Tracks[1].Level)
	}

	// Verify MCP stdio JSON-RPC initialize + tools/call
	reqLines := strings.Join([]string{
		`{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18"}}`,
		`{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"tracks_update","arguments":{"track":2,"machine":"SY Raw","level":118}}}`,
	}, "\n") + "\n"
	var out bytes.Buffer
	ServeMCP(st, strings.NewReader(reqLines), &out)
	lines := strings.Split(strings.TrimSpace(out.String()), "\n")
	if len(lines) != 2 {
		t.Fatalf("expected 2 MCP responses, got %d: %s", len(lines), out.String())
	}
	var resp2 map[string]any
	if err := json.Unmarshal([]byte(lines[1]), &resp2); err != nil {
		t.Fatal(err)
	}
	if st.LiveKit.Tracks[1].Machine != "SY Raw" || st.LiveKit.Tracks[1].Level != 118 {
		t.Fatalf("MCP tool call did not update track 2: %+v", st.LiveKit.Tracks[1])
	}
}
