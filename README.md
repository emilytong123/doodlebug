# DoodleBug

**An AR tracing app that brings a plan-then-act workflow to drawing and painting.**

I use a plan-then-act approach on technical projects: understand the problem,
write down a plan, do the work, then check the result. I wanted to apply the same
process to art, where getting the proportions and placement right before paint
goes down makes the rest much easier.

DoodleBug is the tool I built for that. Point your phone at paper, pick a
reference image, and the app projects an outline onto the surface. In the iOS app
the outline is anchored to the paper, so it stays in place when you move the
phone. Trace the lines, then paint or color them in. The web build keeps the
outline fixed on screen, so prop the phone up.

It can also turn a photo into a paint-by-numbers worksheet: the app picks out the
main colors and numbers every region, so you know which paint goes where. That
feature works, but it's still wonky.

> **This project is 100% vibe coded.** I built it with
> [OpenCode](https://opencode.ai) by describing what I wanted in plain English,
> testing on a real iPhone and in Safari, and iterating. The
> [`plans/`](plans/README.md) folder documents each feature before the code
> changed.

Want to see it working before reading the details? Jump to
[what I made with DoodleBug](#made-with-doodlebug).

## How it works

DoodleBug's main feature is **AR Image Projection** — that's what I use for real
drawings. I'm also building **Paint by Numbers**, which is a work in progress. The
app opens on a chooser with one card for each feature:

<p align="center">
  <img src="docs/screenshots/01-homescreen.png" alt="DoodleBug homescreen with the AR Image Projection and Paint by Numbers cards" width="320">
</p>

From there the two paths diverge:

```mermaid
flowchart TD
    A[Feature chooser] --> B[AR Image Projection]
    A --> C[Paint by Numbers]
    B --> D[Choose or take a photo]
    D --> E[Outline · Grayscale · Color]
    E --> F[Place and fit on paper]
    F --> G[Freeze, lock, and trace]
    C --> H[Upload a photo]
    H --> I[Canvas size and colors]
    I --> J[Numbered map and palette]
    J --> K[Save worksheet or project in AR]
```

### 1. AR Image Projection

This is the path I use for real drawings. You pick a photo or take a new one,
choose how much detail you want, then place the outline on the paper.

<p align="center">
  <img src="docs/screenshots/ar-start.png" alt="AR Image Projection start screen" width="320">
</p>

**1a. Three modes.** **Outline** keeps the dark source lines and adds a soft edge
pass so pale shapes still get a contour. **Grayscale** drops the color and gives
you a **Contrast** slider for shading. **Color** is the untouched photo for
reference.

**1b. Place, then fit.** Tap the paper or press **Place** any time. Drag, pinch,
and twist to fit the outline, or use the circular arrow pad for 2 cm nudges that
follow the screen directions. **Opacity** lets your pencil show through.

**1c. Freeze.** The snowflake button leaves the outline fixed in the room while
you slide the paper underneath it. Placement gestures pause until you unfreeze.

**1d. Lock.** The lock pins the outline to the screen and hides the HUD so
nothing moves while you draw. The camera stays live behind it; tap **Unlock** to
get the controls back.

**1e. Clear and reset.** **Clear** lifts the picture off the canvas but keeps it
loaded, so tapping the paper or pressing **Place** puts the same one back. The
back arrow returns to the chooser to pick a different picture.

**1f. Small controls.** A gold chevron minimizes the panel to one small button;
**?** opens a numbered walkthrough. Everything is processed on the device.

On iOS the outline is anchored in 3D, so it stays on the page as you move your
head. The web build keeps it fixed in screen space, so keep the phone still.

### 2. Paint by Numbers

This is the feature that is still wonky. It turns a photo into a numbered map and
a palette so you can paint each region with a known color. It works best on
blocky, poster-like images; organic artwork and fine detail still need work.

The start screen is where you choose a photo and enter the canvas size:

<p align="center">
  <img src="docs/screenshots/paint-start.png" alt="Paint by Numbers start screen with canvas size and photo controls" width="320">
</p>

Here's a real run with a photo of my Baby Yoda Lego. I uploaded it, set a
hypothetical canvas size, picked a rectangle count, and limited the palette to the
colors I had:

<table>
  <tr>
    <td align="center"><img src="docs/screenshots/paint-baby-yoda-source.jpg" alt="Photo of a Baby Yoda Lego figure" width="300"><br><b>Source photo</b><br><sub>The Baby Yoda Lego I started with</sub></td>
    <td align="center"><img src="docs/screenshots/paint-baby-yoda-template.png" alt="Generated Baby Yoda paint-by-numbers template in grid mode" width="300"><br><b>Generated template</b><br><sub>Numbered grid, sized to my canvas</sub></td>
  </tr>
</table>

Changing the canvas, grid, or color settings re-renders the template:

<p align="center">
  <img src="docs/screenshots/paint-grid-settings.png" alt="Paint by Numbers grid settings panel" width="320">
</p>

**2a. Canvas size and colors.** Enter the canvas width, height, and unit. The
processor detects the dominant colors; adjust **Colors**, **Map style**,
**Columns/Rows** (default 50 × 50, or `0` for auto), and **Smoothing** until the
map reads well.

**2b. Numbered map.** Right now I'm only using grid mode. Every region stays
inside a rectangle, so the whole template can be mapped with a ruler. Each region
carries the number of the color to paint inside it.

**2c. Palette.** Use the ← / → arrows to switch between the map and the palette.
Each swatch shows its hex value, RGB value, coverage, and the number it belongs
to. That makes it possible to pick markers or paints before starting:

<p align="center">
  <img src="docs/screenshots/paint-palette.png" alt="Paint by Numbers palette with hex codes and coverage" width="320">
</p>

**2d. Print it or project it.** Save the PNG to print the template, or tap **Open
overlay in AR** to project the same numbered map onto your canvas. That's the
handoff between the two features: Paint by Numbers makes the plan, and AR Image
Projection puts it on the paper.

**2e. Still wonky.** The rectangular grid is the main limitation. It assumes the
drawing fits a box and leans on clean lines measured with a ruler. Real objects
and real drawings don't always cooperate.

### What's next: freeform shapes

The next biggest step is moving from the rectangular space — clean lines, grid
cells, ruler measurements — into freeform shapes. That applies to both sides of
the project:

- **DoodleBug:** maps and overlays that follow the actual contour of an object,
  not a box around it.
- **My drawing:** getting better at curves, organic edges, and shapes that are
  not rectangles.

That's the next problem to solve.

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

```text
DoodleBug/
├── web/                          static web app, no build step
│   ├── index.html                chooser, AR setup, Paint by Numbers screens
│   ├── app.js                    screen flow, camera, overlay, gestures
│   ├── paint.js                  palette extraction, map/worksheet rendering
│   ├── styles.css                UI
│   └── tools/make-icons.mjs      regenerates web + iOS icons and brand mark
├── ios/                          native SwiftUI + ARKit app
│   ├── project.yml               XcodeGen spec
│   └── DoodleBug/
│       ├── AppModel.swift        screen flow + image regeneration
│       ├── ImageProcessing.swift outline / grayscale
│       ├── PaintByNumbersProcessing.swift  palette + map
│       ├── ARSceneController.swift         ARKit + gestures
│       ├── Views/                chooser, AR, paint, trace screens
│       └── Support/              theme, marks, buttons, HUD, help
├── docs/screenshots/             images used in this README
├── real-world-use/               photos of finished drawings made with DoodleBug
└── plans/                        design notes written before each feature round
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

## Made with DoodleBug

Both pieces below were planned and placed with DoodleBug, then painted by hand.

### Minecraft sign

<table>
  <tr>
    <td align="center"><img src="real-world-use/minecraft-sign/minecraft-sign-reference.jpg" alt="Minecraft sign reference screenshot" width="300"><br><b>1. Reference</b><br><sub>The sign as it looks in Minecraft</sub></td>
    <td align="center"><img src="real-world-use/minecraft-sign/minecraft-sign-ar-overlay.jpg" alt="DoodleBug projecting the sign lettering onto a painted canvas" width="300"><br><b>2. DoodleBug overlay</b><br><sub>Lettering projected on the painted wood panel</sub></td>
    <td align="center"><img src="real-world-use/minecraft-sign/minecraft-sign-finished.jpg" alt="Finished hand-painted Minecraft sign" width="300"><br><b>3. Finished sign</b><br><sub>Traced, then painted by hand</sub></td>
  </tr>
</table>

I started with a screenshot of the sign in Minecraft. I painted the wood-panel
background on a real canvas, then used DoodleBug to project the lettering on top.
In the app I could resize and rotate the text and tweak **Detail** until the
edges were easy to follow. I lined it up with a ruler, traced the letters, and
filled them in.

### Duck optical illusion

<table>
  <tr>
    <td align="center"><img src="real-world-use/duck-drawing/duck-ar-outline.jpeg" alt="DoodleBug projecting a duck outline onto a blank canvas" width="400"><br><b>1. DoodleBug outline</b><br><sub>A stock duck photo, reduced to an outline on the canvas</sub></td>
    <td align="center"><img src="real-world-use/duck-drawing/duck-finished.jpeg" alt="Finished hand-painted duck optical illusion" width="400"><br><b>2. Finished drawing</b><br><sub>An optical illusion that works from the right angle</sub></td>
  </tr>
</table>

For the duck, I started with a stock photo. DoodleBug reduced it to a clean
outline, which I projected onto the canvas so I could check the placement before
committing to paint. Then I traced, painted, and shaded it. Up close it reads as
a duck; from the right angle, the illusion works.

Both pieces came from the same preparation: study the reference, line it up with
a ruler and DoodleBug, commit to the lines, then paint. That preparation is what
makes the finished pieces hold together.

## License

DoodleBug is [MIT licensed](LICENSE). The copyright notice is:

> Copyright (c) 2026 Emily Tong

You can use, change, and share the code as long as that notice stays with it.

Minecraft is a trademark of Mojang Studios. SpongeBob SquarePants is a trademark
of Nickelodeon and Paramount. DoodleBug is a personal project and is not
affiliated with or endorsed by Mojang, Microsoft, Nickelodeon, or Paramount.
