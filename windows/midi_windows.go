//go:build windows

package main

import (
	"errors"
	"fmt"
	"runtime"
	"sync"
	"sync/atomic"
	"syscall"
	"time"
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
		buf := append([]byte(nil), data...)
		hdr := midiHdr{BufferLength: uint32(len(buf)), BytesRecorded: uint32(len(buf))}
		var pin runtime.Pinner
		pin.Pin(&hdr)
		pin.Pin(&buf[0])
		defer pin.Unpin()
		hdr.Data = uintptr(unsafe.Pointer(&buf[0]))
		r, _, _ := procMidiOutPrepareHdr.Call(w.outH, uintptr(unsafe.Pointer(&hdr)), unsafe.Sizeof(hdr))
		if r != 0 {
			return fmt.Errorf("midiOutPrepareHeader fehlgeschlagen (Code %d)", r)
		}
		defer func() {
			for {
				r, _, _ := procMidiOutUnprepareHdr.Call(w.outH, uintptr(unsafe.Pointer(&hdr)), unsafe.Sizeof(hdr))
				if r != 65 {
					return
				}
				time.Sleep(time.Millisecond)
			}
		}()
		r2, _, _ := procMidiOutLongMsg.Call(w.outH, uintptr(unsafe.Pointer(&hdr)), unsafe.Sizeof(hdr))
		if r2 != 0 {
			return fmt.Errorf("midiOutLongMsg fehlgeschlagen (Code %d)", r2)
		}
		if !waitDone(&hdr) {
			winmm.NewProc("midiOutReset").Call(w.outH)
			return errors.New("SysEx-Ausgabe: Zeitüberschreitung")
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

// WinMM retains MIDIHDR and lpData until MHDR_DONE. Never release a queued buffer.
func waitDone(h *midiHdr) bool {
	timeout := time.Now().Add(8 * time.Second)
	for atomic.LoadUint32(&h.Flags)&1 == 0 {
		if time.Now().After(timeout) {
			return false
		}
		time.Sleep(2 * time.Millisecond)
	}
	return true
}
func (w *winMMBackend) Request(in, out int, data []byte) ([]byte, error) {
	if in < 0 || out < 0 || !IsReadRequest(data) {
		return nil, errors.New("Ungültige Leseanfrage")
	}
	var input uintptr
	r, _, _ := winmm.NewProc("midiInOpen").Call(uintptr(unsafe.Pointer(&input)), uintptr(in), 0, 0, 0)
	if r != 0 {
		return nil, fmt.Errorf("MIDI-Eingang nicht verfügbar (%d)", r)
	}
	defer winmm.NewProc("midiInClose").Call(input)
	buf := make([]byte, 65536)
	hdr := midiHdr{BufferLength: uint32(len(buf))}
	var pin runtime.Pinner
	pin.Pin(&hdr)
	pin.Pin(&buf[0])
	defer pin.Unpin()
	hdr.Data = uintptr(unsafe.Pointer(&buf[0]))
	header := func(fn string) uintptr {
		code, _, _ := winmm.NewProc(fn).Call(input, uintptr(unsafe.Pointer(&hdr)), unsafe.Sizeof(hdr))
		return code
	}
	if header("midiInPrepareHeader") != 0 {
		return nil, errors.New("MIDI-Empfang nicht vorbereitet")
	}
	defer func() {
		winmm.NewProc("midiInReset").Call(input)
		for header("midiInUnprepareHeader") == 65 {
			time.Sleep(time.Millisecond)
		}
	}()
	if header("midiInAddBuffer") != 0 {
		return nil, errors.New("MIDI-Eingangspuffer fehlt")
	}
	r, _, _ = winmm.NewProc("midiInStart").Call(input)
	if r != 0 {
		return nil, errors.New("MIDI-Eingang nicht gestartet")
	}
	if e := w.Send(out, data, true); e != nil {
		return nil, e
	}
	if !waitDone(&hdr) || hdr.BytesRecorded > uint32(len(buf)) {
		return nil, errors.New("Keine vollständige Rytm-Antwort")
	}
	return append([]byte(nil), buf[:hdr.BytesRecorded]...), nil
}
