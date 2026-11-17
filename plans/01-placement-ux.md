# 01 — Placement UX

Status: done (2026-11-13)

## Problem

The first build made placing the image feel like a one-shot modal step:

- ARKit's `ARCoachingOverlayView` covered the screen with "Move iPhone to Start"
  whenever tracking was uncertain — including after the user had already placed
  the image. It looked like the app was stuck.
- `place(at:)` guarded on `!didPlace`, so tapping the paper again did nothing.
- The only way to place again was a `•••` menu → "Place again", and the same menu
  held "Center", which was easy to confuse with re-placing.
- If the first raycast missed every detected plane, the image could land in an
  awkward spot with no obvious recovery.

## Decision

- **Tap the paper anywhere = place / re-place.** No lock-out after the first
  placement.
- **Place is a permanent button** in the control panel, always available, never
  hidden behind a menu.
- **Reset was removed in V3.** It reset the current placement's fit, but users
  read it as "start over". The third action in the panel is now **Clear**, which
  lifts the reference off the canvas but keeps it loaded. The placement card
  becomes "Reference cleared", and a tap or **Place** puts the same picture back.
  No photo picker opens; the back arrow returns home to choose a different
  picture. The "No reference image" card is kept for a genuinely empty screen.
- The `•••` menu is gone. So is `ARCoachingOverlayView`; the app owns its copy.
- Placing from Freeze or Lock returns to editing first, so the new placement can
  be adjusted.
- If ARKit has no plane yet, use a **gaze fallback**: intersect the camera's
  forward ray with an assumed desk ~30 cm below the camera, clamped to 0.3–1.0 m.
  Never place the image at a fixed 35 cm in front and 28 cm down regardless of
  where the phone is pointing.
- **Panning must not depend on a raycast.** The first implementation moved the
  node by comparing raycast hits on the detected plane; when the finger wasn't
  over a plane (common on paper), the image refused to move even though pinch and
  twist worked. Pan now converts the drag into metres along the surface.
- **Movement is screen-relative.** Camera-local X/Z axes did not match the
  rendered screen on-device (left/right moved the image up/down). V3 projects the
  outline into the view, unprojects points to its right and above onto the table
  plane, and uses those world vectors for both dragging and the pad.
- **Add a circular nudge pad** (up/down/left/right triangles) for precise 2 cm
  steps, because dragging a perspective projection is not precise enough for
  lining up a page.
- **Freeze and Lock live in the top bar.** Freeze stays world-anchored and pauses
  gestures, so the paper can be slid underneath. Lock pins the outline to the
  camera, hides the HUD, and suppresses all placement guidance; a small Unlock
  capsule is the only control. Both are for "I am happy with this; don't let
  anything move", but Freeze still belongs to the room while Lock belongs to the
  screen.

## Implementation

- `ARSceneController.place(at:)` no longer checks `didPlace`; it records
  `placementTransform` every time.
- `placeAtScreenCentre()` is used by the **Place** button (screen centre tap).
- `gazePosition(frame:)` in `ARSceneController.swift` implements the desk-plane
  fallback.
- `AppModel.placeInFront()` returns to `.editing` before placing.
- `handleTap` ignores taps unless the placement mode is `.editing`.
- `surfaceBasis(at:)` projects the outline, clamps the anchor on screen, and
  unprojects `anchor + 36 pt` right / `anchor - 36 pt` up onto the plane. It
  returns separate X/Y metres-per-point so panning stays 1:1 with the screen even
  near the horizon. `cameraPlanarAxes()` + a FOV estimate remain as a fallback.
- The pad calls `nudge(right:away:)`, which uses the same basis in fixed 2 cm
  steps and keeps the node's height constant.
- `AppModel.clearCanvas()` returns to `.editing`, calls `ar.resetPlacement()` (which
  hides the node without dropping `currentImage`), and stays on `.trace`.
  `AppModel.close()` is the full discard used by the back arrow.
- The app's own hint card ("Point at your paper / Tap anywhere…") is the only
  coaching UI. After Clear it reads "Reference cleared / Tap anywhere or press
  Place to put the same picture back." It is hidden when frozen, locked or placed.

## Verification

- Device build and simulator build both pass.
- Tap while placed moves the outline to the new point (device test pending).
- Screen-relative movement was derived on-device; user test pending for pad axes,
  drag axes, and Clear → re-place.
- No `ARCoachingOverlayView` remains in the project (`rg ARCoachingOverlayView`).
- Simulator `-demo-empty` still shows the "No reference image" card with library
  and camera buttons. `-demo-placed` shows the Freeze/Lock buttons;
  `-demo-frozen` pauses gestures; `-demo-locked` confirms the HUD and placement
  guidance are gone; `-demo-cleared` shows the preserved-picture card.

## Open questions

- Should a long press pick the image up (preview follows finger before release)?
- How well does the desk-plane fallback behave on a wall or a standing desk?
