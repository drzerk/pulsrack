package main

import (
	"bytes"
	"encoding/json"
	"errors"
	"fmt"
	"math"
	"math/rand/v2"
	"net/url"
	"os"
	"path/filepath"
	"slices"
	"strings"
	"sync"
	"time"
)

// ElektronIdentityHead is F0 00 20 3C 10 00 (undocumented device/OS query verified on A4 MKII & Rytm MKII).
var ElektronIdentityHead = []byte{0xF0, 0x00, 0x20, 0x3C, 0x10, 0x00}

// ElektronRytmHead is F0 00 20 3C 07 00 (Analog Rytm MKI/MKII SysEx family).
var ElektronRytmHead = []byte{0xF0, 0x00, 0x20, 0x3C, 0x07, 0x00}

// SysExObject represents Analog Rytm dump object families.
type SysExObject uint8

const (
	SysExKit     SysExObject = 0
	SysExSound   SysExObject = 1
	SysExPattern SysExObject = 2
)

func (o SysExObject) StoredID() byte         { return 0x52 + byte(o) }
func (o SysExObject) WorkingID() byte        { return 0x58 + byte(o) }
func (o SysExObject) WorkingRequestID() byte { return 0x68 + byte(o) }
func (o SysExObject) StoredRequestID() byte  { return 0x62 + byte(o) }
func (o SysExObject) Title() string {
	switch o {
	case SysExKit:
		return "Kit"
	case SysExSound:
		return "Sound"
	default:
		return "Pattern"
	}
}

// WorkingRequest builds an exact 15-byte read-only dump request for working memory.
func WorkingRequest(obj SysExObject, number byte) []byte {
	return buildRequest(obj.WorkingRequestID(), number)
}

// StoredRequest builds an exact 15-byte read-only dump request for a stored slot (0..127).
func StoredRequest(obj SysExObject, number byte) []byte {
	return buildRequest(obj.StoredRequestID(), number)
}

func buildRequest(id byte, number byte) []byte {
	out := make([]byte, 0, 15)
	out = append(out, ElektronRytmHead...)
	out = append(out, id, 0x01, 0x01, number&0x7F, 0x00, 0x00, 0x00, 0x05, 0xF7)
	return out
}

// IdentityRequest builds a read-only device (0x01) or firmware (0x02) query frame.
func IdentityRequest(question byte, seq uint16) []byte {
	msg := []byte{byte(seq >> 8), byte(seq & 0xFF), 0, 0, question}
	packed := Pack7Bit(msg)
	out := make([]byte, 0, len(ElektronIdentityHead)+len(packed)+1)
	out = append(out, ElektronIdentityHead...)
	out = append(out, packed...)
	out = append(out, 0xF7)
	return out
}

// IsIdentityRequest checks byte-for-byte that data is exclusively a device or firmware read query.
func IsIdentityRequest(data []byte) bool {
	if len(data) <= len(ElektronIdentityHead)+1 || !bytes.HasPrefix(data, ElektronIdentityHead) || data[len(data)-1] != 0xF7 {
		return false
	}
	body := data[len(ElektronIdentityHead) : len(data)-1]
	for _, b := range body {
		if b >= 0x80 {
			return false
		}
	}
	msg := Unpack7Bit(body)
	if len(msg) != 5 || msg[2] != 0 || msg[3] != 0 || (msg[4] != 0x01 && msg[4] != 0x02) {
		return false
	}
	seq := uint16(msg[0])<<8 | uint16(msg[1])
	return bytes.Equal(data, IdentityRequest(msg[4], seq))
}

// MIDIWriteGate enforces "Nur Lesen": only byte-exact read requests may leave the PC while readOnly is true.
func MIDIWriteGateAllows(data []byte, readOnly bool) bool {
	if !readOnly {
		return true
	}
	return IsReadRequest(data)
}

// IsReadRequest returns true only for byte-exact Elektron identity or Rytm dump requests.
func IsReadRequest(data []byte) bool {
	if IsIdentityRequest(data) {
		return true
	}
	if len(data) != 15 {
		return false
	}
	num := data[9]
	for _, obj := range []SysExObject{SysExKit, SysExSound, SysExPattern} {
		if bytes.Equal(data, WorkingRequest(obj, num)) || bytes.Equal(data, StoredRequest(obj, num)) {
			return true
		}
	}
	return false
}

