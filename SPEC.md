# Darren Labs Retro Cam - v1 spec

## Status
IPA download from the third party link supplied 2026-10-25 did NOT verify.
Browser attempt 15:24-15:29 WIB left a blank tab, no download confirmation,
and no file was found locally. This build therefore uses only public,
observable patterns from the App Store listing, not the IPA binary.
No Dazz Cam brand, logo, copy, assets, or proprietary code is used.

## REA analysis - observed patterns only
Source: public App Store description, read 2026-10-25.
- Core promise: one tap, no post editing needed, authentic vintage look.
- Film families: 135 film, 120 film, toy cameras, slide film, half-frame,
  instant camera, 3D film, disposable camera.
- Digital profiles: compact camera, CCD camera.
- Video families (out of v1 scope, noted for later): 8mm, 16mm, VHS, DCR,
  movie camera, slide projector.
- Camera controls: double exposure, timer, flash, import existing photos,
  colour temperature and tint, focal length presets, exposure compensation,
  ISO and shutter speed, stabilisation, composition grids, fisheye,
  starburst, colour flash, prism, ND filter.

## Original v1 - what we build instead
App name: Darren Labs Retro Cam. Package: com.darrenlabs.retrocam.
All filters are original pixel math in lib/filters.dart, with names
that describe the look, not another product's camera names.

Screens:
1. Camera: live preview, filter chips, shutter, flash toggle,
   timer off/3s, grid toggle, switch camera, import photo.
2. Result: filtered preview, date stamp toggle, double exposure
   (pick a second photo, blended at 50 percent), save to app gallery.
3. Gallery: grid of saved photos, tap to view full size, delete.

Filters v1 (all local, on device, no upload):
- Classic 135: warm, gentle contrast, light grain, soft vignette.
- Slide 80: cooler, faded blacks, lower saturation.
- Instant: warm, white border, stronger vignette.
- Toy: heavy vignette, lower saturation, soft contrast.
- CCD 2000: higher contrast, cooler highlights, fine grain.
- Disposable: flash-like brightness lift, heavy grain, date stamp on.

Processing: decode with package:image, per-pixel colour math,
deterministic grain (seeded, so the same input gives the same output
in tests), vignette by distance from centre, optional date stamp
in the bottom right, optional white border for Instant.
Date stamp format: YYYY.MM.DD, matching the familiar film look
without copying any other app's stamp artwork.

## Build route - honest limit
Sandbox Gradle is known dead here (daemon IPC failures recorded
2026-10-18), and past manual APK assembly produced files that did
not open on a real phone. The reliable route is GitHub Actions CI:
official Flutter + Android SDK build, release APK artifact.
This repo ships a CI workflow at .github/workflows/android-apk.yml,
manual trigger only, no build on push. A local APK is NOT claimed
until CI builds it and Darren checks it on his phone.
Local verification in this sandbox: flutter analyze + flutter test.
That proves code and filter math, not a phone run.

## IPA check from Drive link - metadata only, 2026-10-25
User supplied a Drive copy after the browser download failed.
Verified download: 120,124,311 bytes, matching the Drive size exactly.
Local copy: app/ipa/dazz-cam.ipa (kept for reference, never installed,
never redistributed, no assets or code taken from it).
Package: Payload/DazzCamera.app, 814 entries, version 2.17.7 build 4,
minimum iOS 16.0, arm64, iPhone and iPad, portrait only.
Filter engine framework inside: DZImageFilter 1.9.6.
Extensions inside: capture widget, widget, widget intent.
Observable screen names from storyboard files only: Album, Main,
BuyPro, Collage, Darkroom. No storyboard content was copied.
Texture approach observed at filename level only: grain_*.jpg
textures and frame PNGs for 135 and 8mm families. Our build does
NOT use those files; our grain is generated mathematically and
our vignette is computed per pixel.
Trust warning: the package also contains a third party dylib
named IPAOMTKWelcome-Check0ver.dylib, which is not part of an
official App Store build. Treat this IPA as untrusted and do
not install it on a phone.

