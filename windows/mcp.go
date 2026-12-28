package main

import (
	"bufio"
	"encoding/json"
	"fmt"
	"io"
	"strings"
)

type jsonRPCMessage struct {
	JSONRPC string         `json:"jsonrpc"`
	ID      any            `json:"id,omitempty"`
	Method  string         `json:"method,omitempty"`
	Params  map[string]any `json:"params,omitempty"`
}

// ServeMCP runs a full JSON-RPC 2.0 Model Context Protocol server over stdio (`Pulsrack.exe mcp`).
func ServeMCP(state *StudioState, in io.Reader, out io.Writer) {
	scanner := bufio.NewScanner(in)
	scanner.Buffer(make([]byte, 64*1024), 16*1024*1024)
	for scanner.Scan() {
		line := strings.TrimSpace(scanner.Text())
		if line == "" {
			continue
		}
		var msg jsonRPCMessage
		if err := json.Unmarshal([]byte(line), &msg); err != nil || msg.ID == nil {
			continue
		}
		reply := handleMCPMessage(state, msg)
		encoded, err := json.Marshal(reply)
		if err == nil {
			fmt.Fprintln(out, string(encoded))
		}
	}
}

func handleMCPMessage(state *StudioState, msg jsonRPCMessage) map[string]any {
	reply := map[string]any{
		"jsonrpc": "2.0",
		"id":      msg.ID,
	}
	switch msg.Method {
	case "initialize":
		proto := "2025-06-18"
		if p, ok := msg.Params["protocolVersion"].(string); ok && p != "" {
			proto = p
		}
		reply["result"] = map[string]any{
			"protocolVersion": proto,
			"capabilities": map[string]any{
				"tools":     map[string]any{},
				"resources": map[string]any{},
			},
			"serverInfo": map[string]any{
				"name":    "pulsrack",
				"version": "0.1.0",
			},
			"instructions": "Pulsrack MCP Server for Elektron Analog Rytm MKI/MKII (OS 1.70) & Analog Four MKI/MKII. Starts in Read-Only hardware protection mode (Nur Lesen).",
		}
	case "ping":
		reply["result"] = map[string]any{}
	case "tools/list":
		reply["result"] = map[string]any{"tools": mcpToolsCatalog()}
	case "tools/call":
		name, _ := msg.Params["name"].(string)
		rawArgs, _ := msg.Params["arguments"].(map[string]any)
		args := map[string]string{}
		for k, v := range rawArgs {
			args[k] = fmt.Sprintf("%v", v)
		}
		res, err := state.ExecuteCommand(name, args)
		if err != nil {
			reply["result"] = map[string]any{
				"content": []map[string]any{{"type": "text", "text": err.Error()}},
				"isError": true,
			}
		} else {
			txt, _ := json.Marshal(res)
			reply["result"] = map[string]any{
				"content": []map[string]any{{"type": "text", "text": string(txt)}},
				"isError": false,
			}
		}
	case "resources/list":
		reply["result"] = map[string]any{
			"resources": []map[string]any{
				{"uri": "pulsrack://live/status", "name": "Live Studio Status", "mimeType": "application/json"},
				{"uri": "pulsrack://live/kit", "name": "Active Analog Rytm Kit", "mimeType": "application/json"},
				{"uri": "pulsrack://catalog/machines", "name": "OS 1.70 Machine Catalog", "mimeType": "application/json"},
			},
		}
	case "resources/read":
		uri, _ := msg.Params["uri"].(string)
		state.mu.Lock()
		var payload any
		switch uri {
		case "pulsrack://live/status":
			payload = map[string]any{"readOnly": state.ReadOnly, "kit": state.LiveKit.Name, "bpm": state.LivePattern.BPM}
		case "pulsrack://live/kit":
			payload = state.LiveKit
		case "pulsrack://catalog/machines":
			payload = TrackRoles
		default:
			payload = map[string]any{"error": "unknown resource " + uri}
		}
		state.mu.Unlock()
		txt, _ := json.Marshal(payload)
		reply["result"] = map[string]any{
			"contents": []map[string]any{{"uri": uri, "mimeType": "application/json", "text": string(txt)}},
		}
	default:
		reply["error"] = map[string]any{"code": -32601, "message": "unknown method " + msg.Method}
	}
	return reply
}

func mcpToolsCatalog() []map[string]any {
	return []map[string]any{
		{
			"name":        "status",
			"description": "Inspect live Analog Rytm & Analog Four studio state, BPM, and Nur Lesen hardware gate.",
			"inputSchema": map[string]any{"type": "object", "properties": map[string]any{}},
		},
		{
			"name":        "tracks_update",
			"description": "Switch any Rytm Track (1..12) across all 34 OS 1.70 synthesis engines, level, mute, solo, or lock.",
			"inputSchema": map[string]any{
				"type": "object",
				"properties": map[string]any{
					"track":   map[string]any{"type": "integer"},
					"machine": map[string]any{"type": "string"},
					"level":   map[string]any{"type": "integer"},
					"lock":    map[string]any{"type": "boolean"},
				},
			},
		},
		{
			"name":        "params_set",
			"description": "Set any Synth, Sample, Filter, Amp, LFO, Trig, or MFX parameter (streams NRPN over WinMM when unlocked).",
			"inputSchema": map[string]any{
				"type": "object",
				"properties": map[string]any{
					"track": map[string]any{"type": "integer"},
					"page":  map[string]any{"type": "string"},
					"param": map[string]any{"type": "string"},
					"value": map[string]any{"type": "integer"},
				},
				"required": []string{"page", "param", "value"},
			},
		},
		{
			"name":        "flavor_roll",
			"description": "Roll a musical Kit Flavor (Subs, Tonal, Snap, Dark, Dirty, Sparkle) across unlocked tracks.",
			"inputSchema": map[string]any{
				"type":       "object",
				"properties": map[string]any{"flavor": map[string]any{"type": "string"}},
			},
		},
		{
			"name":        "snapshots_morph",
			"description": "Morph continuously (0..100%) between two 12-slot Kit Snapshots.",
			"inputSchema": map[string]any{
				"type": "object",
				"properties": map[string]any{
					"slot-a":  map[string]any{"type": "integer"},
					"slot-b":  map[string]any{"type": "integer"},
					"percent": map[string]any{"type": "integer"},
				},
			},
		},
		{
			"name":        "pattern_generate",
			"description": "Generate Bjorklund Euclidean step sequences, BPM, and Dilla Humanize microtiming.",
			"inputSchema": map[string]any{
				"type": "object",
				"properties": map[string]any{
					"bpm":      map[string]any{"type": "number"},
					"track":    map[string]any{"type": "integer"},
					"pulses":   map[string]any{"type": "integer"},
					"steps":    map[string]any{"type": "integer"},
					"humanize": map[string]any{"type": "boolean"},
				},
			},
		},
		{
			"name":        "a4_flavor",
			"description": "Apply a harmonic Analog Four recipe (Acid 303, Dub Chords, Sub Bass, Berlin Lead, Warm Pad, FM Pluck).",
			"inputSchema": map[string]any{
				"type": "object",
				"properties": map[string]any{
					"flavor": map[string]any{"type": "string"},
					"root":   map[string]any{"type": "string"},
					"scale":  map[string]any{"type": "string"},
				},
			},
		},
		{
			"name":        "set_build",
			"description": "Generate a multi-phase Live Show setlist for Analog Rytm & Analog Four.",
			"inputSchema": map[string]any{
				"type": "object",
				"properties": map[string]any{
					"title": map[string]any{"type": "string"},
					"arc":   map[string]any{"type": "string"},
				},
			},
		},
	}
}