// Pack7Bit packs 8-bit bytes into Elektron's 7-bit SysEx blocks (1 MSB header per 7 payload bytes).
func Pack7Bit(raw []byte) []byte {
	out := make([]byte, 0, (len(raw)*8+6)/7)
	for i := 0; i < len(raw); i += 7 {
		chunkLen := min(7, len(raw)-i)
		var msb byte
		for j := 0; j < chunkLen; j++ {
			if raw[i+j]&0x80 != 0 {
				msb |= 1 << (6 - j)
			}
		}
		out = append(out, msb)
		for j := 0; j < chunkLen; j++ {
			out = append(out, raw[i+j]&0x7F)
		}
	}
	return out
}

// Unpack7Bit reverses Elektron's 7-bit SysEx packing back into 8-bit data.
func Unpack7Bit(packed []byte) []byte {
	out := make([]byte, 0, len(packed)*7/8+1)
	for i := 0; i < len(packed); {
		msb := packed[i]
		i++
		chunkLen := min(7, len(packed)-i)
		for j := 0; j < chunkLen; j++ {
			high := ((msb >> (6 - j)) & 0x01) << 7
			out = append(out, (packed[i+j]&0x7F)|high)
		}
		i += chunkLen
	}
	return out
}

// SysExDump holds a decoded Elektron Analog Rytm SysEx frame.
type SysExDump struct {
	Object    SysExObject
	IsWorking bool
	Number    byte
	Raw       []byte
}

// EncodeSysEx builds a checksummed Elektron Analog Rytm SysEx frame.
func EncodeSysEx(d SysExDump) []byte {
	body := Pack7Bit(d.Raw)
	sum := 0
	for _, b := range body {
		sum = (sum + int(b)) & 0x3FFF
	}
	length := (len(body) + 5) & 0x3FFF
	id := d.Object.StoredID()
	if d.IsWorking {
		id = d.Object.WorkingID()
	}
	out := make([]byte, 0, 10+len(body)+5)
	out = append(out, ElektronRytmHead...)
	out = append(out, id, 0x01, 0x01, d.Number&0x7F)
	out = append(out, body...)
	out = append(out, byte(sum>>7), byte(sum&0x7F), byte(length>>7), byte(length&0x7F), 0xF7)
	return out
}

// ParseSysEx validates header, 7-bit range, 14-bit checksum, and length before unpacking.
func ParseSysEx(frame []byte) (*SysExDump, error) {
	if len(frame) <= 15 || !bytes.HasPrefix(frame, ElektronRytmHead) || frame[len(frame)-1] != 0xF7 {
		return nil, errors.New("kein gültiger Analog-Rytm-SysEx-Rahmen")
	}
	id := frame[6]
	var matched *SysExObject
	isWorking := false
	for _, obj := range []SysExObject{SysExKit, SysExSound, SysExPattern} {
		if id == obj.StoredID() || id == obj.WorkingID() {
			o := obj
			matched = &o
			isWorking = id == obj.WorkingID()
			break
		}
	}
	if matched == nil {
		return nil, errors.New("unbekannter SysEx-Objekttyp")
	}
	end := len(frame) - 5
	body := frame[10:end]
	sum := 0
	for _, b := range body {
		if b >= 0x80 {
			return nil, errors.New("ungültiges 8-Bit-Byte im SysEx-Rumpf")
		}
		sum = (sum + int(b)) & 0x3FFF
	}
	expectedSum := int(frame[end])<<7 | int(frame[end+1])
	expectedLen := int(frame[end+2])<<7 | int(frame[end+3])
	if expectedSum != sum || expectedLen != len(frame)-10 {
		return nil, errors.New("SysEx-Prüfsumme oder Länge beschädigt")
	}
	return &SysExDump{
		Object:    *matched,
		IsWorking: isWorking,
		Number:    frame[9] & 0x7F,
		Raw:       Unpack7Bit(body),
	}, nil
}

// AllowsTransport enforces HTTPS whenever a non-empty API key is sent to a non-loopback endpoint.
func AllowsTransport(rawURL string, hasAPIKey bool) bool {
	u, err := url.Parse(rawURL)
	if err != nil {
		return false
	}
	scheme := strings.ToLower(u.Scheme)
	if !hasAPIKey {
		return scheme == "https" || scheme == "http"
	}
	if scheme == "https" {
		return true
	}
	if scheme != "http" {
		return false
	}
	host := strings.ToLower(u.Hostname())
	return host == "127.0.0.1" || host == "localhost" || host == "::1"
}

