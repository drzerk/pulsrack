//go:build !windows

package main

import (
	"errors"
	"sync"
)

type simMIDIBackend struct {
	mu   sync.Mutex
	Sent [][]byte
}

func NewMIDIBackend() MIDIBackend {
	return &simMIDIBackend{}
}

func (s *simMIDIBackend) Outputs() []MIDIPort {
	return []MIDIPort{
		{ID: 0, Name: "Elektron Analog Rytm MKII (Simulated)"},
		{ID: 1, Name: "Elektron Analog Four MKII (Simulated)"},
	}
}

func (s *simMIDIBackend) Inputs() []MIDIPort {
	return []MIDIPort{
		{ID: 0, Name: "Elektron Analog Rytm MKII (Simulated)"},
		{ID: 1, Name: "Elektron Analog Four MKII (Simulated)"},
	}
}

func (s *simMIDIBackend) Send(portID int, data []byte, readOnly bool) error {
	if !MIDIWriteGateAllows(data, readOnly) {
		return errors.New("Nur Lesen ist aktiv: Schreibzugriff vom MIDIWriteGate blockiert")
	}
	if portID < 0 {
		return errors.New("kein MIDI-Ausgang gewählt")
	}
	s.mu.Lock()
	defer s.mu.Unlock()
	cp := make([]byte, len(data))
	copy(cp, data)
	s.Sent = append(s.Sent, cp)
	return nil
}

func (s *simMIDIBackend) Close() {}
