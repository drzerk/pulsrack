package main

import (
	"bytes"
	"crypto/rand"
	"embed"
	"encoding/base64"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"io"
	"net"
	"net/http"
	"os"
	"os/exec"
	"path/filepath"
	"runtime"
	"strconv"
	"strings"
	"time"
)

//go:embed ui/index.html ui/*.js
var embeddedUI embed.FS

type MIDIPort struct {
	ID   int    `json:"id"`
	Name string `json:"name"`
}

type MIDIBackend interface {
	Outputs() []MIDIPort
	Inputs() []MIDIPort
	Send(portID int, data []byte, readOnly bool) error
	Close()
}

func main() {
	midi := NewMIDIBackend()
	defer midi.Close()
	state := NewStudioState(os.Getenv("PULSRACK_DATA_DIR"), midi)

	if len(os.Args) > 1 {
		cmd := strings.ToLower(os.Args[1])
		switch cmd {
		case "mcp":
			ServeMCP(state, os.Stdin, os.Stdout)
			return
		case "status":
			out, _ := json.MarshalIndent(state.SnapshotSummary(), "", "  ")
			fmt.Println(string(out))
			return
		case "version", "--version", "-v":
			fmt.Println("Pulsrack 0.3.0 (Windows/Cross-Platform Studio & MCP Engine)")
			return
		case "help", "--help", "-h":
			fmt.Println("Pulsrack — Elektron Analog Rytm (OS 1.70) & Analog Four Studio")
			fmt.Println("Usage:")
			fmt.Println("  Pulsrack.exe              Launch native Studio UI window")
			fmt.Println("  Pulsrack.exe mcp          Run JSON-RPC 2.0 MCP Server over stdio")
			fmt.Println("  Pulsrack.exe status       Print current studio state as JSON")
			fmt.Println("  Pulsrack.exe version      Print version")
			return
		}
	}

	if err := runDesktopServer(state); err != nil {
		fmt.Fprintf(os.Stderr, "Pulsrack error: %v\n", err)
		os.Exit(1)
	}
}

func randomToken() string {
	b := make([]byte, 32)
	_, _ = rand.Read(b)
	return hex.EncodeToString(b)
}