// NRPNBytes encodes a 4-CC 14-bit NRPN MIDI sequence.
func NRPNBytes(channel, paramMSB, paramLSB, valMSB, valLSB byte) []byte {
	st := 0xB0 | (channel & 0x0F)
	return []byte{
		st, 99, paramMSB & 0x7F,
		st, 98, paramLSB & 0x7F,
		st, 6, valMSB & 0x7F,
		st, 38, valLSB & 0x7F,
	}
}

// CCBytes encodes a standard 3-byte MIDI Control Change message.
func CCBytes(channel, cc, val byte) []byte {
	return []byte{0xB0 | (channel & 0x0F), cc & 0x7F, val & 0x7F}
}

// All 34 Analog Rytm OS 1.70 synthesis machines and per-track hardware allow-lists.
var AllMachines = []string{
	"BD Hard", "BD Classic", "BD FM", "BD Plastic", "BD Silky", "BD Sharp", "BD Acoustic",
	"SD Hard", "SD Classic", "SD FM", "SD Natural", "SD Acoustic",
	"RS Hard", "RS Classic", "CP Classic", "BT Classic",
	"XT Classic", "CH Classic", "CH Metallic", "OH Classic", "OH Metallic", "HH Basic", "HH Lab",
	"CY Classic", "CY Metallic", "CY Ride", "CB Classic", "CB Metallic",
	"UT Noise", "UT Impulse", "SY Dual VCO", "SY Chip", "SY Raw", "Disable",
}

var TrackRoles = []struct {
	Number   int      `json:"number"`
	Code     string   `json:"code"`
	Default  string   `json:"defaultMachine"`
	Machines []string `json:"allowedMachines"`
}{
	{1, "BD", "BD Hard", []string{"BD Hard", "BD Classic", "BD FM", "BD Plastic", "BD Silky", "BD Sharp", "BD Acoustic", "SD Hard", "SD Classic", "SD FM", "SD Natural", "SD Acoustic", "UT Noise", "UT Impulse", "SY Dual VCO", "SY Chip", "SY Raw", "Disable"}},
	{2, "SD", "SD Natural", []string{"SD Hard", "SD Classic", "SD FM", "SD Natural", "SD Acoustic", "BD Hard", "BD Classic", "BD FM", "BD Plastic", "BD Silky", "BD Sharp", "BD Acoustic", "UT Noise", "UT Impulse", "SY Dual VCO", "SY Chip", "SY Raw", "Disable"}},
	{3, "RS", "RS Classic", []string{"RS Hard", "RS Classic", "CP Classic", "BD Hard", "BD Classic", "BD FM", "BD Plastic", "BD Silky", "BD Sharp", "SD Hard", "SD Classic", "SD FM", "SD Natural", "UT Noise", "UT Impulse", "SY Dual VCO", "SY Chip", "SY Raw", "Disable"}},
	{4, "CP", "CP Classic", []string{"CP Classic", "RS Hard", "RS Classic", "UT Noise", "UT Impulse", "SY Chip", "SY Raw", "Disable"}},
	{5, "BT", "BT Classic", []string{"BT Classic", "UT Noise", "UT Impulse", "SY Raw", "Disable"}},
	{6, "LT", "XT Classic", []string{"XT Classic", "UT Noise", "UT Impulse", "SY Raw", "Disable"}},
	{7, "MT", "XT Classic", []string{"XT Classic", "UT Noise", "UT Impulse", "SY Raw", "Disable"}},
	{8, "HT", "XT Classic", []string{"XT Classic", "UT Noise", "UT Impulse", "SY Raw", "Disable"}},
	{9, "CH", "CH Classic", []string{"CH Classic", "CH Metallic", "OH Classic", "OH Metallic", "HH Basic", "HH Lab", "UT Noise", "UT Impulse", "SY Raw", "Disable"}},
	{10, "OH", "OH Classic", []string{"OH Classic", "OH Metallic", "CH Classic", "CH Metallic", "HH Basic", "HH Lab", "UT Noise", "UT Impulse", "SY Raw", "Disable"}},
	{11, "CY", "CY Classic", []string{"CY Classic", "CY Metallic", "CY Ride", "CB Classic", "CB Metallic", "UT Noise", "UT Impulse", "SY Raw", "Disable"}},
	{12, "CB", "CB Classic", []string{"CB Classic", "CB Metallic", "CY Classic", "CY Metallic", "CY Ride", "UT Noise", "UT Impulse", "SY Raw", "Disable"}},
}

