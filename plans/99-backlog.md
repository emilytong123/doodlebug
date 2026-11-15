# 99 — Backlog

Ideas that are deliberately **not** in this round, with enough design detail that
they can be picked up later without re-deciding everything.

## Snapshots and multiple projects

### Why it is hard today

There is no persistence layer at all. `AppModel` holds one `UIImage` and the
AR controller holds one node. A "snapshot" is not just the processed image:

1. The **source** photo (to re-render at a different detail).
2. The chosen **mode**, **detail**, **opacity**, and **flip** state.
3. The **world transform** of the overlay — ARKit world coordinates only mean
   something relative to the session that produced them.
4. The **ARWorldMap** for that session, or the image will not stay on the same
   patch of desk when the app restarts.
5. Ideally the detected **plane extent**, so Reset has a sensible baseline.

Saving (1)–(3) alone gives a gallery that can only be reopened *roughly* placed,
which is worse than starting fresh. Reliable restoration needs an ARWorldMap and
a relocalisation flow ("move your phone around the desk to find your drawing").

### Proposed model

```swift
struct Project: Identifiable, Codable {
    let id: UUID
    var name: String
    var createdAt: Date
    var updatedAt: Date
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
