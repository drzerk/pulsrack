package main

import (
	"bytes"
	"context"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"strings"
	"time"
)

type cloudInput struct{ Model, Prompt, Key string }
type suggestion struct {
	Advice string `json:"advice"`
	BPM    int    `json:"bpm"`
	Track  int    `json:"track"`
	Pulses int    `json:"pulses"`
	Steps  int    `json:"steps"`
}

func (p suggestion) valid() bool {
	return p.BPM >= 30 && p.BPM <= 300 && p.Track >= 1 && p.Track <= 12 && p.Steps >= 1 && p.Steps <= 64 && p.Pulses >= 0 && p.Pulses <= p.Steps
}
func propose(ctx context.Context, in cloudInput, transport http.RoundTripper) (suggestion, error) {
	var p suggestion
	if strings.TrimSpace(in.Key) == "" || strings.TrimSpace(in.Model) == "" || strings.TrimSpace(in.Prompt) == "" {
		return p, fmt.Errorf("Modell, Schlüssel und Aufgabe fehlen")
	}
	body, _ := json.Marshal(map[string]any{"model": in.Model, "messages": []map[string]string{
		{"role": "system", "content": "You are Pulsrack's drum programming assistant. Respond in JSON only. Give a short German mixing or rhythm suggestion in advice (string), and an integer Euclidean rhythm proposal: bpm 30..300, track 1..12, pulses 0..steps, steps 1..64. No other fields."},
		{"role": "user", "content": in.Prompt},
	}, "response_format": map[string]string{"type": "json_object"}})
	req, e := http.NewRequestWithContext(ctx, "POST", "https://api.openai.com/v1/chat/completions", bytes.NewReader(body))
	if e != nil {
		return p, fmt.Errorf("Anfrage ungültig")
	}
	req.Header.Set("Authorization", "Bearer "+in.Key)
	req.Header.Set("Content-Type", "application/json")
	client := http.Client{Transport: transport, Timeout: 45 * time.Second, CheckRedirect: func(*http.Request, []*http.Request) error { return http.ErrUseLastResponse }}
	res, e := client.Do(req)
	if e != nil {
		return p, fmt.Errorf("Cloud nicht erreichbar")
	}
	defer res.Body.Close()
	if res.StatusCode != 200 {
		return p, fmt.Errorf("Cloud HTTP %d · Modell, JSON-Unterstützung, Kontingent und Schlüssel prüfen", res.StatusCode)
	}
	var reply struct {
		Choices []struct{ Message struct{ Content string } }
	}
	if json.NewDecoder(io.LimitReader(res.Body, 1<<20)).Decode(&reply) != nil || len(reply.Choices) == 0 || json.Unmarshal([]byte(reply.Choices[0].Message.Content), &p) != nil || !p.valid() {
		return suggestion{}, fmt.Errorf("Kein gültiger Rhythmusvorschlag")
	}
	return p, nil
}
func cloudHandler(w http.ResponseWriter, r *http.Request) {
	w.Header().Set("Cache-Control", "no-store")
	var in cloudInput
	if r.Method != "POST" || json.NewDecoder(http.MaxBytesReader(w, r.Body, 32768)).Decode(&in) != nil {
		w.WriteHeader(400)
		json.NewEncoder(w).Encode(map[string]string{"error": "Eingabe ungültig"})
		return
	}
	p, e := propose(r.Context(), in, nil)
	if e != nil {
		w.WriteHeader(502)
		json.NewEncoder(w).Encode(map[string]string{"error": e.Error()})
		return
	}
	json.NewEncoder(w).Encode(p)
}