func runDesktopServer(state *StudioState) error {
	token := randomToken()
	ln, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		return err
	}
	addr := "http://" + ln.Addr().String()

	rawHTML, err := embeddedUI.ReadFile("ui/index.html")
	if err != nil {
		return err
	}
	pageHTML := bytes.ReplaceAll(rawHTML, []byte("__PULSRACK_CSRF_TOKEN__"), []byte(token))

	mux := http.NewServeMux()
	for _, file := range []string{"studio.js", "extension.js", "processor.js"} {
		mux.HandleFunc("/"+file, func(w http.ResponseWriter, r *http.Request) {
			w.Header().Set("Content-Type", "text/javascript; charset=utf-8")
			js, _ := embeddedUI.ReadFile("ui/" + file)
			_, _ = w.Write(js)
		})
	}
	mux.HandleFunc("/", func(w http.ResponseWriter, r *http.Request) {
		if r.URL.Path != "/" {
			http.NotFound(w, r)
			return
		}
		w.Header().Set("Content-Type", "text/html; charset=utf-8")
		w.Header().Set("Content-Security-Policy", "default-src 'self'; style-src 'self' 'unsafe-inline'; script-src 'self' 'unsafe-inline' 'wasm-unsafe-eval'; media-src blob:; connect-src 'self'")
		w.Header().Set("X-Frame-Options", "DENY")
		_, _ = w.Write(pageHTML)
	})

	requireAuth := func(h func(http.ResponseWriter, *http.Request)) http.HandlerFunc {
		return func(w http.ResponseWriter, r *http.Request) {
			if r.Header.Get("X-Pulsrack-Token") != token {
				http.Error(w, "unauthorized IPC token", http.StatusForbidden)
				return
			}
			w.Header().Set("Content-Type", "application/json; charset=utf-8")
			h(w, r)
		}
	}

	mux.HandleFunc("/api/cloud", requireAuth(cloudHandler))
	mux.HandleFunc("/api/frame", requireAuth(func(w http.ResponseWriter, r *http.Request) {
		state.mu.Lock()
		defer state.mu.Unlock()
		b, e := state.exportFrame(r.URL.Query().Get("source"))
		if e != nil {
			w.WriteHeader(400)
			json.NewEncoder(w).Encode(map[string]string{"error": e.Error()})
			return
		}
		json.NewEncoder(w).Encode(map[string][]byte{"data": b})
	}))
	writeState := func(w http.ResponseWriter) {
		state.mu.Lock()
		defer state.mu.Unlock()
		resp := map[string]any{
			"state": state,
			"seen":  state.device.seen != nil, "imported": state.fileDump != nil,
			"deviceKind": state.device.kind, "deviceTrack": state.device.track,
			"backups": state.backups(), "tour": state.tour, "undo": labels(state.undo), "redo": labels(state.redo),
			"midiOutputs":  state.midi.Outputs(),
			"midiInputs":   state.midi.Inputs(),
			"trackCatalog": TrackRoles,
			"allMachines":  AllMachines,
		}
		_ = json.NewEncoder(w).Encode(resp)
	}

	mux.HandleFunc("/api/state", requireAuth(func(w http.ResponseWriter, r *http.Request) {
		writeState(w)
	}))

	mux.HandleFunc("/api/action", requireAuth(func(w http.ResponseWriter, r *http.Request) {
		if r.Method != http.MethodPost {
			http.Error(w, "method not allowed", http.StatusMethodNotAllowed)
			return
		}
		body, err := io.ReadAll(io.LimitReader(r.Body, 12<<20))
		if err != nil {
			http.Error(w, "invalid payload", http.StatusBadRequest)
			return
		}
		var req struct {
			Command string            `json:"command"`
			Args    map[string]string `json:"args"`
		}
		if err := json.Unmarshal(body, &req); err != nil {
			http.Error(w, "bad json", http.StatusBadRequest)
			return
		}
		if _, err := state.ExecuteCommand(req.Command, req.Args); err != nil {
			w.WriteHeader(http.StatusBadRequest)
			_ = json.NewEncoder(w).Encode(map[string]any{"error": err.Error()})
			return
		}
		writeState(w)
	}))

	mux.HandleFunc("/api/syx-export", requireAuth(func(w http.ResponseWriter, _ *http.Request) {
		state.mu.Lock()
		// Pulsrack project format (JSON). This is NOT an Elektron device dump and must never be sent to hardware.
		raw, _ := json.MarshalIndent(map[string]any{
			"liveKit":     state.LiveKit,
			"livePattern": state.LivePattern,
			"liveA4":      state.LiveA4,
		}, "", "  ")
		name := strings.ReplaceAll(state.LiveKit.Name, " ", "_") + ".pulsrackproj"
		state.mu.Unlock()
		_ = json.NewEncoder(w).Encode(map[string]any{
			"filename": name,
			"base64":   base64.StdEncoding.EncodeToString(raw),
			"bytes":    len(raw),
		})
	}))

	mux.HandleFunc("/api/syx-import", requireAuth(func(w http.ResponseWriter, r *http.Request) {
		body, err := io.ReadAll(io.LimitReader(r.Body, 8<<20))
		if err != nil {
			http.Error(w, "invalid upload", http.StatusBadRequest)
			return
		}
		var req struct {
			Filename string `json:"filename"`
			Base64   string `json:"base64"`
		}
		if err := json.Unmarshal(body, &req); err != nil {
			http.Error(w, "bad json", http.StatusBadRequest)
			return
		}
		rawBytes, err := base64.StdEncoding.DecodeString(req.Base64)
		if err != nil {
			http.Error(w, "bad base64", http.StatusBadRequest)
			return
		}
		state.mu.Lock()
		before := state.capture("Import")
		err = state.importBytesLocked(req.Filename, rawBytes)
		if err == nil {
			state.remember(before)
			err = state.saveToDisk()
		}
		state.mu.Unlock()
		if err != nil {
			w.WriteHeader(http.StatusBadRequest)
			_ = json.NewEncoder(w).Encode(map[string]any{"error": err.Error()})
			return
		}
		writeState(w)
	}))

	go func() {
		time.Sleep(180 * time.Millisecond)
		openAppWindow(addr)
	}()

	srv := &http.Server{
		Handler: http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
			if r.Host != ln.Addr().String() {
				http.Error(w, "invalid host", 403)
				return
			}
			mux.ServeHTTP(w, r)
		}),
		ReadHeaderTimeout: 5 * time.Second,
	}
	return srv.Serve(ln)
}