type ParamMap map[string]int

type DrumTrack struct {
	Number  int      `json:"number"`
	Role    string   `json:"role"`
	Machine string   `json:"machine"`
	Level   int      `json:"level"`
	Pan     int      `json:"pan"`
	Muted   bool     `json:"muted"`
	Soloed  bool     `json:"soloed"`
	Locked  bool     `json:"locked"`
	Trig    ParamMap `json:"trig"`
	Synth   ParamMap `json:"synth"`
	Sample  ParamMap `json:"sample"`
	Filter  ParamMap `json:"filter"`
	Amp     ParamMap `json:"amp"`
	LFO     ParamMap `json:"lfo"`
}

type MacroEntry struct {
	Track int    `json:"track"`
	Page  string `json:"page"`
	Param string `json:"param"`
	Value int    `json:"value"`
}

type RytmKitState struct {
	Name         string           `json:"name"`
	Locked       bool             `json:"locked"`
	Tracks       [12]DrumTrack    `json:"tracks"`
	DelaySend    int              `json:"delaySend"`
	ReverbSend   int              `json:"reverbSend"`
	DistDrive    int              `json:"distDrive"`
	CompMix      int              `json:"compMix"`
	Scenes       [12][]MacroEntry `json:"scenes"`
	Performances [12][]MacroEntry `json:"performances"`
	ActiveScene  int              `json:"activeScene"` // 0 = off, 1..12
	PerfDepths   [12]int          `json:"perfDepths"`
}

type StepTrig struct {
	Cutoff    *int   `json:"cutoff,omitempty"`
	Volume    *int   `json:"volume,omitempty"`
	Enabled   bool   `json:"enabled"`
	Accent    bool   `json:"accent"`
	Velocity  int    `json:"velocity"`
	Note      int    `json:"note"`
	Micro     int    `json:"micro"`
	Condition string `json:"condition"`
}

type PatternTrack struct {
	Length int          `json:"length"`
	Pulses int          `json:"pulses"`
	Steps  [64]StepTrig `json:"steps"`
}

type RytmPatternState struct {
	Name   string           `json:"name"`
	BPM    float64          `json:"bpm"`
	Swing  int              `json:"swing"`
	Length int              `json:"length"`
	Tracks [12]PatternTrack `json:"tracks"`
}

type A4Voice struct {
	Number int    `json:"number"`
	Name   string `json:"name"`
	Wave1  string `json:"wave1"`
	Wave2  string `json:"wave2"`
	Cutoff int    `json:"cutoff"`
	Reso   int    `json:"reso"`
	EnvMod int    `json:"envMod"`
	Attack int    `json:"attack"`
	Decay  int    `json:"decay"`
	Chorus int    `json:"chorus"`
	Delay  int    `json:"delay"`
	Reverb int    `json:"reverb"`
}

type A4KitState struct {
	Name   string     `json:"name"`
	Flavor string     `json:"flavor"`
	Root   string     `json:"root"`
	Scale  string     `json:"scale"`
	Voices [4]A4Voice `json:"voices"`
}

type ProjectSlot struct {
	Code    string           `json:"code"`
	KitName string           `json:"kitName"`
	A4Name  string           `json:"a4Name"`
	Kit     RytmKitState     `json:"kit"`
	Pattern RytmPatternState `json:"pattern"`
	A4Kit   A4KitState       `json:"a4Kit"`
	Filled  bool             `json:"filled"`
}

type SetlistEntry struct {
	Phase   int              `json:"phase"`
	Title   string           `json:"title"`
	BPM     float64          `json:"bpm"`
	Bars    int              `json:"bars"`
	Notes   string           `json:"notes"`
	Kit     RytmKitState     `json:"kit"`
	Pattern RytmPatternState `json:"pattern"`
	A4Kit   A4KitState       `json:"a4Kit"`
}

