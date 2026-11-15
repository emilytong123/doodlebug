# DoodleBug for the web

A dependency-free static web app: live camera feed from Safari with your picture's
outline drawn on top in screen space. No build step, no server code, no accounts.

## Run it

```sh
cd web
python3 -m http.server 8080
```

Open <http://localhost:8080>. The camera needs a **secure context**, so `localhost`
works but `file://` and plain-`http` LAN addresses won't.

## Use it on your iPhone

Safari only grants camera access over `https://`. Easiest routes:

1. **Netlify Drop** — go to <https://app.netlify.com/drop> and drag the whole
   `web/` folder in. You get an HTTPS URL immediately.
2. **Cloudflare Pages** — create a project, upload `web/` as a direct upload.
3. **GitHub Pages** — push `web/` to a repo, enable Pages. Note Pages serves from a
   subpath; all asset URLs in this app are relative (`./`), so that works.
4. **Tunnel** — `npx http-server web -p 8080` plus an HTTPS tunnel such as
   `cloudflared tunnel --url http://localhost:8080`.

Then on the iPhone: open the URL in Safari → allow camera → pick a photo.

Add to Home Screen (Share → Add to Home Screen) to launch it full-screen without
browser chrome. The app is a PWA with a service worker, so it will open offline
after the first load — though it still needs the camera, obviously.

## Controls

| Control | What it does |
| --- | --- |
| **Outline / Grayscale / Color** | Edge lines, a desaturated photo, or the original |
| Opacity | Fade the overlay so you can see your pencil underneath |
| Detail / Contrast | Outline: lower = bolder/simpler lines. Grayscale: photo contrast. Hidden in Color |
| Reset | Restore position, scale and rotation |
| Flip | Mirror horizontally |
| Lock | Freeze the overlay so drags go to the page, not the image |
| Gold chevron (panel top-left) | Minimise the controls; one chevron remains to bring them back |
| Flashlight | Only appears if the camera track advertises torch support (usually Android/Chrome, not iOS Safari) |

Gestures directly on the overlay: one finger drags, two fingers pinch to scale and
twist to rotate. While **Lock** is on, all of them are ignored.

## How the outline is made

All in `app.js`, using a 2D canvas at up to 1400 px on the long side:

1. Draw the selected image into a working canvas.
2. Convert to grayscale.
3. Sobel gradient magnitude → edges.
4. Threshold by the detail slider to get a binary line mask.
5. Colour the mask with the ink colour and store it as a transparent PNG canvas.

Grayscale mode skips Sobel: it converts to luminance and applies a contrast curve
around mid-grey. Color mode reuses the source canvas and hides the second slider.
Results are cached by `mode + detail`, and slider changes are debounced while you
drag.

Overlay rendering copies the processed canvas each frame with the current opacity
and transform, so panning/dragging is cheap.

## Deploying updates

It's static — copy `web/` anywhere that serves files. Bump the cache name in
`sw.js` (`CACHE = 'doodlebug-v1'`) when you change assets, otherwise the service
worker will keep serving the old version. The current cache is `doodlebug-v2`.

## Icons

`tools/make-icons.mjs` regenerates every icon with a hand-rolled PNG encoder (no
dependencies), and is the single source for the web icons, the iOS app icon and
the in-app brand mark:

```sh
node web/tools/make-icons.mjs
```

It writes `icons/icon-180/192/512/1024.png` plus `icon-maskable-512.png`, then
copies the 1024 to `ios/DoodleBug/Assets.xcassets/AppIcon.appiconset/` and
`BrandMark.imageset/`. The 180 px, 1024 px and maskable icons are opaque RGB,
which iOS requires for the home screen. The mark is a two-eyed face above the
wave, in gold on royal blue.

## Files

```
index.html            markup + setup screen
styles.css            dark UI, safe-area aware
app.js                camera, Sobel processing, overlay, gestures, wake lock
manifest.webmanifest  PWA metadata
sw.js                 offline cache
icons/                generated PNGs
tools/make-icons.mjs  icon generator
```

## Browser support

Written for iOS Safari 16+ (the target), and works in desktop Chrome/Safari and
Android Chrome. Uses `getUserMedia`, `requestAnimationFrame`, Canvas 2D, Pointer
Events, `navigator.wakeLock` (optional) and a service worker (optional).