## Local verification - passed 2026-10-25
Second run after fixing arial24 (not arial_24) and the template
widget test (now RetroCamApp, not MyApp):
- flutter analyze: No issues found (62.3s)
- flutter test: 6 tests passed, including filter size, deterministic
  pixels, blend average, date stamp format, and JPG round trip.
Not yet proven: a phone run. That needs a CI release APK and
Darren's phone check. No APK is claimed from this local run.

## v2 - close match, not a copy (Darren, 2026-10-25)
Darren asked for UI/UX to match 1:1 and all filters and everything.
Boundary, stated plainly: the build matches the function, flow,
controls, and filter families as closely as possible, with original
visuals, names, textures, and code. It does not copy Dazz Cam's
brand, logo, icons, frames, textures, LUTs, copy, or proprietary
code, and it does not use the IPA's assets. Pixel-for-pixel
reproduction of their artwork is out of scope for that reason.
What v2 does match:
- Flow: camera picker grouped by category, large viewfinder that
  does not change shape per camera, Darkroom result with reprocess
  from the saved original (the negative), Album, Collage is noted
  for v3, Pro upsell is not built (no payments in v2).
- Picker categories from the public review: Digital, Video looks,
  Vintage 135, Vintage 120, Inst collection, Accessories.
  The menu can hide cameras the user does not want.
- Viewfinder controls: flash, timer, grid, switch camera, import,
  temp, tint, exposure, focal aspect via frame, stabilisation is
  a phone camera setting and is left to the device.
- Darkroom effects: double exposure, light leak, dust, fisheye,
  prism ghost, colour flash, ND darken, beauty smoothing,
  date stamp, reprocess with any other filter.
- Photo filters: 30 original looks covering every public family:
  15 Vintage 135, 4 Vintage 120, 3 Inst, 4 Digital, 4 Video looks.
  Paid variants inside the original are variations on these
  families, not separate photo science, so they are covered by
  the family parameters plus the Darkroom effects.
- Video recording is v3. Video looks are included as photo
  presets in v2, so the VHS, 8mm, 16mm, and DCR looks are usable
  for photos now, with recording to follow.

## v2 verification - passed 2026-10-25
- flutter analyze: No issues found
- flutter test: 6 tests passed, including all 30 filters, frames,
  blend, date stamp, and JPG round trip.
Still not phone proven. CI APK + Darren phone check remain the gate.

## Pauses
- GitHub push: ask Darren first. No push in this v1 source drop.
- No real money, no irreversible deletion, no credentials in chat.
- No video recording in v1. Photo only, to keep v1 shippable.

## v3 - derived from all IPA inventory (2026-10-25)
Inventory file: IPA_INVENTORY.md, filenames and counts only.
Total IPA entries 814, 17 locales, 304 jpg, 143 png, 35 nib, 5 mp3.
New in v3: 9 more filters for a total of 39, Collage composer,
WhatsNew changelog screen, and Picker shortcuts to Collage,
WhatsNew, and Album. Video recording and iOS widgets remain
deferred, with video looks already usable as photo presets.

## v4 - viewfinder-first UI (2026-10-25)
Home is now the viewfinder, with a bottom camera carousel to switch
cameras without leaving the frame. Full camera list is secondary,
via the list button. Flutter analyze clean, 7 tests passed.

## v4 CI APK delivered (2026-10-25)
Run 40179712701 success in 8m28s, commit 727b81c.
APK 51M, sha256 b61beac4b5026f1aebf7f05e9fc32da66799892bd810d42538cbacb080bdaa35,
package com.darrenlabs.retrocam, version 1.0.0 code 1, minSdk 24, targetSdk 36, label Retro Cam.
Phone check still pending.

## v5 - Dazz flow study rebuild (2026-10-25)
Studied public guides and App Store listing first, not the IPA binary.
Viewfinder: no AppBar, overlay controls on preview, camera name and
hint on preview, text camera strip with selected underline, bottom
row Album / shutter / camera menu. Full list is now the camera
manager: tap to use, eye to hide from strip. Analyze clean, 7 tests passed.
