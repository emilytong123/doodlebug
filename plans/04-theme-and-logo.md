# 04 — Theme and logo

Status: done (2026-11-13)

## Problem

The original amber-on-near-black palette read as generic "tool app", and the logo
was a single dot above a wave — recognisable, but not memorable. The in-app mark
and the generated app icons could also drift apart.

## Decision

Palette (all defined once in `Support/Theme.swift` and as CSS variables in
`web/styles.css`):

| Token | Hex | Use |
| --- | --- | --- |
| Royal blue | `#012d73` | Primary fills: Choose a photo, selected mode, brand surfaces |
| Lifted blue | `#2d5aa0` | Thin rims/borders on blue fills (the base blue is dark) |
| Salmon | `#e36f6d` | Interactive accents: selected action, sliders, step initials, active Freeze/Lock icons |
| Gold | `#f5b64e` | Third accent only: minimise/reveal chevrons, torch, small highlights |
| Background | `#0b0e14` | Near-black with a navy cast |
| Muted text | white 56% | Captions and secondary copy |

Rules:

- White text on royal blue; never salmon text on blue.
- Salmon is the "you can touch this" colour, gold is a landmark, blue is a surface.
- The home background is a blue radial from the top with a faint salmon glow
  bottom-right, so the palette appears without extra artwork.

Logo:

- The wave is the smile; **two dots above it are eyes**. Together they read as a
  face inside the rounded box.
- One generator (`web/tools/make-icons.mjs`) draws the mark and writes the web
  icons **and** the iOS `AppIcon-1024.png` + `BrandMark.imageset`, so the logo
  cannot drift between platforms.
- The in-app header uses the generated `BrandMark` image clipped to a 21 pt
  rounded square, which keeps the exact same geometry as the home-screen icon.

## Implementation

- `Theme.swift` exposes `blue`, `blueLift`, `salmon`, `gold`, `background`,
  `stroke`, `muted`; the old `amber` tokens are deleted.
- `AccentColor.colorset` is `#012D73`.
- `web/manifest.webmanifest` and the `<meta name="theme-color">` use `#0b0e14`.
- Generator: gradient `#08285d → #01112e`, gold artwork, two eyes at
  `x = 0.5 ± 0.155`, `y = 0.385`, radius `0.029` (fractions of the icon size).

## Verification

- `node web/tools/make-icons.mjs` regenerates 180/192/512/1024 + maskable icons,
  copies the 1024 to iOS, and the build picks up the new `BrandMark`.
- Contrast: white on `#012d73` is ~12:1; muted text on `#0b0e14` is ~6:1.
- Screenshots of Home show the two-eyed mark, blue backdrop, and salmon initials.

## Open questions

- Do the eyes need to be slightly larger at 40 pt (notification-size) rendering?
- A monochrome/tinted icon variant for iOS 18 home-screen tinting.
