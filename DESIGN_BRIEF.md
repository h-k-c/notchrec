# VideoLoom — UI/UX Design Brief

**Request:** Redesign the primary user-facing interface of VideoLoom, a macOS screen recorder.
Keep all features intact. Improve clarity, visual hierarchy, and delight without breaking the
compact floating-widget paradigm.

---

## 1. What VideoLoom Is

VideoLoom is a **macOS-only screen recorder** distributed as a standalone `.app`.
Its entire UI lives inside a **floating frosted-glass pill** — a compact, always-on-top
control bar that hovers near the bottom of the screen. There is no traditional app window.
The pill has three distinct faces that morph into each other:

| Face | When shown |
|------|-----------|
| **Setup Bar** | App is idle — user configures sources and devices before recording |
| **Recording Bar** | A recording is active |
| **Finished Bar** | A recording just stopped and the file was saved |

A **Settings panel** (separate floating window) is accessible from the Setup Bar.

---

## 2. Setup Bar — The Primary Design Target

This is the idle state users see first and spend most time in.

### 2a. Layout (current)

```
[ Screen▾ ] [ Region ] [ Window/App▾ ] | ● | [ Camera▾ ] [ Sound▾ ] [ ⚙▾ ] [ ↙ ]
                        LEFT GROUP          CENTER        RIGHT GROUP
```

- The pill is a **capsule shape**, ~46 pt tall, width expands to fit content.
- Left group and right group are padded to equal width so the record button sits at the exact geometric center.
- A **PillDivider** (thin 1 px vertical hairline) separates each section.
- The pill can be **collapsed to a small circular orb** (46×46 pt) by pressing the `↙` button. Tapping the orb expands it back. The switch is instant (no animation).
- The pill is **draggable** anywhere on screen. It remembers its position.

### 2b. Left group — Capture Source Pickers

Three icon-menus for selecting *what* to record. Only one source is active at a time.

1. **Screen picker** (`display` icon, blue accent)
   - Dropdown lists all connected displays by name and resolution (e.g. "Built-in Retina · 2560×1600")
   - Selected display shown with a device-specific sub-glyph (laptop icon for MacBook, display icon for external monitors)
   - Active state: icon tinted blue

2. **Region picker** (`crop` icon, cyan accent)
   - Single button (no dropdown). Clicking launches a drag-to-select overlay on the screen.
   - While a region is selected, a persistent indicator rectangle is drawn on screen; clicking the icon re-opens the drag-selection.
   - Active state: icon tinted cyan, viewfinder sub-glyph appears

3. **Window / App picker** (`macwindow.on.rectangle` icon, purple accent)
   - Dropdown has two sections: **Apps** (by name, with app icon, and window count) and **Windows** (by app name + window title, with app icon).
   - Active state: icon tinted purple; the selected app's icon replaces the generic window icon.

### 2c. Center — Record Button

- **38 pt diameter** solid circle with a blue top→bottom gradient fill + subtle white inner stroke.
- `video.fill` SF Symbol in white, 15 pt bold.
- Pressing starts recording (or begins a 3-2-1 countdown if enabled in settings).
- Scales down on press (haptic-style spring animation), then bounces back.
- While preparing or stopping, button becomes semi-transparent and non-interactive.

### 2d. Right group — Device Controls + Utilities

4. **Camera menu** (`video.fill` / `video.slash.fill` icon, cyan accent)
   - Dropdown: "Turn off camera" + list of available cameras (with device-type glyphs: iPhone, MacBook, USB).
   - Camera style submenu (below a Divider):
     - **Circle Bubble** — floating circular PiP overlay, Loom-style
     - **Person Cutout** — Vision-based background removal, person silhouette shown frameless on desktop
   - Active state: icon tinted cyan. Camera must be enabled AND recording active for the overlay to appear on screen.

5. **Sound menu** (mic icon, green accent) — **Mic + system audio merged into one slot**
   - Dropdown: "Turn off microphone" + list of available microphones (with device glyphs: AirPods, headphones, built-in laptop mic, etc.)
   - Below a Divider: "System Audio" toggle (captures Mac audio output).
   - Active state: shows `mic.fill` when mic only, `speaker.wave.2.fill` when system audio only, `mic.fill` with a `waveform` sub-glyph when both are on.

6. **Gear menu** (`gearshape.fill`, dimmed ink)
   - "Settings…" — opens the Settings panel
   - "Quit VideoLoom"

7. **Collapse button** (`arrow.down.right.and.arrow.up.left`, 20 pt wide)
   - Collapses the pill to a small orb.

### 2e. Error Banner