func openAppWindow(addr string) {
	if runtime.GOOS == "windows" {
		// Prefer Microsoft Edge App Mode (preinstalled on Windows 10/11) for a native frameless desktop window.
		candidates := []string{
			filepath.Join(os.Getenv("ProgramFiles(x86)"), `Microsoft\Edge\Application\msedge.exe`),
			filepath.Join(os.Getenv("ProgramFiles"), `Microsoft\Edge\Application\msedge.exe`),
			filepath.Join(os.Getenv("ProgramFiles"), `Google\Chrome\Application\chrome.exe`),
		}
		for _, bin := range candidates {
			if bin != "" {
				if _, err := os.Stat(bin); err == nil {
					_ = exec.Command(bin, "--app="+addr, "--window-size=1420,880").Start()
					return
				}
			}
		}
		_ = exec.Command("rundll32", "url.dll,FileProtocolHandler", addr).Start()
		return
	}
	if runtime.GOOS == "darwin" {
		_ = exec.Command("open", addr).Start()
	} else {
		_ = exec.Command("xdg-open", addr).Start()
	}
}

func (s *StudioState) SnapshotSummary() map[string]any {
	s.mu.Lock()
	defer s.mu.Unlock()
	return map[string]any{
		"readOnly":      s.ReadOnly,
		"rigMode":       s.RigMode,
		"selectedTrack": s.SelectedTrack,
		"activeKit":     s.LiveKit.Name,
		"activeMachine": s.LiveKit.Tracks[s.SelectedTrack-1].Machine,
		"bpm":           s.LivePattern.BPM,
		"a4Kit":         s.LiveA4.Name,
		"setlistCount":  len(s.Setlist),
		"statusMessage": s.StatusMessage,
	}
}