type SendRecord struct {
	Timestamp  string `json:"timestamp"`
	Object     string `json:"object"`
	Outcome    string `json:"outcome"`
	BackupFile string `json:"backupFile"`
}

type StudioState struct {
	device        transfer
	fileDump      *SysExDump
	fileTrack     int
	undo, redo    []revision
	tour          int
	mu            sync.Mutex
	ReadOnly      bool              `json:"readOnly"`
	RigMode       string            `json:"rigMode"`
	SelectedTrack int               `json:"selectedTrack"`
	MIDIOutPort   int               `json:"midiOutPort"`
	MIDIInPort    int               `json:"midiInPort"`
	Playing       bool              `json:"playing"`
	LiveKit       RytmKitState      `json:"liveKit"`
	Snapshots     [12]*RytmKitState `json:"snapshots"`
	LivePattern   RytmPatternState  `json:"livePattern"`
	LiveA4        A4KitState        `json:"liveA4"`
	ProjectA      [128]ProjectSlot  `json:"projectA"`
	ProjectB      [128]ProjectSlot  `json:"projectB"`
	SetlistTitle  string            `json:"setlistTitle"`
	Setlist       []SetlistEntry    `json:"setlist"`
	KitsLibrary   []RytmKitState    `json:"kitsLibrary"`
	SendHistory   []SendRecord      `json:"sendHistory"`
	StatusMessage string            `json:"statusMessage"`
	dataDir       string
	midi          MIDIBackend
}

func NewStudioState(dataDir string, midi MIDIBackend) *StudioState {
	if dataDir == "" {
		cfg, err := os.UserConfigDir()
		if err != nil {
			cfg = os.TempDir()
		}
		dataDir = filepath.Join(cfg, "Pulsrack")
	}
	_ = os.MkdirAll(filepath.Join(dataDir, "Backups"), 0o700)
	s := &StudioState{
		ReadOnly:      true, // Hardware protection: always starts in "Nur Lesen"!
		RigMode:       "Both",
		SelectedTrack: 1,
		MIDIOutPort:   -1,
		MIDIInPort:    -1,
		LiveKit:       defaultKit("BERLIN WAREHOUSE"),
		LivePattern:   defaultPattern(),
		LiveA4:        defaultA4Kit(),
		SetlistTitle:  "Warehouse Live Arc",
		StatusMessage: "Bereit · Nur Lesen aktiv (MIDIWriteGate schützt angeschlossene Hardware)",
		dataDir:       dataDir,
		midi:          midi,
	}
	for i := range 128 {
		code := fmt.Sprintf("%c%02d", 'A'+(i/16), (i%16)+1)
		s.ProjectA[i].Code = code
		s.ProjectB[i].Code = code
	}
	s.ProjectA[0] = ProjectSlot{Code: "A01", KitName: s.LiveKit.Name, A4Name: s.LiveA4.Name, Kit: *cloneKit(s.LiveKit), Pattern: s.LivePattern, A4Kit: s.LiveA4, Filled: true}
	sub := defaultKit("DUB SUBS 170")
	s.RollFlavorOnKit(&sub, "Subs", true)
	s.ProjectA[1] = ProjectSlot{Code: "A02", KitName: sub.Name, A4Name: "DUB CHORDS", Kit: *cloneKit(sub), Pattern: s.LivePattern, A4Kit: s.LiveA4, Filled: true}
	s.Snapshots[0] = cloneKit(s.LiveKit)
	s.Snapshots[1] = cloneKit(sub)
	s.KitsLibrary = []RytmKitState{*cloneKit(s.LiveKit), *cloneKit(sub)}
	s.loadFromDisk()
	s.loadTour()
	s.Playing = false
	s.ReadOnly = true // Never persist an unlocked write gate across app restarts!
	return s
}

func cloneKit(k RytmKitState) *RytmKitState {
	b, _ := json.Marshal(k)
	var out RytmKitState
	_ = json.Unmarshal(b, &out)
	return &out
}

