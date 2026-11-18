# How to get DoodleBug onto your iPhone

You don't need a paid Apple developer account, an App Store listing, or any
special hardware. Xcode can install the app straight onto your own phone with a
free Apple ID. The app then stays until you delete it — but a free-account build
expires after **7 days**, after which you plug the phone back in and press Run
again (10 seconds of work).

> Short on time? Skip to the [five-minute version](#the-five-minute-version).
> If you don't have a Mac, use the [web version](#no-mac-use-the-web-version) instead.

---

## What you need

| Thing | Notes |
| --- | --- |
| A Mac | With Xcode installed (you already have it) |
| An iPhone | Running **iOS 16 or newer**; a Lightning or USB-C cable |
| An Apple ID | The ordinary free one you use for iCloud is fine |
| ~10 minutes | Mostly waiting for Xcode the first time |

You do **not** need: a developer program membership, a provisioning profile you
create by hand, an Apple Developer account, TestFlight, or a jailbreak.

---

## The five-minute version

1. Open the project:
   ```sh
   open ~/workplace/ar-drawing/ios/DoodleBug.xcodeproj
   ```
2. In Xcode's left sidebar click **DoodleBug** (the blue project icon at the
   very top) → select the **DoodleBug** target → open the
   **Signing & Capabilities** tab → tick **Automatically manage signing** →
   choose your name in the **Team** dropdown. No team listed? **Add an Account…**
   and sign in with your Apple ID.
3. Plug the iPhone into the Mac with the cable. Unlock the phone and tap
   **Trust** when it asks whether to trust this computer.
4. At the top of the Xcode window, click the device selector (it probably says
   *iPhone 17 Pro Simulator*) and pick **your iPhone** under "iOS Device".
   Press the **▶ Run** button (or ⌘R).
5. First launch only: the phone says *Untrusted Developer*. Go to
   **Settings → General → VPN & Device Management → Developer App → your Apple ID
   → Trust**, then tap the DoodleBug icon again.

Done. The app is on your home screen.

---

## Step by step, with the things that trip people up

### 1. Open the project

```sh
open ~/workplace/ar-drawing/ios/DoodleBug.xcodeproj
```

Xcode will spend a moment "indexing" the first time. Wait until the top bar stops
showing progress.

### 2. Sign in with your Apple ID (once per Mac)

**Xcode → Settings… → Accounts → + → Apple ID → Continue**, then sign in.

If you skip this, step 3 has an empty Team dropdown and the build will fail with
*"Signing for DoodleBug requires a development team"*.

### 3. Tell the project who is building it

1. Click **DoodleBug** at the top of the left sidebar (blue icon).
2. In the middle pane select the **DoodleBug** target.
3. Open the **Signing & Capabilities** tab.
4. Tick **Automatically manage signing**.
5. Pick your **Team** (it shows your name / Apple ID).

> **"Failed to register bundle identifier"** — someone else already owns
> `com.emily.doodlebug` on the App Store. Change **Bundle Identifier** on the
> same tab to something unique, e.g. `com.yourname.doodlebug`. Any unique
> reverse-domain string works. Nothing else in the app depends on it.

### 4. Put the iPhone in developer mode

This is an iOS 16+ thing and it's easy to miss:

1. Connect the iPhone, unlock it, tap **Trust** on the phone, enter the passcode.
2. On the iPhone: **Settings → Privacy & Security → Developer Mode → On**.
3. The phone restarts. After restarting, unlock it and confirm **Turn On**.

If **Developer Mode** isn't in Settings, connect the phone to Xcode once and
look again — the menu only appears after the phone knows it's being used for
development.

### 5. Pick the phone as the destination and run

At the top of the Xcode window:

- The left dropdown is the **scheme** — leave it on `DoodleBug`.
- The middle dropdown is the **destination**. Open it and choose your iPhone
  under **iOS Device**. (It may take a few seconds to appear while Xcode copies
  support files.)
- Press **⌘R** (or the ▶ button).

Xcode builds, installs, and launches the app on the phone. The first build takes
a couple of minutes; later builds are seconds.

### 6. Trust the app (first install only)