func (s *StudioState) ExecuteCommand(name string, args map[string]string) (map[string]any, error) {
	s.mu.Lock()
	defer s.mu.Unlock()
	if args == nil {
		args = map[string]string{}
	}
	cmd := strings.ReplaceAll(strings.ToLower(strings.TrimSpace(name)), "_", " ")
	if cmd == "backup" {
		return nil, s.backup()
	}
	if cmd == "tour" {
		return nil, s.setTour(args["step"])
	}
	if cmd == "status" {
		return s.execute(name, args)
	}
	var before revision
	if cmd != "device send" && cmd != "midi config" && cmd != "select track" && cmd != "undo" && cmd != "redo" {
		before = s.capture(cmd)
	}
	result, err := s.execute(name, args)
	if err == nil {
		if before.data != nil {
			s.remember(before)
		}
		err = s.saveToDisk()
	}
	return result, err
}
func (s *StudioState) execute(name string, args map[string]string) (map[string]any, error) {

	switch strings.ReplaceAll(strings.ToLower(strings.TrimSpace(name)), "_", " ") {
	case "status":
		return map[string]any{
			"readOnly":      s.ReadOnly,
			"activeKit":     s.LiveKit.Name,
			"selectedTrack": s.SelectedTrack,
			"bpm":           s.LivePattern.BPM,
			"a4Kit":         s.LiveA4.Name,
			"status":        s.StatusMessage,
		}, nil

	case "select track":
		t, _ := strconv.Atoi(args["track"])
		if t < 1 || t > 12 {
			return nil, fmt.Errorf("Spur muss zwischen 1 und 12 liegen")
		}
		s.SelectedTrack = t
		s.StatusMessage = fmt.Sprintf("Spur %d (%s · %s) gewählt", t, s.LiveKit.Tracks[t-1].Role, s.LiveKit.Tracks[t-1].Machine)
		return map[string]any{"selectedTrack": t}, nil

	case "tracks update":
		t, err := strconv.Atoi(args["track"])
		if err != nil || t < 1 || t > 12 {
			t = s.SelectedTrack
		}
		s.SelectedTrack = t
		tr := &s.LiveKit.Tracks[t-1]
		if mac := args["machine"]; mac != "" {
			if !IsTrackMachineAllowed(t, mac) {
				return nil, fmt.Errorf("%s ist auf Spur %d (%s) nicht erlaubt", mac, t, tr.Role)
			}
			tr.Machine = mac
		}
		if lvl, err := strconv.Atoi(args["level"]); err == nil {
			tr.Level = clamp(lvl, 0, 127)
			if !s.ReadOnly && s.MIDIOutPort >= 0 {
				_ = s.midi.Send(s.MIDIOutPort, CCBytes(byte(t-1), 95, byte(tr.Level)), s.ReadOnly)
			}
		}
		if m := args["mute"]; m != "" {
			tr.Muted = m == "true" || m == "1"
		}
		if so := args["solo"]; so != "" {
			tr.Soloed = so == "true" || so == "1"
		}
		if lk := args["lock"]; lk != "" {
			tr.Locked = lk == "true" || lk == "1"
		}
		s.StatusMessage = fmt.Sprintf("Spur %d (%s): %s · Level %d", t, tr.Role, tr.Machine, tr.Level)
		return map[string]any{"track": t, "machine": tr.Machine, "level": tr.Level, "locked": tr.Locked}, nil

	case "params set":
		t, err := strconv.Atoi(args["track"])
		if err != nil || t < 1 || t > 13 {
			t = s.SelectedTrack
		}
		page := strings.ToLower(args["page"])
		param := strings.ToUpper(args["param"])
		val, _ := strconv.Atoi(args["value"])
		if t == 13 || page == "mfx" {
			switch param {
			case "DEL":
				s.LiveKit.DelaySend = clamp(val, 0, 127)
			case "REV":
				s.LiveKit.ReverbSend = clamp(val, 0, 127)
			case "DRV":
				s.LiveKit.DistDrive = clamp(val, 0, 127)
			case "CMP":
				s.LiveKit.CompMix = clamp(val, 0, 127)
			}
			s.StatusMessage = fmt.Sprintf("Master FX %s = %d (nur in Pulsrack, nicht an die Hardware gesendet)", param, val)
			return map[string]any{"page": "mfx", "param": param, "value": val}, nil
		}
		tr := &s.LiveKit.Tracks[t-1]
		var target ParamMap
		switch page {
		case "trig":
			target = tr.Trig
		case "synth":
			target = tr.Synth
		case "sample":
			target = tr.Sample
		case "filter":
			target = tr.Filter
		case "amp":
			target = tr.Amp
		case "lfo":
			target = tr.LFO
		default:
			return nil, fmt.Errorf("unbekannte Parameter-Seite %q", page)
		}
		target[param] = clamp(val, -128, 127)
		sentLive := false
		if !s.ReadOnly && s.MIDIOutPort >= 0 {
			if lsb, ok := liveNRPNLSB(page, param); ok {
				midiVal := byte(clamp(val, 0, 127))
				if err := s.midi.Send(s.MIDIOutPort, NRPNBytes(byte(t-1), 1, lsb, midiVal, 0), s.ReadOnly); err == nil {
					sentLive = true
				}
			}
		}
		note := ""
		if !s.ReadOnly && !sentLive {
			note = " (nur in Pulsrack; dieser Parameter wird in der Windows-Edition nicht live gesendet)"
		}
		s.StatusMessage = fmt.Sprintf("T%d %s · %s = %d%s", t, strings.ToUpper(page), param, val, note)
		return map[string]any{"track": t, "page": page, "param": param, "value": val, "sentLive": sentLive}, nil

	case "flavor roll":
		flv := args["flavor"]
		if flv == "" {
			flv = "Subs"
		}
		swap := args["swap-machines"] != "false"
		s.RollFlavorOnKit(&s.LiveKit, flv, swap)
		s.StatusMessage = fmt.Sprintf("Flavor „%s“ auf ungesperrte Spuren gewürfelt", flv)
		return map[string]any{"flavor": flv, "kit": s.LiveKit.Name}, nil

	case "snapshots capture":
		slot, _ := strconv.Atoi(args["slot"])
		if slot < 1 || slot > 12 {
			slot = 1
		}
		s.Snapshots[slot-1] = cloneKit(s.LiveKit)
		s.StatusMessage = fmt.Sprintf("Snapshot K%d gespeichert (%s)", slot, s.LiveKit.Name)
		return map[string]any{"slot": slot}, nil

	case "snapshots morph":
		sa, _ := strconv.Atoi(args["slot-a"])
		sb, _ := strconv.Atoi(args["slot-b"])
		pct, _ := strconv.Atoi(args["percent"])
		if sa < 1 || sa > 12 {
			sa = 1
		}
		if sb < 1 || sb > 12 {
			sb = 2
		}
		a := s.Snapshots[sa-1]
		b := s.Snapshots[sb-1]
		if a == nil {
			a = &s.LiveKit
		}
		if b == nil {
			b = &s.LiveKit
		}
		MorphKits(&s.LiveKit, *a, *b, pct)
		s.StatusMessage = fmt.Sprintf("Snapshot-Morph K%d ↔ K%d (%d %%)", sa, sb, pct)
		return map[string]any{"slotA": sa, "slotB": sb, "percent": pct}, nil

	case "pattern toggle":
		t, _ := strconv.Atoi(args["track"])
		step, _ := strconv.Atoi(args["step"])
		if t < 1 || t > 12 {
			t = s.SelectedTrack
		}
		if step < 1 || step > 64 {
			return nil, fmt.Errorf("Step muss 1..64 sein")
		}
		st := &s.LivePattern.Tracks[t-1].Steps[step-1]
		st.Enabled = !st.Enabled
		s.StatusMessage = fmt.Sprintf("T%d Step %d %s", t, step, map[bool]string{true: "gesetzt", false: "gelöscht"}[st.Enabled])
		return map[string]any{"track": t, "step": step, "enabled": st.Enabled}, nil

	case "pattern generate":
		if bpm, err := strconv.ParseFloat(args["bpm"], 64); err == nil {
			s.LivePattern.BPM = clampFloat(bpm, 30, 300)
		}
		t, err := strconv.Atoi(args["track"])
		if err != nil || t < 1 || t > 12 {
			t = s.SelectedTrack
		}
		pulses, errP := strconv.Atoi(args["pulses"])
		steps, errS := strconv.Atoi(args["steps"])
		rot, _ := strconv.Atoi(args["rotate"])
		if errP == nil && errS == nil {
			ApplyEuclidean(&s.LivePattern.Tracks[t-1], pulses, steps, rot)
		}
		if args["humanize"] == "true" {
			for i := range 64 {
				if s.LivePattern.Tracks[t-1].Steps[i].Enabled {
					s.LivePattern.Tracks[t-1].Steps[i].Micro = (i%3 - 1) * 3
				}
			}
		}
		s.StatusMessage = fmt.Sprintf("Pattern aktualisiert (%.0f BPM · T%d %d/%d Euklid)", s.LivePattern.BPM, t, s.LivePattern.Tracks[t-1].Pulses, s.LivePattern.Tracks[t-1].Length)
		return map[string]any{"bpm": s.LivePattern.BPM, "track": t}, nil

	case "xy pad":
		pad := strings.ToLower(args["pad"])
		x, _ := strconv.Atoi(args["x"]) // 0..127
		y, _ := strconv.Atoi(args["y"]) // 0..127
		for i := range 12 {
			if s.LiveKit.Tracks[i].Locked {
				continue
			}
			switch pad {
			case "filter":
				s.LiveKit.Tracks[i].Filter["FRQ"] = clamp(x, 0, 127)
				s.LiveKit.Tracks[i].Filter["RES"] = clamp(y*75/127, 0, 75)
			case "drive":
				s.LiveKit.Tracks[i].Amp["OVR"] = clamp(x, 0, 127)
				s.LiveKit.DistDrive = clamp(y, 0, 127)
			case "fx":
				s.LiveKit.DelaySend = clamp(x, 0, 127)
				s.LiveKit.ReverbSend = clamp(y, 0, 127)
			}
		}
		s.StatusMessage = fmt.Sprintf("XY-%s: X=%d · Y=%d", strings.ToUpper(pad), x, y)
		return map[string]any{"pad": pad, "x": x, "y": y}, nil

	case "a4 flavor":
		flv := args["flavor"]
		if flv == "" {
			flv = "Dub Chords"
		}
		s.ApplyA4Recipe(flv, args["root"], args["scale"])
		s.StatusMessage = fmt.Sprintf("Analog Four Rezept „%s“ (%s %s) geladen", flv, s.LiveA4.Root, s.LiveA4.Scale)
		return map[string]any{"a4Kit": s.LiveA4.Name, "flavor": flv}, nil

	case "macros commit":
		sc := s.LiveKit.ActiveScene
		if sc >= 1 && sc <= 12 {
			for _, e := range s.LiveKit.Scenes[sc-1] {
				if e.Track >= 1 && e.Track <= 12 && !s.LiveKit.Tracks[e.Track-1].Locked {
					s.LiveKit.Tracks[e.Track-1].Filter[e.Param] = e.Value
				}
			}
		}
		s.StatusMessage = "Aktive Scene-/Performance-Offsets dauerhaft ins Kit übernommen (Commit)"
		return map[string]any{"committed": true}, nil

	case "project transfer":
		dir := args["direction"] // A2B or B2A
		srcIdx, _ := strconv.Atoi(args["sourceSlot"])
		dstIdx, _ := strconv.Atoi(args["targetSlot"])
		if srcIdx < 0 || srcIdx >= 128 || dstIdx < 0 || dstIdx >= 128 {
			return nil, fmt.Errorf("ungültiger Projekt-Slot")
		}
		if dir == "B2A" {
			cp := s.ProjectB[srcIdx]
			cp.Code = s.ProjectA[dstIdx].Code
			if !cp.Filled {
				return nil, fmt.Errorf("Quellplatz leer")
			}
			cp.Kit = *cloneKit(cp.Kit)
			s.ProjectA[dstIdx] = cp
			s.StatusMessage = fmt.Sprintf("Slot %s (inkl. Rytm- & A4-Kit) von Projekt B → Projekt A (%s) kopiert", s.ProjectB[srcIdx].Code, cp.Code)
		} else {
			cp := s.ProjectA[srcIdx]
			cp.Code = s.ProjectB[dstIdx].Code
			if !cp.Filled {
				return nil, fmt.Errorf("Quellplatz leer")
			}
			cp.Kit = *cloneKit(cp.Kit)
			s.ProjectB[dstIdx] = cp
			s.StatusMessage = fmt.Sprintf("Slot %s (inkl. Rytm- & A4-Kit) von Projekt A → Projekt B (%s) kopiert", s.ProjectA[srcIdx].Code, cp.Code)
		}
		return map[string]any{"transferred": true}, nil

	case "set build":
		entries := s.BuildLiveSet(args["title"], args["arc"])
		s.StatusMessage = fmt.Sprintf("Live-Set „%s“ mit %d Phasen für Rytm & Analog Four erzeugt", s.SetlistTitle, len(entries))
		return map[string]any{"title": s.SetlistTitle, "phases": len(entries)}, nil

	case "kits new":
		title := strings.TrimSpace(args["title"])
		if title == "" {
			title = fmt.Sprintf("STUDIO KIT %d", len(s.KitsLibrary)+1)
		}
		s.LiveKit = defaultKit(title)
		s.KitsLibrary = append(s.KitsLibrary, *cloneKit(s.LiveKit))
		s.StatusMessage = fmt.Sprintf("Neues Kit „%s“ angelegt", title)
		return map[string]any{"kit": title}, nil

	case "midi config":
		if a, b := args["inPort"], args["outPort"]; (a != "" && a != strconv.Itoa(s.MIDIInPort)) || (b != "" && b != strconv.Itoa(s.MIDIOutPort)) {
			s.device = transfer{}
			args["readOnly"] = "true"
		}
		if ro := args["readOnly"]; ro != "" {
			s.ReadOnly = ro != "false" && ro != "0"
		}
		if outP, err := strconv.Atoi(args["outPort"]); err == nil {
			s.MIDIOutPort = outP
		}
		if inP, err := strconv.Atoi(args["inPort"]); err == nil {
			s.MIDIInPort = inP
		}
		if s.ReadOnly {
			s.StatusMessage = "Hardware-Schutz „Nur Lesen“ aktiviert (MIDIWriteGate sperrt Schreibbefehle)"
		} else {
			s.StatusMessage = "Hardware-Schreibfreigabe aktiv (Vorher-Backups bei SysEx-Sends eingeschaltet)"
		}
		return map[string]any{"readOnly": s.ReadOnly, "outPort": s.MIDIOutPort}, nil

	case "midi send kit":
		return nil, fmt.Errorf("Zum Senden zuerst im Bereich Rytm den Arbeitsspeicher holen und die Übertragung bestätigen")

	case "copilot prompt":
		prompt := strings.ToLower(args["prompt"])
		if strings.Contains(prompt, "acid") || strings.Contains(prompt, "303") {
			s.LiveKit.Tracks[0].Machine = "SY Raw"
			s.RollFlavorOnKit(&s.LiveKit, "Dirty", false)
			s.ApplyA4Recipe("Acid 303", "F", "Phrygian")
		} else if strings.Contains(prompt, "dub") || strings.Contains(prompt, "dilla") {
			s.RollFlavorOnKit(&s.LiveKit, "Dark", false)
			s.ApplyA4Recipe("Dub Chords", "F", "Minor")
			ApplyEuclidean(&s.LivePattern.Tracks[8], 5, 16, 1)
		} else {
			s.LiveKit.Tracks[0].Machine = "BD Silky"
			s.RollFlavorOnKit(&s.LiveKit, "Subs", false)
			s.ApplyA4Recipe("Berlin Lead", "F", "Minor")
			ApplyEuclidean(&s.LivePattern.Tracks[8], 5, 16, 0)
		}
		if strings.Contains(prompt, "set") {
			s.BuildLiveSet("AI Live Show", "waves")
		}
		reply := fmt.Sprintf("KI-Dirigent ausgeführt: Rytm (%s · T1 %s) + Analog Four (%s in %s %s) bei %.0f BPM programmiert.",
			s.LiveKit.Name, s.LiveKit.Tracks[0].Machine, s.LiveA4.Flavor, s.LiveA4.Root, s.LiveA4.Scale, s.LivePattern.BPM)
		s.StatusMessage = reply
		return map[string]any{"reply": reply}, nil

	default:
		return nil, s.edit(strings.ToLower(strings.TrimSpace(name)), args)
	}
}