func defaultKit(name string) RytmKitState {
	var k RytmKitState
	k.Name = name
	k.DelaySend = 28
	k.ReverbSend = 34
	k.DistDrive = 18
	k.CompMix = 42
	for i, r := range TrackRoles {
		k.Tracks[i] = DrumTrack{
			Number:  r.Number,
			Role:    r.Code,
			Machine: r.Default,
			Level:   100,
			Pan:     0,
			Trig:    ParamMap{"NOTE": 0, "VEL": 100, "LEN": 32},
			Synth:   ParamMap{"TUN": 0, "SWP": 48, "DEC": 54, "SYM": 0, "WAV": 1, "LEV": 105},
			Sample:  ParamMap{"TUN": 0, "FIN": 0, "BR": 0, "SMP": 0, "STA": 0, "END": 120, "LOP": 0, "LEV": 0},
			Filter:  ParamMap{"ATK": 0, "DEC": 64, "SUS": 0, "REL": 40, "FRQ": 88, "RES": 22, "TYP": 0, "ENV": 24},
			Amp:     ParamMap{"ATK": 0, "HLD": 16, "DEC": 68, "OVR": 14, "DEL": 12, "REV": 16, "PAN": 0, "VOL": 110},
			LFO:     ParamMap{"SPD": 48, "MUL": 4, "FAD": 0, "DST": 20, "WAV": 0, "SPH": 0, "MOD": 0, "DEP": 0},
		}
	}
	k.Scenes[0] = []MacroEntry{{Track: 1, Page: "filter", Param: "FRQ", Value: 42}, {Track: 9, Page: "amp", Param: "DEL", Value: 72}}
	k.Performances[0] = []MacroEntry{{Track: 1, Page: "amp", Param: "OVR", Value: 45}, {Track: 2, Page: "amp", Param: "REV", Value: 50}}
	return k
}

func defaultPattern() RytmPatternState {
	var p RytmPatternState
	p.Name = "A01 HYPNOTIC"
	p.BPM = 134
	p.Swing = 52
	p.Length = 16
	for t := range 12 {
		p.Tracks[t].Length = 16
		for s := range 64 {
			p.Tracks[t].Steps[s] = StepTrig{Velocity: 100, Condition: "100%"}
		}
	}
	// Classic 4/4 kick on T1, offbeat hats on T10, 5/16 Euclidean hats on T9, clap on 5 & 13
	for _, s := range []int{0, 4, 8, 12} {
		p.Tracks[0].Steps[s].Enabled = true
	}
	for _, s := range []int{4, 12} {
		p.Tracks[3].Steps[s].Enabled = true
	}
	for _, s := range []int{2, 6, 10, 14} {
		p.Tracks[9].Steps[s].Enabled = true
	}
	ApplyEuclidean(&p.Tracks[8], 5, 16, 0)
	return p
}

func defaultA4Kit() A4KitState {
	return A4KitState{
		Name:   "BERLIN FOUR",
		Flavor: "Dub Chords",
		Root:   "F",
		Scale:  "Minor",
		Voices: [4]A4Voice{
			{1, "Sub Bass", "Saw", "Sub -1", 46, 24, 38, 2, 52, 8, 12, 10},
			{2, "Dub Chord", "Pulse", "Fifth +7", 58, 32, 44, 6, 68, 36, 64, 58},
			{3, "Hypno Lead", "Saw", "Tri", 72, 40, 52, 4, 48, 22, 46, 38},
			{4, "Dark Drone", "Saw", "Pulse", 38, 18, 20, 48, 110, 54, 34, 84},
		},
	}
}

// Bjorklund / Bresenham Euclidean step distributor.
func EuclideanSteps(pulses, steps, rotate int) []bool {
	if steps <= 0 {
		return nil
	}
	pulses = max(0, min(steps, pulses))
	out := make([]bool, steps)
	if pulses == 0 {
		return out
	}
	for i := range steps {
		idx := (i + rotate%steps + steps) % steps
		out[idx] = (i*pulses)%steps < pulses
	}
	return out
}

func ApplyEuclidean(track *PatternTrack, pulses, steps, rotate int) {
	steps = max(1, min(64, steps))
	pulses = max(0, min(steps, pulses))
	track.Length = steps
	track.Pulses = pulses
	pat := EuclideanSteps(pulses, steps, rotate)
	for i := range 64 {
		track.Steps[i].Enabled = pat[i%steps]
		if track.Steps[i].Velocity == 0 {
			track.Steps[i].Velocity = 100
		}
		if track.Steps[i].Condition == "" {
			track.Steps[i].Condition = "100%"
		}
	}
}

