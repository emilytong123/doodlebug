# 99 — Backlog

Ideas that are deliberately **not** in this round, with enough design detail that
they can be picked up later without re-deciding everything.

## Home folders, projects, and resume sketch

### Goal

The home screen should eventually behave like a sketchbook shelf rather than a
single "choose a photo" screen. The basic version does not need AR restoration:

- **Folders** such as "Kitchen table", "Life drawing", or "Gift cards", with a
  default "Unsorted" folder.
- **Projects** inside a folder: thumbnail, name, source photo, mode/detail/
  opacity/flip settings, and the last placement if it can be restored.
- A **Continue sketching** card at the top for the most recently opened project,
  even if it can only reopen approximately placed.
- Create / rename / move / delete folders and projects; deleting a project also
  deletes its source image, thumbnail, and any saved world map.
- The trace screen's back arrow should return to the folder/project list, not
  necessarily the root home screen, once that hierarchy exists.

A low-risk first phase can persist images and settings without attempting to
restore the AR world pose. Opening a project then drops into the normal Place
flow. This is useful immediately and avoids pretending the overlay is exactly
where it was before the app restarted.

### Why AR resume is hard today

There is no persistence layer at all. `AppModel` holds one `UIImage` and the
AR controller holds one node. A "snapshot" is not just the processed image:

1. The **source** photo (to re-render at a different detail).
2. The chosen **mode**, **detail**, **opacity**, and **flip** state.
3. The **world transform** of the overlay — ARKit world coordinates only mean
   something relative to the session that produced them.
4. The **ARWorldMap** for that session, or the image will not stay on the same
   patch of desk when the app restarts.
5. Ideally the detected **plane extent**, so Place/re-place has a sensible baseline.

Saving (1)–(3) alone gives a gallery that can only be reopened *roughly* placed,
which is worse than starting fresh. Reliable restoration needs an ARWorldMap and
a relocalisation flow ("move your phone around the desk to find your drawing").

### Proposed model

```swift
struct Project: Identifiable, Codable {
    let id: UUID
    var name: String
    var folderID: UUID?
    var createdAt: Date
    var updatedAt: Date
    var lastOpenedAt: Date?
    var mode: TraceMode
    var detail: Double
    var opacity: Double
    var flipped: Bool
    var placement: simd_float4x4?   // Codable wrapper over 16 floats
    var planeExtent: SIMD2<Float>?
    var sourceFile: String          // Projects/<id>/source.heic
    var worldMapFile: String?       // Projects/<id>/worldmap.arexperience
    var thumbnailFile: String       // Projects/<id>/thumb.jpg
}

struct ProjectFolder: Identifiable, Codable {
    let id: UUID
    var name: String
    var sortOrder: Int
}
```

Storage: `Application Support/Projects/<uuid>/` with a `project.json`. Write via
an actor or a serial `DispatchQueue`, atomic file writes, and clean up orphaned
folders on launch. No Core Data/SwiftData needed at this scale.

### UX

- Home gets a **Continue** card for the most recent project, plus a horizontally
  scrolling "Your doodles" rail (thumbnail + name).
- In the tracing HUD: `•••` is gone, so put **Save snapshot** in the home project
  menu, not the HUD. A long press on Place could offer "Save placement".
- Opening a project: load the image instantly, then attempt relocalisation in the
  background. If it fails within ~10 s, drop into the normal Place flow with a
  non-blocking note; never trap the user behind "Move iPhone to Start".
- Deleting a project also deletes its world map.

### Phasing

1. **Local gallery, no AR restore** — images + settings persist; opening always
   asks to place. Low risk, useful immediately.
2. **World map save/restore** — requires `ARWorldMap` capture, `ARSession.RunOptions`
   with `.resetTracking` + initial world map, and a relocalisation UI.
3. **iCloud sync** — only after (1) is stable; world maps are large and
   device-specific, so sync source + settings, not maps.

### Risks

- World maps are hundreds of KB to several MB and degrade with lighting changes.
- Relocalisation can fail on a cluttered or changing desk; the fallback must be
  first-class.
- Free-account builds expire weekly; users may lose interest between sessions
  anyway.

## Camera modes and zoom

### What ARKit exposes

A true 0.5× ultra-wide view is **not** exposed by ARKit world tracking. The world
tracking session runs on the wide-angle camera; `supportedVideoFormats` only lists
formats for that tracking camera. There is no supported "switch to ultra-wide"
option that keeps plane detection and world anchors working.

Two things are worth probing on the actual iPhone before designing UI:

1. Whether `ARWorldTrackingConfiguration.configurableCaptureDeviceForPrimaryCamera`
   is non-nil, and what `minAvailableVideoZoomFactor` /
   `maxAvailableVideoZoomFactor` it reports.
2. Whether setting a modest digital zoom (for example 2×) actually changes the
   framing without degrading tracking or autofocus.

The DEBUG `-probe-camera` flag logs both the supported video formats and the
configurable primary camera. It is log-only so it can run on-device without
changing the tracing experience.

### Probe result (iPhone 16 Plus, 2026-11-16)

- Every world-tracking format is `AVCaptureDeviceTypeBuiltInWideAngleCamera`;
  the phone offers 4K30/25/24, 1080p60/30 and 720p60/30. There is no ultra-wide
  format in the ARKit list.
- `configurableCaptureDeviceForPrimaryCamera` is non-nil and reports the
  wide-angle camera, `videoZoomFactor = 1.0`, with an available zoom range of
  `1.0...123.75`.
- **Conclusion:** a 2× digital zoom is technically available, but it is a crop of
  the wide-angle view, not a true 0.5× lens. The next step is a conservative
  `1× / 2×` control and a tracing/autofocus test; do not expose the full 123×
  range.

### Possible directions

- **Digital zoom first**: if the configurable device exists, expose a small
  `1× / 2×` control that sets `videoZoomFactor`. Be conservative; large zoom
  factors reduce light and can make tracking less stable.
- **Pinch-to-zoom camera**: reuse a two-finger gesture for camera zoom, but this
  conflicts with the placement pinch gesture. Only consider it in locked drawing
  mode, where placement gestures are off.
- **2D non-AR fallback**: if a true ultra-wide framing is essential, add a
  separate screen-space mode that uses `AVCaptureDevice` directly. It would lose
  world anchoring and plane detection, so it is a different product mode, not a
  camera toggle inside AR.
- **Resolution/frame-rate choice**: `supportedVideoFormats` also exposes image
  resolution and FPS. A lower-resolution high-FPS format may track better on
  older phones; a higher-resolution format may make the outline crisper.

## Smaller items

- **Auto page size**: use the detected plane's extent to size the outline to A4
  instead of a fixed 27 cm plane.
- **Perspective correction**: four-corner page detection so the outline is
  rectified to the paper rather than the camera.
- **Export**: flatten the current view to a PNG/PDF for a printable worksheet.
- **Pencil pressure pass**: optional light-blue construction lines for a second
  tracing pass.
- **Haptics while fitting**: subtle ticks at 0°, 90°, and at scale 1.0.
- **Web**: save overlay transform per image in `localStorage`; landscape layout.
- **Testing**: an XCUITest that opens `-demo-placed`, switches modes, and asserts
  the detail row disappears in Color.
