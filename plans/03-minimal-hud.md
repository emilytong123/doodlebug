# 03 — Minimal HUD

Status: done (2026-11-13)

## Problem

The tracing screen had grown a `•••` menu, a Hide button, a Rotate button, a
Center button, and a coaching overlay. The result was five ways to move the image
and two ways to hide the UI, with no clear primary action.

## Decision

Keep exactly one control for each job:

| Control | Job |
| --- | --- |
| **‹** | Back to home (discards the current reference) |
| **?** | Open help |
| **Outline / Grayscale / Color** | Choose what is drawn |
| **Flashlight** (only if the device has one) | Light the paper |
| **Freeze** (top bar, snowflake, once placed) | Hold the outline in the room while the paper slides underneath |
| **Lock** (top bar, once placed) | Pin the outline to the screen and hide the HUD for drawing |
| **⌄ gold chevron** (top-left of the sheet) | Minimise the sheet — unambiguous |
| **Opacity** | See the pencil underneath |
| **Detail / Contrast** | Tune the current mode (hidden in Color) |
| **Circular arrow pad** | Nudge the outline 2 cm up/down/left/right |
| **Place** | Drop the outline at screen centre (always available) |
| **Clear** | Lift the picture off the canvas, keeping it ready to place again |
| **Flip** | Mirror horizontally |
| **⌃ gold chevron** (bottom-right, minimized state) | Bring the sheet back |

- **Hide is gone.** Hiding the HUD now means minimising the bottom sheet; the
  gold chevron says exactly that.
- **Rotate is gone.** The twist gesture covers it; a button that snaps 90° fights
  with free rotation and can't be undone intuitively.
- **The `•••` menu is gone.** Nothing lives behind it any more, and there is no
  duplicate Lock/Hide/Help entry.
- **Freeze and Lock moved to the top bar**, next to each other, the torch and
  help. Both only appear once the image is placed and turn salmon when active.
  Freeze keeps the world anchor and pauses gestures. Lock reparents the outline
  to the camera, hides the HUD, and leaves only a small Unlock capsule.
- **Help is the `?` in the top bar** (the home screen also links here). The sheet
  is a numbered, icon-led walkthrough from choosing a picture through Clear.
- Everything is reachable with one tap; there is no mode-dependent discovery.
- The sheet uses two columns: the arrow pad on the left, Place/Flip/Clear stacked
  on the right, so the sheet stays short despite the extra control.
- **Clear replaces Reset.** Reset's "restore the fit" job was rarely used and
  easily confused with starting over. Clear now lifts the picture off the canvas
  but keeps it loaded: the placement card becomes "Reference cleared", and a tap
  or **Place** puts the same picture back. No picker opens automatically. The
  back arrow returns home (and clears the reference) when you want a different
  picture. The "No reference image" card is reserved for a genuinely empty trace
  screen.

## Implementation

- `Views/TraceView.swift` builds the HUD from `GlassIconButton`, `ModePicker`,
  `SliderRow`, `NudgePad`, and `SheetAction` in `Support/Components.swift`.
- The sheet is one `glassPanel()`; minimise animates the whole HUD out and leaves
  only the reveal chevron.
- The placement hint card sits directly above the sheet and disappears the moment
  the image is placed; a short "Drag, pinch and twist…" toast confirms placement.
- All icon-only buttons carry accessibility labels; each pad arrow has its own
  ("Move outline away / towards you / left / right"). Freeze and Lock expose
  their active state via a salmon tint; the locked HUD leaves an "Unlock"
  capsule in the bottom-right.

## Verification

- Simulator screenshot at 402 × 874 pt: all five controls fit in one row, labels
  are 10.5 pt and readable, sliders keep 44 pt touch targets.
- Simulator `-demo-empty`: the mode picker, placement hint and control panel are
  hidden; the empty card shows "Choose photo" and "Camera".
- Simulator `-demo-frozen` and `-demo-locked` show the snowflake and padlock
  states; locked hides the HUD and leaves only Unlock.
- Simulator `-trace-help`: the large sheet scrolls through all ten numbered steps.
- Home → trace → minimize → reveal works with the same state (`model.showUI`).
- Web parity: `Reset / Flip / Lock` plus the same gold minimisation chevron; the
  old Hide/Rotate buttons and the drag handle are removed. The pad is iOS-only for
  now (the web overlay already drags freely in 2D). The web app has not yet been
  synced with the Freeze/Lock split, Clear/back changes, or help copy.

## Open questions

- Should the opacity slider get a numeric field instead of a readout?
- Does Clear need an undo (restore the previous image) or is the picker enough?