func (s *StudioState) RollFlavorOnKit(kit *RytmKitState, flavor string, swapMachines bool) {
	if kit.Locked {
		return
	}
	for i := range kit.Tracks {
		t := &kit.Tracks[i]
		if t.Locked {
			continue
		}
		switch strings.ToLower(flavor) {
		case "subs":
			if swapMachines && i == 0 {
				t.Machine = "BD Silky"
			}
			t.Filter["FRQ"] = clamp(48+rand.IntN(24), 0, 127)
			t.Filter["RES"] = clamp(18+rand.IntN(22), 0, 72) // Resonance safety cap!
			t.Synth["DEC"] = clamp(68+rand.IntN(36), 0, 127)
		case "dirty":
			if swapMachines && i == 0 {
				t.Machine = "SY Raw"
			}
			t.Amp["OVR"] = clamp(44+rand.IntN(52), 0, 127)
			t.Filter["RES"] = clamp(28+rand.IntN(34), 0, 78)
		case "dark":
			t.Filter["FRQ"] = clamp(34+rand.IntN(30), 0, 127)
			t.Amp["REV"] = clamp(28+rand.IntN(44), 0, 127)
		case "snap":
			t.Filter["ENV"] = clamp(42+rand.IntN(40), 0, 63)
			t.Synth["DEC"] = clamp(24+rand.IntN(28), 0, 127)
		case "sparkle":
			if swapMachines && (i == 8 || i == 9) {
				t.Machine = "HH Lab"
			}
			t.Filter["FRQ"] = clamp(88+rand.IntN(34), 0, 127)
			t.Amp["DEL"] = clamp(24+rand.IntN(36), 0, 127)
		default: // Tonal
			if swapMachines && i == 2 {
				t.Machine = "SY Dual VCO"
			}
			t.Synth["TUN"] = (rand.IntN(5) - 2) * 5
		}
	}
}

// MorphKits interpolates unlocked continuous parameters between slotA and slotB (0..100%), respecting locks.
func MorphKits(base *RytmKitState, a, b RytmKitState, percent int) {
	if base.Locked {
		return
	}
	t := float64(clamp(percent, 0, 100)) / 100.0
	lerp := func(x, y int) int { return int(math.Round(float64(x)*(1-t) + float64(y)*t)) }
	base.DelaySend = lerp(a.DelaySend, b.DelaySend)
	base.ReverbSend = lerp(a.ReverbSend, b.ReverbSend)
	base.DistDrive = lerp(a.DistDrive, b.DistDrive)
	base.CompMix = lerp(a.CompMix, b.CompMix)
	for i := range 12 {
		if base.Tracks[i].Locked {
			continue
		}
		base.Tracks[i].Level = lerp(a.Tracks[i].Level, b.Tracks[i].Level)
		base.Tracks[i].Pan = lerp(a.Tracks[i].Pan, b.Tracks[i].Pan)
		for k, va := range a.Tracks[i].Synth {
			if vb, ok := b.Tracks[i].Synth[k]; ok {
				base.Tracks[i].Synth[k] = lerp(va, vb)
			}
		}
		for k, va := range a.Tracks[i].Filter {
			if vb, ok := b.Tracks[i].Filter[k]; ok {
				base.Tracks[i].Filter[k] = lerp(va, vb)
			}
		}
		for k, va := range a.Tracks[i].Amp {
			if vb, ok := b.Tracks[i].Amp[k]; ok {
				base.Tracks[i].Amp[k] = lerp(va, vb)
			}
		}
		for k, va := range a.Tracks[i].LFO {
			if vb, ok := b.Tracks[i].LFO[k]; ok {
				base.Tracks[i].LFO[k] = lerp(va, vb)
			}
		}
	}
}

