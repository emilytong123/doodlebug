# 02 — Modes

Status: done (2026-11-13)

## Problem

The mode names described the *effect* (Pencil, Photo) rather than what the user
sees on the paper, and "Pencil" produced a transparent ink texture that was hard
to line up with real pencil work. The mode picker also needed to read as three
equal choices.

## Decision

| Mode | What is drawn | Detail slider |
| --- | --- | --- |
| **Outline** | Edges only, dark ink on transparency | **Detail** — more or fewer edges |
| **Grayscale** | The original photo, desaturated, with a contrast curve | **Contrast** |
| **Color** | The untouched photo | Hidden — nothing to tune |

- Outline is still the default: it is the most useful mode for tracing.
- Grayscale is a *photo*, not a pencil sketch: colour removed, then a contrast
  curve. This keeps shading and texture readable under the pencil.
- Color hides the second slider so the panel doesn't imply a control that does
  nothing.
- The slider title changes with the mode (`TraceMode.detailTitle`), and the
  readout is a 0–100 number rather than a fake percentage.

## Implementation

- `TraceMode` in `Support/Theme.swift` owns `title`, `showsDetail`, and
  `detailTitle`.
- `ImageProcessing.render(source:mode:detail:)` switches on the mode; the old
  `pencil` pipeline is deleted.
- Grayscale uses `CIPhotoEffectMono` + `CIColorControls` (contrast
  0.85…1.80, saturation 0) so the slider has a visible, useful range.
- `TraceView` shows the detail row only when `mode.showsDetail`.
- Web parity: `makeGrayscale()` in `web/app.js` does the same per-pixel curve and
  relabels the row; `Color` hides the row.

## Verification

- Builds pass; switching modes in the simulator mock re-renders the overlay.
- Grayscale at 0 is soft and flat; at 100 it is punchy but not clipped.
- Web `buildProcessed` cache key includes mode and detail.

## Open questions

- Would a fourth mode ("Blueprint" / high-contrast line) help?
- Grayscale contrast values are tuned by eye; a device test in daylight is
  pending.
