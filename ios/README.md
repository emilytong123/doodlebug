# DoodleBug for iOS

Native SwiftUI + ARKit tracing app. The reference image is anchored to a real
horizontal surface, so it stays on the paper while you move.

- Bundle ID `com.emily.doodlebug`, iPhone-only, portrait, iOS 16.0+
- No third-party dependencies
- Requires a physical iPhone for AR; the Simulator renders a mock desk + the real HUD for UI work

## Run it on your iPhone

1. Open the project:

   ```sh
   open ios/DoodleBug.xcodeproj
   ```

2. Select the **DoodleBug** target → **Signing & Capabilities**:
   - Tick **Automatically manage signing**
   - Choose your **Team** (your Apple ID — add it under Xcode → Settings →
     Accounts if it isn't there)
   - If the bundle ID collides with something you already registered, change
     `com.emily.doodlebug` to something unique, e.g. `com.yourname.doodlebug`

3. Plug in the iPhone, unlock it, and trust the computer when asked.
4. Pick the iPhone as the run destination and press **Run** (⌘R).
5. First launch on the device: **Settings → General → VPN & Device Management →
   Developer App → Trust**. Then open the app again.

With a free Apple ID the build expires after 7 days — plug back in and Run again
to renew. A paid developer account gives 1-year profiles.

### Command line build

Once the Xcode license is accepted (`sudo xcodebuild -license accept`):

```sh
# Device build, no signing (compile check)
xcodebuild -project ios/DoodleBug.xcodeproj -scheme DoodleBug \
  -sdk iphoneos -destination 'generic/platform=iOS' \
  build CODE_SIGNING_ALLOWED=NO

# Simulator build (UI only — no AR)
xcodebuild -project ios/DoodleBug.xcodeproj -scheme DoodleBug \
  -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' \
  build CODE_SIGNING_ALLOWED=NO
```

## Simulator UI iteration

Building for the Simulator needs no signing, no iPhone, and no Developer Mode. The
tracing screen swaps ARKit for a mock desk (paper drawn in SwiftUI, the real
processed overlay, the real HUD), so layout and interaction can be judged there.

Launch arguments (DEBUG builds only):

| Argument | Effect |
| --- | --- |
| `-demo` | Skip the photo picker; open the trace screen with a generated reference |
| `-demo-placed` | Same, with the overlay already placed |
| `-demo-locked` | Same, placed and locked (checks that hints disappear) |
| `-help` | Open the How-to-use sheet from Home |

```sh
xcodebuild -project ios/DoodleBug.xcodeproj -scheme DoodleBug \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  -derivedDataPath /tmp/dd-build build
xcrun simctl install booted \
  /tmp/dd-build/Build/Products/Debug-iphonesimulator/DoodleBug.app
xcrun simctl launch booted com.emily.doodlebug -demo-placed
```

Or open the project in Xcode and press ⌘R with a Simulator selected.

## Project generation

The Xcode project is generated from `project.yml` with
[XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`).
Swift files are picked up automatically from `DoodleBug/`, so after adding a file:

```sh
cd ios && xcodegen generate
```

`Info.plist` lives at `DoodleBug/Info.plist` and is generated from the `info:`
block in `project.yml` — edit the YAML, not the plist, then regenerate.

## How the tracing works

- `ARWorldTrackingConfiguration` with horizontal plane detection.
- Tapping places/re-places at the tap point by raycasting estimated planes. If
  no plane is hit (or the tap misses), a gaze fallback intersects the camera's
  forward ray with an assumed desk ~30 cm below the camera, clamped to 0.3–1.0 m.
- **Place** is always available and places at screen centre; **Reset** restores
  the fit (position/scale/rotation) of the current placement, not the first one.
- There is no `ARCoachingOverlayView`; the app shows its own "Point at your paper"
  card and removes it once the image is placed.
- The node hierarchy is `container` (position / yaw / uniform scale) → `flipNode`
  (mirror) → `planeNode` (the `SCNPlane` with the image material).
- Pan converts the screen-space drag into movement along the surface using the
  camera's projected right/forward axes — no raycast required, so it works even
  before a plane is detected. The circular pad in the sheet applies the same
  movement in fixed 2 cm steps.
- Lock lives in the top bar. While locked, the placement card and the "drag to
  fit" toast are suppressed, and the pad is dimmed; no ARKit coaching UI exists
  in the app at all.
- Material is `.constant` with alpha blending, `writesToDepthBuffer = false`, so
  the drawing floats above the paper instead of z-fighting with it.
- Plane starts at 27 cm on its long side (~A4 width); pinch to fit your page.
- `simd_scale` is clamped to 0.15…6.

### Pipeline (`ImageProcessing.swift`)

**Outline**: upright/normalise → limit to 1800 px → blur 1.1 → mono → `CIEdges` →
invert if the average is bright (polarity can flip per image) → contrast/threshold
→ anti-aliased mask (0.85 px blur, 1.7 contrast) → `CIBlendWithMask` dark ink over
transparent.

**Grayscale**: `CIPhotoEffectMono` → `CIColorControls` with contrast 0.85–1.80
(the slider becomes **Contrast**) and saturation 0. The reference stays a photo,
just without colour.

**Color**: the prepared source, untouched; the detail slider is hidden.

Rendering runs on a detached task; mode changes are immediate and slider changes
are debounced 150 ms, with stale results discarded.

## Permissions

`NSCameraUsageDescription`, `NSPhotoLibraryUsageDescription`,
`NSPhotoLibraryAddUsageDescription` are set in `project.yml`. ARKit is not used
until the tracing screen, but camera permission is requested up front so the
transition into AR is instant.

## Known limitations

- ARKit needs an A9+ device and good light; flat white paper with little texture
  can take a few seconds to detect.
- The overlay is a flat plane, so it won't follow a curved surface.
- The reference is a fixed 27 cm plane until you pinch — it doesn't auto-scale to
  the detected page.
- A locked image stays in the room; it does not follow the paper if the paper
  moves. Unlock to re-fit.
- Snapshot / multi-project persistence is not built yet — see
  [`../plans/99-backlog.md`](../plans/99-backlog.md).
