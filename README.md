# DoodleBug

**Augmented Reality to help you turn doodles into art.**

Pick a reference photo, point your camera at paper, and trace the outline that
floats on top of it. Two builds of the same idea:

| Build | Folder | What it is | Best for |
| --- | --- | --- | --- |
| **Web app** | `web/` | Zero-install PWA — camera + overlay in Safari | Trying it in 30 seconds |
| **iOS app** | `ios/` | SwiftUI + ARKit, true world tracking | Real tracing; the drawing stays on the paper when you move |

## What you get

- **Outline** — clean edge lines, the default tracing mode.
- **Grayscale** — the photo desaturated, with a Contrast slider for shading.
- **Color** — the untouched photo for colour reference.
- **Place, then fit** — tap the paper (or press **Place**) any time; drag, pinch
  and twist to fit, or use the circular arrow pad for 2 cm nudges; **Reset**
  restores the fit of the current placement.
- **Lock** (top bar) — the image stays in the room while you slide a sheet of
  paper underneath it. Placement hints disappear while locked.
- **Minimal controls** — a gold chevron minimises the panel, leaving one small
  button to bring it back; **?** opens help.
- Everything is processed on the device. Nothing is uploaded.

## How it works

1. Choose a photo or take a new one.
2. Pick a mode: **Outline**, **Grayscale**, or **Color**.
3. Point the camera at the surface you'll draw on.
4. Tap the paper to place the outline, then drag / pinch / twist to fit it (the
   circular pad nudges it up/down/left/right). Use **Opacity** so your pencil
   still shows through; use **Lock** in the top bar before drawing.
5. Draw. Tap the paper again to re-place, or **Reset** to undo a fit.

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
```

`-demo` opens the trace screen with a sample image, `-demo-placed` also places it,
`-demo-locked` shows the locked state, and `-help` opens the help sheet. See
[plans/05-local-ui-iteration.md](plans/05-local-ui-iteration.md).

## Repo layout

```
web/                    static web app (no build step)
  index.html            shell + setup screen
  app.js                camera, Sobel/grayscale processing, overlay, gestures
  styles.css            UI
  manifest.webmanifest, sw.js, icons/
  tools/make-icons.mjs  regenerates web icons + the iOS app icon and brand mark
ios/
  project.yml           XcodeGen spec
  DoodleBug.xcodeproj
  DoodleBug/
    AppModel.swift        screen flow + async image regeneration
    ImageProcessing.swift Core Image outline / grayscale pipelines
    ARSceneController.swift ARKit session, plane anchoring, gestures, torch
    ARViewContainer.swift UIViewRepresentable bridge
    Views/                Home, Trace, Root, mock simulator scene
    Support/              theme, buttons, HUD, help sheet, camera picker
plans/                  design notes for each feature round (+ backlog)
```

## Design plans

Each feature round is documented before implementation in
[`plans/`](plans/README.md): placement UX, modes, the minimal HUD, the palette and
logo, local iteration, and a detailed backlog for snapshots/multiple projects.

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

**Outlines are too busy / too sparse.** Drag **Detail** (lower = bolder, simpler
lines). In Grayscale the same slider is **Contrast**. Blurry or low-contrast
source photos give poor edges.
