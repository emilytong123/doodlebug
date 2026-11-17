# 05 — Local UI iteration

Status: done (2026-11-13)

## Problem

Every UI tweak previously meant a device build, an iPhone on the desk, a Xcode
Run, and a trust prompt — a slow loop that also needs the phone to stay
connected. Most changes (spacing, colour, copy, mode names) don't need ARKit at
all.

## Decision

Make the Simulator a first-class design surface:

- When `ARWorldTrackingConfiguration.isSupported` is false, the trace screen
  renders a **mock desk**: a paper sheet drawn in SwiftUI, the real processed
  overlay image, and the real HUD. Drag, pinch, twist, Place, Flip, Clear, Freeze
  and Lock all work against local state, so the interaction can be judged.
- Add DEBUG launch arguments:
  - `-demo` — skip the photo picker and open the trace screen with a generated
    still-life reference.
  - `-demo-placed` — same, with the overlay already placed.
  - `-demo-frozen` — same, placed and frozen; use it to check that gestures pause.
  - `-demo-locked` — same, placed and locked; the HUD disappears and only Unlock
    remains.
  - `-demo-cleared` — same, with the picture cleared from the canvas but still
    loaded, so the "Reference cleared" card is visible.
  - `-demo-spongebob` — use the bundled SpongeBob demo image instead.
  - `-demo-empty` — trace screen with no image; shows the empty card.
  - `-probe-camera` — DEBUG-only device diagnostic for ARKit camera formats and
    zoom.
  - `-help` — open the How-to-use sheet from the home screen.
  - `-trace-help` — open the How-to-use sheet over the trace screen (combine with
    `-demo-placed`).
- Keep the real-device path untouched: the mock is compiled but never used when
  AR is available.

## Implementation

- `Views/MockSceneView.swift`: Canvas/desk + paper + overlay with
  `DragGesture` / `MagnificationGesture` / `RotationGesture`; commits to bindings
  in `onEnded` so it behaves like the AR controller.
- `TraceView` branches on `usesAR` and routes Place/Flip/Clear to either
  `AppModel`/`ARSceneController` or the mock bindings.
- `Support/DemoImage.swift` draws the sample reference (mug, saucer, leaf, steam)
  with Core Graphics. `-demo-spongebob` loads the `SpongebobDemo` asset instead,
  which was converted from the user's `spongebob.webp` test picture.
- Launch arguments are only honoured in `#if DEBUG`.

## Commands

```sh
# Build + install + launch the mock trace screen
cd ios && xcodegen generate            # only when files are added
xcodebuild -project DoodleBug.xcodeproj -scheme DoodleBug \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  -derivedDataPath /tmp/dd-build build
xcrun simctl install booted \
  /tmp/dd-build/Build/Products/Debug-iphonesimulator/DoodleBug.app
xcrun simctl launch booted com.emily.doodlebug -demo-placed
```

If the screen is already installed, only the build + install + launch steps are
needed; `xcodegen` is not (XcodeGen only matters when files are added/removed).

### Screenshot checks without a human eye

`xcrun simctl io booted screenshot /tmp/shot.png` plus a Vision OCR pass is
enough to confirm copy, wrapping, and vertical rhythm. A bounding-box dump makes
clipping obvious even when the screenshot can't be viewed directly (see the
throwaway `ocrbox.swift` pattern: `VNRecognizeTextRequest` + normalized boxes ×
image size). Wait ~3 s after launch before the first capture.

## Verification

- Simulator shows Home, Help, unplaced HUD, and placed HUD with the demo image.
- `-demo-placed` screenshot: mode picker centred, Freeze and Lock next to each
  other in the top bar, hint toast at the top.
- `-demo-spongebob -demo-frozen` screenshot: snowflake active, nudge pad disabled.
- `-demo-spongebob -demo-locked` screenshot: no HUD or scrim, only the Unlock
  capsule over the live/mock scene.
- `-demo-spongebob -demo-cleared` screenshot: control panel stays available and
  the placement card says "Reference cleared".
- `-demo-empty` screenshot: "No reference image" card with Choose photo and
  Camera, no mode picker/pad/sliders.
- `-trace-help` screenshot: ten numbered steps in the scrollable large sheet.
- Device build still passes with `CODE_SIGNING_ALLOWED=NO`.

## Open questions

- Should the mock scene be a SwiftUI `#Preview` too, with a fixed demo image?
- A tiny `make sim` target would remove the two long commands above.
