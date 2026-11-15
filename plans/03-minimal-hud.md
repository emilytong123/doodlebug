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
| **×** | Leave tracing |
| **?** | Open help |
| **Outline / Grayscale / Color** | Choose what is drawn |
| **Flashlight** (only if the device has one) | Light the paper |
| **Lock** (top bar, appears once placed) | Freeze the outline; slide paper underneath |
| **⌄ gold chevron** (top-left of the sheet) | Minimise the sheet — unambiguous |
| **Opacity** | See the pencil underneath |
| **Detail / Contrast** | Tune the current mode (hidden in Color) |
| **Circular arrow pad** | Nudge the outline 2 cm up/down/left/right |
| **Place** | Drop the outline at screen centre (always available) |
| **Reset** | Restore the fit of the current placement |
| **Flip** | Mirror horizontally |
| **⌃ gold chevron** (bottom-right, minimized state) | Bring the sheet back |

- **Hide is gone.** Hiding the HUD now means minimising the bottom sheet; the
  gold chevron says exactly that.
- **Rotate is gone.** The twist gesture covers it; a button that snaps 90° fights
  with free rotation and can't be undone intuitively.
- **The `•••` menu is gone.** Nothing lives behind it any more, and there is no
  duplicate Lock/Hide/Help entry.
- **Lock moved to the top bar**, next to help and the torch. It only appears once
  the image is placed, and it turns salmon when active.
- **Help is the `?` in the top bar** (the home screen also links here).
- Everything is reachable with one tap; there is no mode-dependent discovery.
- The sheet uses two columns: the arrow pad on the left, Place/Reset/Flip stacked
  on the right, so the sheet stays short despite the extra control.

## Implementation

- `Views/TraceView.swift` builds the HUD from `GlassIconButton`, `ModePicker`,
  `SliderRow`, `NudgePad`, and `SheetAction` in `Support/Components.swift`.
- The sheet is one `glassPanel()`; minimise animates the whole HUD out and leaves
  only the reveal chevron.
- The placement hint card sits directly above the sheet and disappears the moment
  the image is placed; a short "Drag, pinch and twist…" toast confirms placement.
- All icon-only buttons carry accessibility labels; each pad arrow has its own
  ("Move outline away / towards you / left / right"). The Lock button exposes its
  pressed state via a salmon tint.

## Verification

- Simulator screenshot at 402 × 874 pt: all five controls fit in one row, labels
  are 10.5 pt and readable, sliders keep 44 pt touch targets.
- Home → trace → minimize → reveal works with the same state (`model.showUI`).
- Web parity: `Reset / Flip / Lock` plus the same gold minimisation chevron; the
  old Hide/Rotate buttons and the drag handle are removed. The pad is iOS-only for
  now (the web overlay already drags freely in 2D).

## Open questions

- Should the opacity slider get a numeric field instead of a readout?
- A small "fit" animation on Reset would make the change easier to follow.