func (s *StudioState) ApplyA4Recipe(flavor, root, scale string) {
	if root != "" {
		s.LiveA4.Root = root
	}
	if scale != "" {
		s.LiveA4.Scale = scale
	}
	s.LiveA4.Flavor = flavor
	switch strings.ToLower(flavor) {
	case "acid 303":
		s.LiveA4.Voices[0] = A4Voice{1, "Acid 303", "Saw", "Off", 42, 86, 62, 1, 38, 6, 36, 18}
	case "sub bass":
		s.LiveA4.Voices[0] = A4Voice{1, "Deep Sub", "Tri", "Sub -1", 32, 16, 22, 2, 64, 0, 0, 6}
	case "berlin lead":
		s.LiveA4.Voices[2] = A4Voice{3, "Berlin Lead", "Saw", "Pulse", 68, 48, 54, 3, 52, 28, 52, 44}
	case "warm pad":
		s.LiveA4.Voices[3] = A4Voice{4, "Warm Pad", "Saw", "Saw", 52, 24, 28, 54, 112, 68, 42, 92}
	case "fm pluck":
		s.LiveA4.Voices[1] = A4Voice{2, "FM Pluck", "Tri", "Sine", 78, 36, 60, 0, 28, 22, 58, 40}
	default: // Dub Chords
		s.LiveA4.Voices[1] = A4Voice{2, "Dub Chords", "Pulse", "Fifth +7", 54, 38, 46, 5, 72, 40, 68, 64}
	}
}

func (s *StudioState) BuildLiveSet(title, arc string) []SetlistEntry {
	if title != "" {
		s.SetlistTitle = title
	}
	phases := []struct {
		Title string
		Bars  int
		Delta float64
		Notes string
		MaxT  int
	}{
		{"1 · Dunkler Einstieg", 64, -1, "Kick + Sub-Puls, Filter geschlossen, Spannung aufbauen", 3},
		{"2 · Hypnotischer Groove", 128, 0, "Offbeat-Hats & Percussion öffnen, Four-Bass auf Offbeats", 7},
		{"3 · Verdichtung & Break", 96, 1, "Delay-Feedback anheben, Kick auf Takt 81 muten", 10},
		{"4 · Dub-Melodie", 128, 1, "Analog Four Dub-Chords & Euklidische 5/16 Hats", 12},
		{"5 · Gipfel I", 128, 2, "Volle 12 Rytm-Spuren + Performance-Overdrive", 12},
		{"6 · Reduktion", 64, 0, "Zurück auf Kick, Rimshot & Fläche", 5},
		{"7 · Gipfel II", 128, 3, "SY Raw + HH Lab offen, maximale Energie", 12},
		{"8 · Ausklang", 64, 0, "Reverb-Fahne & schrittweises Muten bis Stille", 4},
	}
	if strings.EqualFold(arc, "classic") {
		phases = phases[:6]
	}
	entries := make([]SetlistEntry, 0, len(phases))
	for i, ph := range phases {
		kitCopy := *cloneKit(s.LiveKit)
		patCopy := s.LivePattern
		patCopy.BPM = clampFloat(s.LivePattern.BPM+ph.Delta, 60, 220)
		for t := range 12 {
			kitCopy.Tracks[t].Muted = t >= ph.MaxT
		}
		entries = append(entries, SetlistEntry{
			Phase:   i + 1,
			Title:   ph.Title,
			BPM:     patCopy.BPM,
			Bars:    ph.Bars,
			Notes:   ph.Notes,
			Kit:     kitCopy,
			Pattern: patCopy,
			A4Kit:   s.LiveA4,
		})
	}
	s.Setlist = entries
	return entries
}

func (s *StudioState) saveToDisk() error {
	path := filepath.Join(s.dataDir, "library.json")
	data, err := json.Marshal(s)
	if err != nil {
		return err
	}
	f, err := os.CreateTemp(s.dataDir, "library-*.tmp")
	if err != nil {
		return err
	}
	defer os.Remove(f.Name())
	_, err = f.Write(data)
	closeErr := f.Close()
	if err != nil {
		return err
	}
	if closeErr != nil {
		return closeErr
	}
	return os.Rename(f.Name(), path)
}

func (s *StudioState) loadFromDisk() {
	path := filepath.Join(s.dataDir, "library.json")
	data, err := os.ReadFile(path)
	if err != nil {
		return
	}
	s.restore(data)
}

func IsTrackMachineAllowed(trackNumber int, machine string) bool {
	if trackNumber < 1 || trackNumber > 12 {
		return false
	}
	return slices.Contains(TrackRoles[trackNumber-1].Machines, machine)
}

func clamp(v, lo, hi int) int {
	if v < lo {
		return lo
	}
	if v > hi {
		return hi
	}
	return v
}

func clampFloat(v, lo, hi float64) float64 {
	if v < lo {
		return lo
	}
	if v > hi {
		return hi
	}
	return v
}

func backupTimestamp() string {
	return time.Now().UTC().Format("20060102T150405Z")
}
