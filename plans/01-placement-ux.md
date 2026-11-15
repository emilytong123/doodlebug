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
- **Reset now means reset the fit of the current placement** (position, scale,
  rotation back to the placed baseline). It is not a second way to place.
- The `•••` menu is gone. So is `ARCoachingOverlayView`; the app owns its copy.
- Placing unlocks a locked image first, so the new placement can be adjusted.
- If ARKit has no plane yet, use a **gaze fallback**: intersect the camera's
  forward ray with an assumed desk ~30 cm below the camera, clamped to 0.3–1.0 m.
  Never place the image at a fixed 35 cm in front and 28 cm down regardless of
  where the phone is pointing.
- **Panning must not depend on a raycast.** The first implementation moved the
  node by comparing raycast hits on the detected plane; when the finger wasn't
  over a plane (common on paper), the image refused to move even though pinch and
  twist worked. Pan now converts the drag into metres along the camera's
  projected right/forward axes.
- **Add a circular nudge pad** (up/down/left/right triangles) for precise 2 cm
  steps, because dragging a perspective projection is not precise enough for
  lining up a page.
- **Lock lives in the top bar** and suppresses the placement card, the fit toast,
  and the nudge pad while active. Locking is for "I am happy with this; don't let
  anything move" — so it must never show placement guidance.

## Implementation

- `ARSceneController.place(at:)` no longer checks `didPlace`; it records
  `placementTransform` every time so **Reset** has a fresh baseline.
- `placeAtScreenCentre()` is used by the **Place** button (screen centre tap).
- `gazePosition(frame:)` in `ARSceneController.swift` implements the desk-plane
  fallback.
- `AppModel.placeInFront()` clears `locked` before placing.
- `handleTap` ignores taps only while the image is locked.
- `handlePan` uses `cameraPlanarAxes()` + `metersPerPoint(for:)`; the pad calls
  `nudge(right:away:)`, both of which keep the node's height constant.
- The app's own hint card ("Point at your paper / Tap anywhere…") is the only
  coaching UI, and it is hidden when locked or placed.

## Verification

- Device build and simulator build both pass.
- Tap while placed moves the outline to the new point (device test pending).
- Tapping a previously placed image and pressing **Reset** returns it to the
  most recent placement, not the first one.
- No `ARCoachingOverlayView` remains in the project (`rg ARCoachingOverlayView`).
- Simulator `-demo-locked`: OCR confirms no placement card and no fit toast while
  locked (previously the "Move iPhone to Start" copy came from ARKit's coaching
  overlay, which is deleted).

## Open questions

- Should a long press pick the image up (preview follows finger before release)?
- How well does the desk-plane fallback behave on a wall or a standing desk?