iOS blocks apps signed by a "new" developer until you say otherwise:

1. On the iPhone, try to open DoodleBug. You'll see *"Untrusted Developer"*.
2. **Settings → General → VPN & Device Management → Developer App →
   your Apple ID → Trust**.
3. Open DoodleBug again. It works.

### 7. Use it

1. On the chooser, tap **AR Image Projection**. For a paint worksheet instead,
   tap **Paint by Numbers**, choose an image, set your canvas size, then save the
   PNG or send the transparent overlay to AR.
2. Tap **Choose a photo** (or **Take a photo**).
3. Prop the phone up so it looks down at your paper — a stand, a stack of books,
   or a mug works. Hand-holding works too, but the drawing is anchored to the
   paper, so a stand gives you both hands free.
4. Point at the table/desk and **tap the paper** to drop the outline. You do not
   need to wait for ARKit to "find a surface" first — the fallback places it where
   you are looking. The **Place** button does the same at screen centre.
5. Fit it: drag with one finger, pinch to resize, twist to rotate. For fine
   adjustments use the **circular arrow pad** in the panel (2 cm per tap; the
   arrows follow the screen, not the phone's heading).
6. Use the sliders: **Opacity** down until you can see your pencil, **Detail**
   (or **Contrast** in Grayscale) to taste.
7. Tap **Freeze** (snowflake) to keep the outline still in the room while you
   slide a sheet of paper underneath it. Placement gestures pause until you
   unfreeze.
8. Tap **Lock** to pin the outline to the screen for drawing. The HUD tucks away
   and only a small **Unlock** capsule stays; the live camera keeps showing
   through it.
9. Minimise the panel with the **gold ⌄ chevron** for a clean view; the gold ⌃ at
   the bottom-right brings it back. **?** in the top bar opens the numbered guide.
10. Draw. **Clear** lifts the picture off the canvas but keeps it loaded, so you
    can tap the paper or press **Place** to put the same one back. Use the back
    arrow to return to the chooser and choose a different feature.

Tips: bright, even light; keep the phone still; the drawing stays put even when
you move your head because it's anchored in 3D space.

---

## After each change: what has to be redone

This is the part that surprises people. Iterating is cheap; nothing needs to be
set up twice.

| Change you made | What to do |
| --- | --- |
| Any Swift file, colours, copy, layout | Plug the phone in (or use Wi-Fi) and press **⌘R** again. That's it. |
| New/removed Swift files | `cd ios && xcodegen generate`, then **⌘R**. |
| App icon, launch screen, `Info.plist` / `project.yml` permissions | Regenerate if needed, then **⌘R**. iOS may cache the old icon for a few minutes. |
| Bundle identifier or signing team | Rebuild; iOS treats it as a new app, so the old copy stays until you delete it. |
| Free Apple ID 7-day signature expired | **⌘R** again (the phone can stay in your pocket if network debugging is on). |

**Do you need to keep Developer Mode on?** Yes — but it is a one-time switch.
Once enabled, it survives reboots, app reinstalls and Xcode updates. You only
need to touch it again if the phone is erased or restored. It is not needed for
the Simulator.

**Do you need to re-trust the app?** Only when the signing identity or bundle ID
changes. Normal code changes keep the same signature, so no "Untrusted Developer"
prompt.

**Does the app lose its photos/state?** There is no saved state yet (see
[`plans/99-backlog.md`](plans/99-backlog.md)), so a reinstall only resets the
front screen. Nothing is uploaded to begin with.

### Fast loop without the phone

Most UI work (spacing, copy, colours, the HUD) does not need ARKit. Use the
Simulator instead — no signing, no Developer Mode, no cable:

1. Open the project and pick an **iPhone Simulator** as the destination, then ⌘R.
2. The trace screen shows a mock desk and paper with the real HUD and processed
   overlay, so you can drag, pinch, twist, nudge, lock and inspect every state.
3. To skip the photo picker, edit the scheme (**Product → Scheme → Edit Scheme →
   Run → Arguments**) and add `-demo` (or `-demo-placed`, `-demo-frozen`,
   `-demo-locked`, `-demo-cleared`, `-demo-spongebob`, `-demo-empty`).
   `-demo-paint` opens the Paint by Numbers editor with no image loaded.
   `-help` opens the guide from the AR start page;
   `-trace-help` opens it over the trace screen. Or launch from the command
   line:

```sh
xcrun simctl launch booted com.emily.doodlebug -demo-spongebob -demo-placed
xcrun simctl launch booted com.emily.doodlebug -demo-spongebob -demo-frozen
xcrun simctl launch booted com.emily.doodlebug -demo-spongebob -demo-locked
xcrun simctl launch booted com.emily.doodlebug -demo-spongebob -demo-cleared
xcrun simctl launch booted com.emily.doodlebug -demo-paint
```

`-probe-camera` is a DEBUG-only on-device diagnostic: it logs every ARKit video
format and whether the primary capture device exposes a zoom range. Launch it from
Xcode's scheme arguments, or from the command line after installing a device
build, then read the Xcode console or `log stream`.

The Simulator's camera is not real, and AR world-tracking cannot be tested there.
Anything about **finding the surface, drift, or sitting on real paper** needs the
iPhone.

> If the phone still shows **"Move iPhone to Start"**, it is running an old
> build. That message came from ARKit's `ARCoachingOverlayView`; it has been
> removed. Press ⌘R to install the current version.

---

## The 7-day expiry (and why it's fine)

With a free Apple ID, iOS only trusts the signature for 7 days. When it expires
the icon stays but the app won't open. Fix:

1. Plug the phone back in (or use Wi-Fi, see below).
2. Open the project, press **⌘R**.

That's it — same app, same data, new 7-day signature. A paid Apple Developer
Program membership ($99/year) extends this to a year, which is only worth it if
you're distributing to other people or using TestFlight.

Free accounts also limit you to 3 sideloaded apps at a time.

## Running without a cable afterwards

Once the phone has been paired:

**Xcode → Window → Devices and Simulators → select your iPhone → tick
"Connect via network"**. Then the phone appears as a destination over Wi-Fi, as
long as both are on the same network. Handy for the weekly re-sign.

---

## Troubleshooting

| Symptom | Fix |
| --- | --- |
| *Signing for "DoodleBug" requires a development team* | Step 3 — pick a Team |
| *Failed to register bundle identifier* | Change the Bundle Identifier to something unique |
| *No devices found* / phone missing from the dropdown | Unlock the phone, replug the cable, tap **Trust**. Try a different cable — charge-only cables don't carry data |
| *Developer Mode disabled* on launch | Settings → Privacy & Security → Developer Mode → On, restart, confirm |
| *Untrusted Developer* | Settings → General → VPN & Device Management → trust your Apple ID |
| *Unable to install "DoodleBug"* / *device locked* | Unlock the iPhone and keep it awake during the install |
| *Could not launch — the request was denied* | Usually the 7-day profile expired; press ⌘R again |
| App installs but the camera is black | Close and reopen; check Settings → DoodleBug → Camera is on. Camera doesn't work in the Simulator, only on a real phone |
| *iOS 26.5 is not installed* in Xcode | **Xcode → Settings → Components** and install the iOS platform (multi-GB, one time) |
| Build succeeds but nothing happens on the phone | Check the phone's screen — it may be showing the Trust prompt behind the lock screen |

## If Xcode won't cooperate

You can still use the web version on the same phone in about a minute — see
[`web/README.md`](web/README.md). Drag the `web/` folder onto
<https://app.netlify.com/drop>, open the HTTPS link in Safari, allow the camera,
and trace away. It overlays in screen space rather than anchoring to the paper in
3D, so a stand matters more, but it needs zero setup and never expires.

## No Mac? Use the web version

Everything above needs a Mac, because iOS apps must be signed by Xcode on macOS.
The web app runs on any phone with Safari/Chrome and a camera, over HTTPS. It has
the same three modes (Outline / Grayscale / Color), opacity, detail/contrast,
drag/pinch/rotate, reset, flip, lock and minimise. The iOS Freeze/Lock split and
Clear/back changes have not been ported to the web build yet. See
[`web/README.md`](web/README.md).
