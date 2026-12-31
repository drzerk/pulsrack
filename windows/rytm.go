package main

import (
	"bytes"
	"fmt"
	"math"
	"strings"
)

// Layouts mirror PulsrackKit/RytmDeviceKit and RytmDevicePattern (libanalogrytm, MIT).
var machines = strings.Split("BD Hard|BD Classic|SD Hard|SD Classic|RS Hard|RS Classic|CP Classic|BT Classic|XT Classic|CH Classic|OH Classic|CY Classic|CB Classic|BD FM|SD FM|UT Noise|UT Impulse|CH Metallic|OH Metallic|CY Metallic|CB Metallic|BD Plastic|BD Silky|SD Natural|HH Basic|CY Ride|BD Sharp|Disable|SY Dual VCO|SY Chip|BD Acoustic|SD Acoustic|SY Raw|HH Lab", "|")

func decodeFrame(frame []byte) (*SysExDump, error) {
	d, e := ParseSysEx(frame)
	if e != nil {
		return nil, e
	}
	n := len(d.Raw)
	ok := d.Object == SysExKit && (n == 2610 || n == 2682) || d.Object == SysExPattern && (n == 13101 || n == 13205) || d.Object == SysExSound && (n == 162 || n == 168)
	if !ok || !bytes.Equal(frame, EncodeSysEx(*d)) {
		return nil, fmt.Errorf("Unbekanntes Rytm-Format oder beschädigter Dump")
	}
	return d, nil
}

func soundBytes(d *SysExDump, i int) []byte {
	if d.Object == SysExSound {
		return d.Raw
	}
	size := 162
	if len(d.Raw) == 2682 {
		size = 168
	}
	offset := 46 + i*size
	return d.Raw[offset : offset+size]
}

// Preserve unmodelled fields, including machine-specific synth pages.
func soundFields(t *DrumTrack, raw []byte, write bool) {
	for _, page := range []struct {
		values ParamMap
		offset int
		keys   string
	}{
		{t.Filter, 0x3c, "ATK SUS DEC REL FRQ RES"},
		{t.Amp, 0x4c, "ATK HLD DEC OVR DEL REV - VOL"},
	} {
		for i, k := range strings.Fields(page.keys) {
			if k == "-" {
				continue
			}
			pos := page.offset + 2*i
			if write {
				if v, ok := page.values[k]; ok && v >= 0 && v <= 127 {
					raw[pos] = byte(v)
				}
			} else {
				page.values[k] = int(raw[pos])
			}
		}
	}
}

func (s *StudioState) loadDump(d *SysExDump, track int) {
	if d.Object == SysExPattern {
		s.LivePattern = readPattern(d.Raw)
		return
	}
	if d.Object == SysExKit {
		name := strings.TrimSpace(strings.SplitN(string(d.Raw[4:19]), "\x00", 2)[0])
		if name == "" {
			name = "Rytm Kit"
		}
		s.LiveKit = defaultKit(name)
	}
	for i := range 12 {
		if d.Object == SysExSound && i != track {
			continue
		}
		tr := &s.LiveKit.Tracks[i]
		if d.Object == SysExKit {
			tr.Level = int(d.Raw[20+i*2])
		}
		raw := soundBytes(d, i)
		if id := int(raw[124]); id < len(machines) {
			tr.Machine = machines[id]
		}
		soundFields(tr, raw, false)
	}
}
func (s *StudioState) patch(d SysExDump, track int) (SysExDump, error) {
	d.Raw = bytes.Clone(d.Raw)
	if d.Object == SysExPattern {
		return d, writePattern(d.Raw, s.LivePattern)
	}
	for i := range 12 {
		if d.Object == SysExSound && i != track {
			continue
		}
		t := &s.LiveKit.Tracks[i]
		if t.Locked {
			continue
		}
		if d.Object == SysExKit {
			d.Raw[20+2*i] = byte(clamp(t.Level, 0, 127))
		}
		soundFields(t, soundBytes(&d, i), true)
	}
	return d, nil
}

type layout struct{ width, size, locks, g int }

