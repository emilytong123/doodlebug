# DoodleBug

**Augmented Reality to help you turn doodles into art.**

Start on the feature chooser: turn any picture into a paint-by-numbers worksheet,
or project a reference image onto paper and trace it in AR. Two builds of the
same idea:

| Build | Folder | What it is | Best for |
| --- | --- | --- | --- |
| **Web app** | `web/` | Zero-install PWA — camera + overlay in Safari | Trying it in 30 seconds |
| **iOS app** | `ios/` | SwiftUI + ARKit, true world tracking | Real tracing; the drawing stays on the paper when you move |

## Screenshots

The web build is shown below; the iOS build mirrors the same chooser, worksheet
pages, palette, help and fullscreen preview.

<table>
  <tr>
    <td align="center"><img src="docs/screenshots/01-chooser.png" alt="DoodleBug feature chooser" width="320"><br><b>Feature chooser</b></td>
    <td align="center"><img src="docs/screenshots/02-paint-map.png" alt="Paint by Numbers canvas map" width="320"><br><b>Canvas map</b></td>
    <td align="center"><img src="docs/screenshots/03-palette.png" alt="Detected paint palette" width="320"><br><b>Palette page</b></td>
  </tr>
  <tr>
    <td align="center"><img src="docs/screenshots/04-help.png" alt="Paint by Numbers help" width="320"><br><b>Control guide</b></td>
    <td align="center"><img src="docs/screenshots/05-fullscreen.png" alt="Fullscreen worksheet preview" width="320"><br><b>Fullscreen worksheet</b></td>
    <td align="center"><img src="docs/screenshots/06-ar-start.png" alt="AR projection start page" width="320"><br><b>AR start</b></td>
  </tr>
</table>

## What you get

- **Feature chooser** — a two-card home screen: Paint by Numbers and AR Image
  Projection. Each card has its own BUG-shaped summary and a purpose-built mark:
  a full square with two dots for Paint, and a square with one full sine-wave
  mouth stroke for AR.
- **Paint by Numbers** — upload a photo, enter your canvas size, detect the main
  hex/RGB colors, and get a numbered grid or freeform map with ruler ticks.
  Freeform starts from the same source line art as AR Outline, then fills smaller
  regions with colors and numbers. The arrows show the page they open
  (Palette ↔ Canvas map); the palette is hidden by default but always printed on
  the saved worksheet. View the sheet fullscreen,
  save the PNG, or hand the transparent overlay straight to AR.
- **Outline** — clean line art: dark source lines plus soft edges for pale shapes.
- **Grayscale** — the photo desaturated, with a Contrast slider for shading.
- **Color** — the untouched photo for colour reference.
- **Place, then fit** — tap the paper (or press **Place**) any time; drag, pinch
  and twist to fit, or use the circular arrow pad for 2 cm nudges that follow the
  screen directions.
- **Freeze** (top bar, snowflake) — the outline stays put in the room while you
  slide the paper underneath it. Placement gestures pause until you unfreeze.
- **Lock** (top bar) — the outline pins to the screen and the HUD tucks away, so
  nothing nudges it while you draw. The camera stays live behind it; tap
  **Unlock** to get the controls back.
- **Clear** — lifts the picture off the canvas but keeps it loaded, so tapping
  the paper or pressing **Place** puts the same one back. Use the back arrow to
  return home and choose a different picture.
- **Minimal controls** — a gold chevron minimises the panel, leaving one small
  button to bring it back; **?** opens a numbered walkthrough.
- Everything is processed on the device. Nothing is uploaded.

## How it works

### Paint by Numbers

1. On the chooser, tap **Paint by Numbers** and choose an image.
2. Enter your canvas width/height and unit. Square and rectangular canvases both
   work. The processor detects the dominant colors; adjust **Colors**, **Map
   style**, **Columns/Rows** (default 25 × 25; `0` means auto-detect) and
   **Smoothing** until the map reads well.
3. Preview the numbered map, open it fullscreen, or use the ← / → arrows to jump
   to the page named in the middle (Palette ↔ Canvas map). The palette shows hex,
   RGB and coverage. Save the worksheet PNG — it always
   includes the map, numbers and palette legend — or tap **Open overlay in AR** to
   project the transparent outline/number layer instead. The AR back arrow
   returns here with your image and settings intact.
4. **How to use Paint by Numbers** at the bottom explains every control,
   including **Light color fills**. Everything stays on the device; no image is
   uploaded.

### AR Image Projection

1. On the chooser, tap **AR Image Projection**, then choose a photo or take a
   new one.
2. Pick a mode: **Outline**, **Grayscale**, or **Color**.
3. Point the camera at the surface you'll draw on.
4. Tap the paper to place the outline, then drag / pinch / twist to fit it (the
   circular pad nudges it up/down/left/right, matching the screen). Use
   **Opacity** so your pencil still shows through.
