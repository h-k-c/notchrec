Design a floating frosted-glass control bar (toolbar) for a screen recorder app. The bar is a pill-shaped capsule that floats at the bottom center of the screen. It has three distinct states:

---

**STATE 1 — SETUP BAR (idle, before recording)**

A horizontal pill bar divided into three sections separated by thin vertical hairlines:

LEFT SECTION — Capture source pickers (3 icon buttons):
- Screen icon (blue) — dropdown to select which display to record
- Crop/region icon (cyan) — click to drag-select a screen region
- Window icon (purple) — dropdown to pick a specific app or window

CENTER — Record button:
- A solid circle button (slightly larger than the icons) with a blue gradient fill and a video camera icon in white
- This is the primary action; it must be visually dominant and centered in the bar

RIGHT SECTION — Device controls (4 icon buttons):
- Camera icon (cyan) — dropdown to enable/disable camera and choose camera style
- Microphone icon (green) — dropdown to pick mic and toggle system audio
- Gear icon (dimmed) — settings and quit
- Collapse icon (very small, dimmed) — collapses the bar to a small circle orb

Visual style:
- Frosted glass / blur background, light-mode, translucent capsule shape
- Dark glyphs on light glass (Control Center style from macOS)
- Icon buttons are ~34×34pt, the record circle is ~38pt diameter
- Subtle top highlight sheen on the glass, thin white rim stroke around the capsule
- Soft drop shadow beneath the pill

---

**STATE 2 — RECORDING BAR (active recording)**

Same pill shape, different content:

LEFT: Small icon showing what's being recorded (screen/crop/app icon)
| divider |
CENTER-LEFT: Pulsing red dot + "REC" label + HH:MM:SS monospaced timer
| divider |
CENTER: Animated mic waveform bars (9 bars, green)
RIGHT: Control buttons in a row — Pause, Mute mic, Screenshot, Annotate, Minimize, Stop (red square)

- The pulsing dot has a soft expanding halo ring animation
- The timer digits roll with a spring animation on each tick
- Stop button uses a red accent to stand out as the destructive action

---

**STATE 3 — FINISHED BAR (just saved)**

Same pill shape, green-tinted stroke border:

[ Green checkmark ] "Saved"  filename.mp4  [ Open File (blue capsule button) ]  [ Done (ghost button) ]

---

**COLLAPSED STATE**

When collapsed: the entire bar shrinks to a single circle orb (~46pt diameter), same glass material. Tapping it expands back to the Setup Bar.

---

**ERROR BANNER**

A smaller secondary pill appears floating above the main pill:
- Orange lock icon + error message text + "Open Settings" blue button + dismiss X
- Same frosted glass capsule style, slightly narrower

---

**Design goals:**
- The bar should feel lightweight and non-intrusive — users need to see the screen behind it
- The record button must always be the visual center and most prominent element
- All three states should be instantly recognizable at a glance
- Maintain the frosted glass / blur aesthetic throughout
- Icons should use clean SF Symbols-style glyphs (outline style for inactive, filled for active)
- Active/selected states use color tinting; inactive controls use dimmed dark ink

Please design all three main states (Setup, Recording, Finished) plus the collapsed orb in a single comp.
