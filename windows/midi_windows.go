//go:build windows

package main

import (
	"errors"
	"fmt"
	"sync"
	"syscall"
	"unsafe"
)

var (
	winmm                   = syscall.NewLazyDLL("winmm.dll")
	procMidiOutGetNumDevs   = winmm.NewProc("midiOutGetNumDevs")
	procMidiOutGetDevCapsW  = winmm.NewProc("midiOutGetDevCapsW")
	procMidiInGetNumDevs    = winmm.NewProc("midiInGetNumDevs")
	procMidiInGetDevCapsW   = winmm.NewProc("midiInGetDevCapsW")
	procMidiOutOpen         = winmm.NewProc("midiOutOpen")
	procMidiOutClose        = winmm.NewProc("midiOutClose")
	procMidiOutShortMsg     = winmm.NewProc("midiOutShortMsg")
	procMidiOutPrepareHdr   = winmm.NewProc("midiOutPrepareHeader")
	procMidiOutLongMsg      = winmm.NewProc("midiOutLongMsg")
	procMidiOutUnprepareHdr = winmm.NewProc("midiOutUnprepareHeader")
)

type midiOutCapsW struct {
	Mid           uint16
	Pid           uint16
	DriverVersion uint32
	Pname         [32]uint16
	Technology    uint16
	Voices        uint16
	Notes         uint16
	ChannelMask   uint16
	Support       uint32
}

type midiInCapsW struct {
	Mid           uint16
	Pid           uint16
	DriverVersion uint32
	Pname         [32]uint16
	Support       uint32
}

type midiHdr struct {
	Data          uintptr
	BufferLength  uint32
	BytesRecorded uint32
	User          uintptr
	Flags         uint32
	Next          uintptr
	Reserved      uintptr
	Offset        uint32
	ReservedEx    [8]uintptr
}

type winMMBackend struct {
	mu      sync.Mutex
	outPort int
	outH    uintptr
}

func NewMIDIBackend() MIDIBackend {
	return &winMMBackend{outPort: -1}
}

func (w *winMMBackend) Outputs() []MIDIPort {
	n, _, _ := procMidiOutGetNumDevs.Call()
	ports := make([]MIDIPort, 0, n)
	for i := uintptr(0); i < n; i++ {
		var caps midiOutCapsW
		r, _, _ := procMidiOutGetDevCapsW.Call(i, uintptr(unsafe.Pointer(&caps)), unsafe.Sizeof(caps))
		name := fmt.Sprintf("MIDI Out %d", i)
		if r == 0 {
			name = syscall.UTF16ToString(caps.Pname[:])
		}
		ports = append(ports, MIDIPort{ID: int(i), Name: name})
	}
	return ports
}

func (w *winMMBackend) Inputs() []MIDIPort {
	n, _, _ := procMidiInGetNumDevs.Call()
	ports := make([]MIDIPort, 0, n)
	for i := uintptr(0); i < n; i++ {
		var caps midiInCapsW
		r, _, _ := procMidiInGetDevCapsW.Call(i, uintptr(unsafe.Pointer(&caps)), unsafe.Sizeof(caps))
		name := fmt.Sprintf("MIDI In %d", i)
		if r == 0 {
			name = syscall.UTF16ToString(caps.Pname[:])
		}
		ports = append(ports, MIDIPort{ID: int(i), Name: name})
	}
	return ports
}

func (w *winMMBackend) ensureOpenLocked(portID int) error {
	if portID < 0 {
		return errors.New("kein MIDI-Ausgang gewählt")
	}
	if w.outH != 0 && w.outPort == portID {
		return nil
	}
	if w.outH != 0 {
		_, _, _ = procMidiOutClose.Call(w.outH)
		w.outH = 0
		w.outPort = -1
	}
	var h uintptr
	r, _, _ := procMidiOutOpen.Call(uintptr(unsafe.Pointer(&h)), uintptr(uint32(portID)), 0, 0, 0)
	if r != 0 {
		return fmt.Errorf("winmm midiOutOpen fehlgeschlagen (Code %d)", r)
	}
	w.outH = h
	w.outPort = portID
	return nil
}

func (w *winMMBackend) Send(portID int, data []byte, readOnly bool) error {
	if len(data) == 0 {
		return nil
	}
	if !MIDIWriteGateAllows(data, readOnly) {
		return errors.New("Nur Lesen ist aktiv: Schreibzugriff vom MIDIWriteGate blockiert")
	}
	w.mu.Lock()
	defer w.mu.Unlock()
	if err := w.ensureOpenLocked(portID); err != nil {
		return err
	}
	// SysEx message (F0 ... F7)
	if data[0] == 0xF0 {
		buf := make([]byte, len(data))
		copy(buf, data)
		var hdr midiHdr
		hdr.Data = uintptr(unsafe.Pointer(&buf[0]))
		hdr.BufferLength = uint32(len(buf))
		hdr.BytesRecorded = uint32(len(buf))
		r, _, _ := procMidiOutPrepareHdr.Call(w.outH, uintptr(unsafe.Pointer(&hdr)), unsafe.Sizeof(hdr))
		if r != 0 {
			return fmt.Errorf("midiOutPrepareHeader fehlgeschlagen (Code %d)", r)
		}
		defer procMidiOutUnprepareHdr.Call(w.outH, uintptr(unsafe.Pointer(&hdr)), unsafe.Sizeof(hdr))
		r2, _, _ := procMidiOutLongMsg.Call(w.outH, uintptr(unsafe.Pointer(&hdr)), unsafe.Sizeof(hdr))
		if r2 != 0 {
			return fmt.Errorf("midiOutLongMsg fehlgeschlagen (Code %d)", r2)
		}
		return nil
	}
	// Short 1..3-byte messages (or concatenated 3-byte CC/NRPN bursts)
	for i := 0; i < len(data); {
		st := data[i]
		var msg uint32
		switch {
		case st >= 0xF8:
			msg = uint32(st)
			i++
		case st&0xF0 == 0xC0 || st&0xF0 == 0xD0:
			if i+1 >= len(data) {
				return nil
			}
			msg = uint32(st) | uint32(data[i+1])<<8
			i += 2
		default:
			if i+2 >= len(data) {
				return nil
			}
			msg = uint32(st) | uint32(data[i+1])<<8 | uint32(data[i+2])<<16
			i += 3
		}
		r, _, _ := procMidiOutShortMsg.Call(w.outH, uintptr(msg))
		if r != 0 {
			return fmt.Errorf("midiOutShortMsg fehlgeschlagen (Code %d)", r)
		}
	}
	return nil
}

func (w *winMMBackend) Close() {
	w.mu.Lock()
	defer w.mu.Unlock()
	if w.outH != 0 {
		_, _, _ = procMidiOutClose.Call(w.outH)
		w.outH = 0
		w.outPort = -1
	}
}