func patternLayout(b []byte) layout {
	w, n := 14, 641
	if len(b) == 13205 {
		w, n = 16, 649
	}
	l := 4 + 13*n
	return layout{w, n, l, l + 72*66}
}
func (l layout) flags(b []byte, t, j int, write *int) int {
	f := 0
	for n := range l.width {
		bit := j*l.width + n
		p := 4 + t*l.size + bit/8
		mask := byte(128 >> (bit % 8))
		if write != nil {
			b[p] &= ^mask
			if *write&(1<<(l.width-1-n)) != 0 {
				b[p] |= mask
			}
		}
		f <<= 1
		if b[p]&mask != 0 {
			f++
		}
	}
	return f
}

var conditions = map[int]string{127: "100%", 7: "25%", 10: "50%", 13: "75%", 30: "1:2", 31: "2:2", 35: "1:4"}

func readPattern(b []byte) RytmPatternState {
	l := patternLayout(b)
	g := b[l.g:]
	p := RytmPatternState{Name: "Rytm Pattern", Length: clamp(int(g[1]), 1, 64), BPM: clampFloat(float64(int(g[9])*256+int(g[10]))/120, 30, 300), Swing: 50 + min(30, int(g[5]))}
	for i := range 12 {
		t := &p.Tracks[i]
		notes := b[4+l.size*i+l.width*8:]
		settings := notes[448:]
		t.Length = p.Length
		if g[6] != 0 {
			t.Length = clamp(int(settings[5]), 1, 64)
		}
		for j := range 64 {
			f := l.flags(b, i, j, nil)
			v := notes[64+j]
			if v == 255 {
				v = settings[1]
			}
			n := notes[j] & 127
			m := int(notes[192+j] & 63)
			if m >= 32 {
				m -= 64
			}
			c := int(notes[j]&128)>>1 | int(notes[192+j]&192)>>2 | int(notes[256+j]&128)>>4 | int(notes[320+j]&224)>>5
			x := StepTrig{Enabled: f&1 != 0, Accent: f&8 != 0, Velocity: int(v), Micro: m, Condition: conditions[c]}
			if x.Condition == "" {
				x.Condition = "100%"
			}
			if n != 127 {
				x.Note = int(n) - int(settings[0])
			}
			t.Steps[j] = x
		}
	}
	return p
}
func writePattern(b []byte, p RytmPatternState) error {
	l := patternLayout(b)
	old := readPattern(b)
	g := b[l.g:]
	if p.BPM != old.BPM {
		v := int(math.Round(p.BPM * 120))
		g[9] = byte(v >> 8)
		g[10] = byte(v)
	}
	if p.Swing != old.Swing {
		g[5] = byte(clamp(p.Swing-50, 0, 30))
	}
	for i, t := range p.Tracks {
		if t.Length != old.Tracks[i].Length {
			g[6] = 1
			for k, tr := range p.Tracks {
				b[4+l.size*k+l.width*8+448+5] = byte(clamp(tr.Length, 1, 64))
			}
			break
		}
	}
	for i, t := range p.Tracks {
		notes := b[4+l.size*i+l.width*8:]
		settings := notes[448:]
		for j, x := range t.Steps {
			prev := old.Tracks[i].Steps[j]
			if x.Enabled != prev.Enabled || x.Accent != prev.Accent {
				f := l.flags(b, i, j, nil)
				if x.Enabled && !prev.Enabled {
					f |= int(settings[3])<<8 | int(settings[4])
				}
				f &^= 9
				if x.Enabled {
					f |= 1
				}
				if x.Accent {
					f |= 8
				}
				l.flags(b, i, j, &f)
			}
			if x.Note != prev.Note {
				note := clamp(int(settings[0])+x.Note, 0, 126)
				if x.Note == 0 {
					note = 127
				}
				notes[j] = notes[j]&128 | byte(note)
			}
			if x.Velocity != prev.Velocity {
				notes[64+j] = byte(clamp(x.Velocity, 1, 127))
			}
			if x.Micro != prev.Micro {
				notes[192+j] = notes[192+j]&192 | byte(x.Micro)&63
			}
			if x.Condition != prev.Condition {
				for c, name := range conditions {
					if name == x.Condition {
						notes[j] = notes[j]&127 | byte(c&64)<<1
						notes[192+j] = notes[192+j]&63 | byte(c&48)<<2
						notes[256+j] = notes[256+j]&127 | byte(c&8)<<4
						notes[320+j] = notes[320+j]&31 | byte(c&7)<<5
					}
				}
			}
		}
	}
	return nil
}
