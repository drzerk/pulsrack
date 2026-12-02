# Glossary

| Term | Means | Not |
| --- | --- | --- |
| Kit | Complete 12-track drum voice setup plus Master FX, 12 Scenes, and 12 Performances | patch, preset, program |
| Track | One of the Analog Rytm's 12 drum voices (`BD` through `CB`) | channel, slot, pad voice |
| Machine | Synthesis engine assigned to a Track (one of 34 OS 1.70 engines) | model, synth type, oscillator |
| Page | Parameter group on a Track or Master FX (`Trig`, `Synth`, `Sample`, `Filter`, `Amp`, `LFO`, `Delay`, `Reverb`, `Distortion`, `Compressor`, `FX LFO`) | tab, section, block |
| Parameter | Single controllable synthesis, sample, filter, amp, LFO, or FX value (`RYTMParameter`) | knob, control, CC |
| Lock | Guardrail flag on a Parameter, Page, Track, Pad, or Sequence that protects it from Randomize, Flavor, or Morph | freeze, pin, protect |
| Flavor | Heuristic sound-design generator (*Subs*, *Tonal*, *Snap*, *Dark*, *Dirty*, *Sparkle*) that shapes unlocked voices musically | preset, style, mood |
| Snapshot | One of 12 memory slots in a Snapshot Bank holding a full Kit for instant recall and A/B morphing | memory, save slot, bank item |
| Morph | Continuous interpolation between Snapshot A and Snapshot B across all unlocked parameters | crossfade, blend, interpolate |
| Pattern | 12-track rhythm sequence of up to 64 steps per track with Euclidean settings, microtiming, conditions, and P-locks | beat, sequence, clip |
| Trig | Active sequencer step on a Track, optionally holding P-locks and a Trig Condition (`TRC`) | step, note, hit |
| P-Lock | Step-specific parameter override on a Trig | step automation, step lock |
| Scene | One of 12 pads (`S1`–`S12`) that applies instant multi-parameter overrides while active | snapshot pad, mute group |
| Performance | One of 12 pressure/macro pads (`P1`–`P12`) that sweeps up to 4 bipolar parameter offsets continuously | macro, mod wheel |
| Commit | Bake active Performance macro offsets permanently into the Kit's base parameter values and zero the macros | apply, flatten, merge |
| Push to Rytm | Transmit the staged Kit or Pattern to the Analog Rytm's live `0x80` workbuffer via SysEx | upload, dump, overwrite |
| Pull from Rytm | Request and decode the live Kit or Pattern from the Analog Rytm via SysEx | download, fetch, receive |