func (s *StudioState) importBytesLocked(filename string, raw []byte) error {
	var proj StudioState
	if json.Unmarshal(raw, &proj) == nil && proj.LiveKit.Name != "" {
		if !validProject(&proj) {
			return fmt.Errorf("Projekt unvollständig oder ungültig")
		}
		s.LiveKit = proj.LiveKit
		s.LivePattern = proj.LivePattern
		s.LiveA4 = proj.LiveA4
		s.KitsLibrary = append(s.KitsLibrary, *cloneKit(s.LiveKit))
		s.StatusMessage = fmt.Sprintf("Pulsrack-Projekt „%s“ geladen", s.LiveKit.Name)
		return nil
	}
	if dump, err := ParseSysEx(raw); err == nil {
		return fmt.Errorf("Elektron-%s-Dump erkannt, bitte unter Rytm die SysEx-Datei laden", dump.Object.Title())
	}
	return fmt.Errorf("Dateiformat von %q wird nicht unterstützt (nur .pulsrackproj aus Pulsrack)", filename)
}

// liveNRPNLSB returns the Analog Rytm NRPN LSB for the few unipolar (0..127) parameters whose live value
// maps 1:1 onto the MIDI value. Bipolar parameters need an offset the Windows edition does not model yet.
func liveNRPNLSB(page, param string) (byte, bool) {
	filter := []string{"ATK", "DEC", "SUS", "REL", "FRQ", "RES", "TYP", "ENV"}
	amp := []string{"ATK", "HLD", "DEC", "OVR", "DEL", "REV", "PAN", "VOL"}
	unipolar := map[string]map[string]bool{
		"filter": {"ATK": true, "DEC": true, "SUS": true, "REL": true, "FRQ": true, "RES": true},
		"amp":    {"ATK": true, "HLD": true, "DEC": true, "OVR": true, "DEL": true, "REV": true, "VOL": true},
	}
	if !unipolar[page][param] {
		return 0, false
	}
	names, base := filter, byte(16)
	if page == "amp" {
		names, base = amp, 24
	}
	for i, n := range names {
		if n == param {
			return base + byte(i), true
		}
	}
	return 0, false
}