When a permission is missing or an error occurs, a **secondary pill** slides in *above* the main pill.
- Red for generic errors, orange for permission prompts.
- Permission prompt includes an "Open Settings" CTA button (blue capsule) + dismiss `✕`.
- Auto-dismisses after 8 seconds (unless it's a permission error).

---

## 3. Recording Bar

Replaces the Setup Bar when a recording is active.

```
[ SourceIcon ] | ● REC  00:00:00  [ ∿ mic meter ] [ ‼ disk ] | ⏸ 🎤 📷 ✏ ↕ ■ |
```

- **Source icon** — shows what's being recorded (display, crop, or app icon). Read-only.
- **REC indicator** — pulsing red dot + "REC" label (or "PAUSED" + orange when paused). Pulsing dot expands-and-fades in a loop; core dot has a subtle breathe effect.
- **Timecode** — `HH:MM:SS` in monospaced font with a spring number-roll animation on each tick.
- **Mic meter** (visible only in expanded mode) — 9-bar animated waveform + mic icon. Currently driven by a sine-wave simulation (not real audio levels).
- **Low disk warning** — orange `externaldrive.badge.exclamationmark` icon appears when disk space runs low.
- **Controls row** (right side):
  - Pause / Resume toggle
  - Mic mute toggle
  - Screenshot (camera icon) — captures a screenshot mid-recording. A thumbnail of the captured image pops up over the button for ~1 second, then fades.
  - Annotate toggle — enables on-screen drawing overlay.
  - Minimize toggle — collapses the timer and mic meter, showing just the dot + timecode + controls.
  - Stop button (red square).
- A white **shutter flash** overlay briefly covers the whole pill when a screenshot is taken.

---

## 4. Finished Bar

Appears for a few seconds after recording stops.

```
[ ✓ ] 已保存   recording-2025-07-11.mp4   [ Open File ]  [ Done ]
```

- Green checkmark + "Saved" label.
- Truncated filename.
- "Open File" (blue capsule button) → reveals file in Finder.
- "Done" (ghost capsule button) → dismisses.
- Green-tinted stroke around the whole pill capsule (subtle celebratory state).

---

## 5. Settings Panel

A separate floating window (~380 pt wide), same frosted glass aesthetic. Four cards:

| Card | Settings |
|------|---------|
| **Save Location** | Output folder picker |
| **Video** | Codec (H.264 / HEVC), Quality (Economy / Balanced / High), Resolution (Native / 75% / 50%), FPS (10–60 in steps of 5) |
| **Camera Overlay** | Style (Bubble / Cutout), Size slider (10–30% of screen height), note: draggable during recording |
| **Recording** | Countdown (Off / 3-2-1), Export Audio (.m4a sidecar toggle), Global hotkey reminder ⌘⇧R |

Controls use a custom `GlassSegmented` segmented picker and `GlassButton` style — both frosted/translucent, consistent with the pill.

---

## 6. Camera Overlay (floating on desktop, not part of the pill)

Appears only when recording is active and camera is enabled. Two styles:

**Bubble style**
- Floating circular window (no title bar, no shadow), size = 18% of screen height by default (adjustable).
- Positioned in a corner (default: bottom-right). Draggable anywhere during recording.
- Round crop, live camera feed.

**Person Cutout style**
- Transparent floating window, wider aspect ratio (~16:9, 2.2× the bubble diameter).
- Uses Apple Vision framework (`VNGeneratePersonSegmentationRequest`) to mask out the background in real-time at 30 fps.
- Person is composited onto a fully transparent background — appears to "float" on the desktop with no frame or boundary.
- No shadow on the window itself.

---

## 7. Visual Design Language (current)

- **Glass morphism capsule** — `NSVisualEffectView` with `.popover` material + custom capsule mask. On macOS 26+, uses the new `GlassEffect` API.
- **Color palette** — light glass base; dark "ink" glyphs (black at 92% opacity). Category accents: blue (screen), cyan (camera/region), green (audio), purple (window/app), orange (warnings), red (errors / stop / recording).
- **Typography** — SF Pro / SF Mono throughout. Pill controls use 14–15 pt semibold SF Symbols.
- **Shadows** — ambient drop shadow (30 pt radius, 30% opacity) + contact shadow (6 pt, 18%). No shadows on overlay panels.
- **Animation** — spring-based; `response: 0.34, dampingFraction: 0.62` for taps; `response: 0.40, dampingFraction: 0.9` for structural transitions. Collapse/expand is instant (no transition).

---

## 8. UX Constraints (must be preserved in any redesign)

1. **Floating, always-on-top** — the UI must not block the screen content being recorded; compact footprint is critical.
2. **Draggable anywhere** — users need to reposition the pill to uncover content underneath.
3. **Collapsible** — must have a minimal-footprint mode (currently a ~46 pt orb).
4. **All three states must be visually distinct** — Setup / Recording / Finished must be instantly recognisable.
5. **One-click record** — the record button must be immediately reachable from the idle state, no modal dialogs.
6. **Icon menus, not full dropdowns** — the current compact icon-menu pattern (icon = whole click target, no visible dropdown arrow) keeps the pill narrow; any redesign should maintain this density or improve on it.
7. **Keyboard shortcut** — ⌘⇧R starts/stops recording from anywhere; the pill UI just mirrors that state.
8. **Camera overlay is independent** — it's a separate window managed outside the pill.

---

## 9. Pain Points to Address

- The pill is **too wide** when all sources and devices are shown; on small screens the pill can span a significant fraction of the width.
- The collapse button (`↙`) is easy to miss — it looks like just another icon.
- No clear visual separation between "what you're recording" (left) and "how you're recording" (right).
- The Recording Bar's controls row feels dense; pause, mute, screenshot, annotate, minimize, stop are all the same size with no hierarchy.
- The Finished Bar appears in the same spot as the Setup/Recording bar — easy to accidentally dismiss.

---

## 10. Deliverable Expectations

- Redesign the **Setup Bar** as the primary focus.
- Optionally update the Recording Bar and Finished Bar for consistency.
- The Settings panel layout can be improved but is lower priority.
- All 7 controls in the Setup Bar must remain accessible (3 source pickers + record + camera + sound + gear), plus collapse.
- Provide light-mode comps; dark mode and system-appearance-adaptive versions are a bonus.
- Annotations or a brief rationale for major layout decisions are appreciated.
