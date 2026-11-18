Status: done (2026-11-18)

# 06 — Paint by Numbers + feature chooser

## Problem

DoodleBug opened straight into the AR reference-image picker. There was no way
to enter from a feature menu, and no path from “I have a picture I want to paint”
to a canvas-sized numbered worksheet. The brand mark also needed distinct
feature marks: dots for Paint by Numbers and a single sine-like crossing stroke
for AR Projection, with no eyes on the AR tile.

## Decision

- Launch on a **ChooserView** with two cards:
  - **Paint by Numbers** — subtitle: “Turn any image into a paint by numbers
    template.”
  - **AR Image Projection** — subtitle: “Get an AR image overlay on your canvas.”
- Chooser tagline: “Augmented Reality to help you turn doodles into art.”
- AR start page subtitle: “AR Projection Page”.
- Both back buttons read “← Features” (iOS uses a chevron icon with the same
  accessibility label).
- Icon language:
  - App icon/brand mark mouth is one full sine period (0 → 2π): centre → crest
    → centre → trough → centre, matching the reference image. Its centre is
    halfway between the eyes and the bottom edge of the face square.
  - Paint mark = full square + two dots, no mouth.
  - AR mark = blue square + single sine-wave mouth stroke, no eyes.
- Paint by Numbers is a second on-device pipeline, not a mode inside the trace
  screen. It produces two PNGs:
  1. **Worksheet** — map, numbers and a palette legend, sized for the canvas.
  2. **AR overlay** — transparent outline/number/grid layer handed to ARKit.
- Defaults are 50 × 50 cells. `0` remains supported for auto-detection. There is
  no demo button; `-demo-paint` opens the editor with no image loaded.

## Implementation

- **iOS**
  - `AppModel.Screen` gained `.chooser` and `.paintByNumbers`; `RootView`
    switches across chooser, AR start, trace and paint screens.
  - `AppModel.PaintByNumbersSession` keeps the source image, options and result
    alive while AR is open. `beginFromPaint(with:)` makes `close()` return to
    `.paintByNumbers` with the edit intact.
  - New `ChooserView`, `BugMark` (`.paint` / `.ar` variants),
    `PaintByNumbersView`, `PaintByNumbersProcessing.swift` and a Photos save
    helper. `ARStartView` replaces its old pill back button with the shared
    glass chevron button.
  - `PaintByNumbersProcessing` downsamples to 320 px, extracts a Lab k-means
    palette (with near-white background exclusion), smooths region labels,
    detects ruler grid boundaries unless overridden, renders the worksheet and
    overlay at 150 DPI, and returns palette hex/RGB/coverage. The raw CG bitmap
    context is top-down, so rows are left in place; reversing them would mirror
    the image over the X axis. Freeform strokes are dilated to two pixels so pale
    outlines stay visible when scaled up. Generated freeform images are drawn
    with `UIImage.draw(in:)` inside the UIKit renderer; raw `CGContext.draw(_:in:)`
    mirrored them even though grid-only paths stayed upright.
  - Freeform uses a gradient-only Sobel detail pass instead of the AR Outline
    filter. The AR filter fills dark source regions with solid ink, which hid
    the colour fills and numbers. Source strokes stay thin and pale edges read
    as line art over the simplified palette regions.
  - The worksheet always includes the palette legend; the editor no longer has
    a legend toggle.
  - Number fields use `@FocusState` with one shared keyboard toolbar attached to
    the scroll view, so only a single gold top-right Done button appears no
    matter which of Width/Height/Columns/Rows is focused.
  - Freeform numbers use each region's contrasting text colour with a thin halo,
    and up to 600 connected regions get a number.
  - The editor has two pages — canvas map and palette — switched by left/right
    arrows, with the palette hidden by default. A fullscreen sheet previews the
    worksheet. `PaintHelpView` explains all controls, especially **Light color
    fills**.
- **Web**
  - `index.html` gained `#home`, `#paint`, the help modal, the fullscreen panel
    and page navigation; `app.js` remembers `state.returnScreen` so the AR
    close button returns to Paint by Numbers when it came from there.
  - `paint.js` mirrors the iOS algorithm with Canvas 2D: on-device palette
    extraction, grid detection, numbered map, legend and transparent overlay.
    It uses the same 50 × 50 defaults, two-page layout, help, fullscreen preview
    and two-pixel freeform outlines. Freeform also gets a gradient-only Sobel
    source detail pass layered lightly over the colour regions, with contrasting
    haloed numbers.
  - `sw.js` cache bumped to `doodlebug-v7` for the offline shell.
- **Icons**
  - `web/tools/make-icons.mjs` samples a full sine period for the mouth. The
    inline web brand SVG and generated iOS assets were regenerated.

## Verification

- `node web/tools/make-icons.mjs` regenerated all web and iOS brand assets; the
  mouth centre measures halfway between the eye centres and the frame bottom.
- iOS Simulator build succeeded:
  `xcodebuild -project ios/DoodleBug.xcodeproj -scheme DoodleBug -destination
  'platform=iOS Simulator,name=iPhone 17 Pro' -derivedDataPath /tmp/dd-build build`.
- OCR of Simulator screenshots confirmed the chooser tagline, both feature card
  BUG copy blocks, the Paint by Numbers subtitle and the page nav labels.
- `node --check web/app.js`, `web/paint.js` and `web/tools/make-icons.mjs` passed.
- Headless Chrome smoke test over `python3 -m http.server 8081` confirmed:
  chooser tagline and both blue feature icons, 50 × 50 defaults, no legend
  toggle, palette hidden by default and reachable with arrows, help describing
  every control, fullscreen preview, AR trace visible, and back returning to
  Paint by Numbers. No runtime exceptions.
- Headless Chrome freeform smoke: a red-over-white test image stayed upright,
  produced gradient detail, showed no Demo UI and raised no exceptions. With
  Spongebob, mean worksheet luminance was 228/255 and the dark fraction was
  0.001, so dark source areas no longer dominate.
- Canvas text instrumentation confirmed 116 haloed freeform numbers were drawn
  with region-contrast colours.
- Web README screenshots were recaptured at 590 × 490 CSS px / 4× so the moved
  mouth and 50 × 50 default appear in the gallery.
- Canvas check: `12 × 12 in` produced `1800 × 1800 px`, `12 × 16 in` produced
  `1800 × 2400 px` without stretching.

## Open questions

- On-device photo-picker → save → AR handoff still needs a real iPhone check
  with Photos and camera permissions granted.
- Grid auto-detection is tuned for blocky/poster-like images. Freeform mode is
  the fallback for organic artwork; user overrides remain available.