5. Use **Freeze** to slide the paper under a still outline, then **Lock** to pin
   the outline to the screen for drawing.
6. Draw. Tap the paper again to re-place, press **Clear** to lift the picture off
   the canvas (the same picture can go straight back), or use the back arrow to
   choose a different feature.

A stand (or propped phone) plus even, overhead light gives the best result. On
iOS the outline is anchored in 3D, so it stays on the page even as you move your
head; the web version overlays in screen space, so keep the phone still.

## Quick start

Web, right now:

```sh
cd web
python3 -m http.server 8080
# open http://localhost:8080  (camera needs https or localhost)
```

The chooser opens first. Tap **Paint by Numbers**, choose an image, and the
worksheet is generated on-device.

iOS, in Xcode:

```sh
open ios/DoodleBug.xcodeproj
```

Set your signing team, pick your iPhone, Run. If you've never sideloaded an app
before, follow **[how-to-run-on-iphone.md](how-to-run-on-iphone.md)** — free Apple
ID, Developer Mode, trusting the app, the 7-day expiry, and what has to be redone
after each change.

### Iterating on the UI without the phone

The trace screen runs in the Simulator against a mock desk, so spacing, colour,
copy and the HUD can be changed without signing or a device:

```sh
cd ios && xcodegen generate     # only when files are added
xcodebuild -project DoodleBug.xcodeproj -scheme DoodleBug \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  -derivedDataPath /tmp/dd-build build
xcrun simctl launch booted com.emily.doodlebug -demo-placed
xcrun simctl launch booted com.emily.doodlebug -demo-paint
```

`-demo-paint` opens the Paint by Numbers editor with no image loaded. `-demo`
opens the trace screen with a sample image, `-demo-placed` also places it,
`-demo-frozen` shows the frozen state, `-demo-locked` shows drawing mode with its
Unlock capsule, `-demo-cleared` shows the cleared-canvas card, and
`-demo-spongebob` uses the bundled SpongeBob picture for tracing tests.
`-demo-empty` shows the no-image state.
`-help` / `-trace-help` open the help sheet from the AR start page / trace
screen, and `-probe-camera` logs the ARKit camera formats and zoom range. See
[plans/05-local-ui-iteration.md](plans/05-local-ui-iteration.md) and
[plans/06-paint-by-numbers.md](plans/06-paint-by-numbers.md).

## Repo layout

```
web/                    static web app (no build step)
  index.html            shell + chooser, AR setup and Paint by Numbers screens
  app.js                screen flow, camera, overlay processing, gestures
  paint.js              on-device palette extraction, map/legend/overlay rendering
  styles.css            UI
  manifest.webmanifest, sw.js, icons/
  tools/make-icons.mjs  regenerates web icons + the iOS app icon and brand mark
ios/
  project.yml           XcodeGen spec
  DoodleBug.xcodeproj
  DoodleBug/
    AppModel.swift              screen flow + async image regeneration
    ImageProcessing.swift       Core Image outline / grayscale pipelines
    PaintByNumbersProcessing.swift palette, grid map, worksheet + overlay render
    ARSceneController.swift     ARKit session, plane anchoring, gestures, torch
    ARViewContainer.swift       UIViewRepresentable bridge
    Views/                      Chooser, ARStart, PaintByNumbers, Trace, Root
    Support/                    theme, BugMark, buttons, HUD, help, camera picker
plans/                  design notes for each feature round (+ backlog)
```

## Design plans

Each feature round is documented before implementation in
[`plans/`](plans/README.md): placement UX, modes, the minimal HUD, the palette and
logo, local iteration, and a detailed backlog for folders/projects/resume sketch,
camera modes, and other future work.

## Troubleshooting

**Camera doesn't start in Safari.** Camera APIs need a secure context — use
`localhost` or an `https://` URL. Opening `index.html` from `file://` won't work.

**The web overlay drifts.** It's screen-space; prop the phone up and don't move it.
The iOS app anchors to the surface instead.

**iOS build: "Signing requires a development team".** Select the DoodleBug target →
Signing & Capabilities → pick your Apple ID team. A free account works (app expires
after 7 days, just re-run).

**iOS Simulator has no camera.** Correct — ARKit needs a real iPhone. The
Simulator shows a mock desk and the real HUD so the UI can still be iterated.

**Outlines are too busy / too sparse.** Drag **Detail** (lower = only the darkest
lines, higher = more shading). Outline combines the source's dark lines with a
soft edge pass, so pale shapes on white paper still get a contour. Blurry or
low-contrast source photos give broken lines.

**Paint by Numbers save does nothing.** On iOS, allow DoodleBug to add photos in
Settings → Photos. On web, allow downloads for the page and use Safari/Chrome;
the worksheet is a normal PNG download.

**The numbered map is too noisy.** Lower **Colors**, increase **Smoothing**, or
set **Columns/Rows** manually instead of auto-detection. Blocky/poster-like
images map best; organic artwork usually reads better in **Freeform**.
