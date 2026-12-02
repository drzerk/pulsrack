# Collider Design System

Native macOS pro-audio design system inspired by Elektron Overbridge and Analog Rytm MKII, built on Apple's macOS 26 guidelines and a strict 4-pt layout grid.

## 1. Accent & Brand (`UI/Theme.swift`)
- `ThemeStore.defaultID` stays `"system"`; `ThemeStore.brand` is **Elektron Amber** (`light: 0xFF9F4A`, `base: 0xFF6A00`, `deep: 0xC44A00`), active automatically when macOS Accent is Multicolor or selectable explicitly in **Settings > Appearance**.
- Views never hard-code accent hexes; always read `.tint`, `Palette.accent`, `Palette.accentText`, or `Palette.onAccent`.

## 2. Spacing & Grid (`UI/Grid.swift`)
- Every margin, padding, spacing, width, height, and corner radius sits on the 4-pt `Space` scale (`xs 4`, `sm 8`, `md 12`, `lg 16`, `xl 20`, `xxl 24`, `section 32`, `margin 20`).
- Verified after every layout change with `tools/grid-lint.sh` and `tools/check-layout.swift`.

## 3. Surfaces, Radii, Layout & Motion (`UI/Tokens.swift`)
- `StudioSurface`: Adaptive four-variant colors (`light`, `dark`, `highContrastLight`, `highContrastDark`) for `card`, `cardElevated`, `encoderTrack`, `stepOff`, `hairline`, `lockBadge`, and semantic page accents (`synth`, `sample`, `filter`, `amp`, `lfo`, `fx`).
- `Radius`: `xs 4` (step indicators), `sm 8` (pads, buttons, encoders), `md 12` (parameter cards), `lg 16` (XY vector pads & console modules). Inner radii follow `outer - inset`.
- `Motion`: `quick` (`0.12s`), `ui` (`0.18s`), and `morph` (`0.08s`); workspace switching and search never animate.

## 4. Pro-Audio Controls (`UI/Controls.swift`)
- `RotaryEncoderView`: GPU `Canvas` rotary dial supporting unipolar (`0..max`) and bipolar (`-min..+max` center-zero) arcs, vertical drag (`Shift` for 1-unit fine steps), double-click reset to default, `Option+Click` Parameter Lock toggle, and full VoiceOver `accessibilityAdjustableAction`.
- `XYVectorPadView`: 2D vector pad with crosshair grid, spring-back or latch mode, and live dual-parameter streaming.
- `RytmPadButton`: Velocity/selection pad for the persistent 12-pad strip (`BD`..`CB`), showing track code, active machine `shortCode`, mute dot, choke indicator, and Track Lock badge.
