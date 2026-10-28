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

## v5 CI APK + screenshots (2026-10-25)
Run 40180974570 success in 7m46s, commit ad7827b.
APK 53,397,327 bytes, sha256 e6e76f29af1e4ab9e09e39964d00922e1684d76f7d6e7f508ea4a717c5ab4bca,
package com.darrenlabs.retrocam, version 1.0.0, apksigner v2 verified.
Local emulator cannot run here (no KVM, x86_64 requires hardware
acceleration), so screenshots are real widget renders with Roboto and
MaterialIcons loaded, not phone photos. Viewfinder preview and
Darkroom photo areas are black in test renders (no camera, image
decoding in test), layout and controls are the real app widgets.

## v6 - visual camera cards (2026-10-25)
Studied real Dazz App Store preview visually: camera selection is a
grid/strip of thumbnail cards with names, not a text list, with
Photo/Video tabs and Album / shutter / camera menu at the bottom.
Retro Cam v6: camera cards with a category gradient plus the filtered
photo thumbnail on top, Photo/Video tabs filtering the strip, and
the manager as a card grid. Analyze clean, 7 tests passed.

## v7 (2026-10-25, uncommitted, screenshot-checked, not pushed)
Built from Darren's own Dazz daylight screenshot, not public text. Viewfinder is now a framed 3:4 photo with a rounded white24 border on black, not full-bleed. Inside the frame: "..." top right, import left, focal length pill centre (24/35/50, tap cycles, sets camera zoom 1.0x/1.5x/2.0x), exposure pill right (sun + value, tap cycles -1 to +1). Below the frame: import, grid, timer Off/3s, flash, switch camera. Then a white LUT slider like iPhone camera (0-100%, white track), with a tune button opening Temp/Tint/Exposure sliders. Camera strip is hidden until the blue camera icon bottom right is tapped, then Photo/Video tabs and card strip appear. Bottom row: Album left, big white shutter centre, blue camera right, home bar. LUT intensity is a real parameter in processPhotoBytes (blends processed with original, 0 = original, 1 = full filter), passed from viewfinder to Darkroom, and Darkroom has its own LUT slider that reprocesses in real time. Portrait locked like Dazz. Verified: analyze clean, 8 tests passed (incl. lutIntensity 0 vs 1 test, framed viewfinder widget test). Screenshots in ~/workspace/your_files/darrenlabs-retro-cam/screenshots-v7/. Test-render limit: preview and Darkroom photo areas are black in test renders (no camera, test image decoding), live camera will fill the frame on a phone. Screenshot test hang fixed: fonts must load inside tester.runAsync, not plain await.

## v8 (2026-10-25, uncommitted, screenshot-checked, not pushed)
Polish on Darren's approval of v7. Icons: all Row1 and bottom icons now explicit white size 26-28, switch camera is always enabled (white, not greyed out in test), album white. Camera button bottom right now matches the current filter: SLR icon for Vintage 135, roll-film icon for Vintage 120, boxy camera for Inst, compact camera for Digital, camcorder for Video, with the filter name under it, and it fades/scales smoothly when the filter changes (AnimatedSwitcher 250ms). Strip opens with AnimatedSize 300ms easeInOut and BouncingScrollPhysics, shutter presses with AnimatedScale 0.92. New iPhone-style Style pad (from Apple Photographic Styles, support.apple.com): tap the tune icon to open a rectangular dotted pad, drag the white dot: left-right = Color (Cool to Warm, maps to Temp -1 to +1), up-down = Tone (bright to dark, maps to Exposure +1 to -1), with Tone/Color readouts and Reset. LUT slider below it still controls filter intensity 0-100%. Pad values are passed to Darkroom on capture, so the captured photo uses them. Live preview tint: a light warm/cool tint and brightness overlay on the preview gives visible live feedback while dragging, but the full LUT is applied on capture and in Darkroom, because Flutter's native CameraPreview cannot be fully colour-graded live. Verified: analyze clean, 8 tests passed, 3 screenshots in screenshots-v8/.

## v8.1 (2026-10-25, uncommitted, screenshot-checked, not pushed)
Darren: filter cards had no camera icon. Every _cameraCard now has a matched camera icon centred on the card, in a black45 circle, white icon 22px, on top of the filtered thumbnail: SLR for Vintage 135, roll-film for Vintage 120, boxy camera for Inst, compact camera for Digital, camcorder for Video. Same helper is used for the bottom-right camera button, so strip, manager grid, and button all match. Darkroom LUT slider screenshot added to screenshots-v8/darkroom-lut.png: LUT slider at top of Darkroom, 0-100%, reprocesses live as you drag, with filter chips and effect switches below. Viewfinder LUT slider + Style pad are the other two LUT controls. Verified: analyze clean, 8 tests passed.

## v9 (2026-10-25, uncommitted, screenshot-checked, not pushed)
Built exactly to Darren's iPhone Photographic Styles screenshot (grid + slider beneath + presets). LUT panel, opened from tune: header "LUT: <filter>" with Reset and Close, then a square 190x190 dotted grid with the filter's category gradient, 10x10 white dots, white handle dot. Drag: vertical = Tone (Exposure +1 top to -1 bottom), horizontal = Color/Saturation (Temp -1 to +1 plus Saturation -0.2 to +0.2, new saturationAdjust plumbing in filters.dart). Directly beneath the grid, like iPhone, is the intensity bar: a rounded cyan-to-amber gradient bar with a white knob, drag to set LUT intensity 0-100%, with Tone/Color/Intensity readouts below. When the panel opens, the viewfinder preview shrinks (padding 48 instead of 24) so the panel fits without overflow; preview shrink is instant, not animated, because an animated shrink overflowed during the transition in tests. The same gradient intensity bar replaces the Material slider in the viewfinder LUT row (when panel closed) and in Darkroom. Presets are the filters themselves: swipe the camera strip to change preset, the panel header and grid gradient follow the selected filter. Verified: analyze clean, 11 tests passed (incl. saturationAdjust test), screenshots in screenshots-v9/.

## HOLD (2026-10-25 18:44 WIB)
Darren judged v9 whole screen still wrong, not just the panel, and chose to send the exact Dazz screen he wants himself. v9 is NOT pushed, NOT built as an APK. No further rebuild until his exact screenshot arrives. When it arrives, build whole screen to that screenshot, with a sample photo in test screenshots so it does not judge as a black box, no text labels by default, controls hidden until tapped.

## v10 (2026-10-25, uncommitted, screenshot-checked, not pushed)
Built whole screen to Darren's exact iPhone Styles screenshot (two phones: control menu left, Styles main right). Viewfinder now: top bar with dark pill "TONE 00  COLOR 00  PALETTE 100" (Tone from exposure, Color from temp, Palette from LUT intensity, live) and a dotted-grid Controls icon top right. Photo frame with rounded corners, style name pill top centre ("CLASSIC SLR" uppercase), grid lines when Grid is on, no text labels or sliders by default. Shutter row: Album left, big white shutter centre, matched camera icon + label right. Styles mode (from menu STYLES): below photo, X button left, grey-gradient dotted grid square centre (140x140, 10x10 white dots, white handle, drag Tone vertical / Color horizontal live), reset arrow right, grey slider bar beneath grid with white knob (LUT intensity, knob clamped inside bar, fixing v9 cut-off). Control menu (from top-right Controls icon): frosted black panel overlaying bottom, rounded top corners, 3x3 grid: FLASH, TIMER, SWITCH, EXPOSURE, STYLES, ASPECT, GRID, IMPORT, CAMERAS, plus Close. ASPECT cycles 3:4 / 4:3 / 1:1, changing preview ratio. EXPOSURE opens an exposure slider. Focal pill removed (Aspect replaces it). Verified: analyze clean, 9 tests passed, screenshots in screenshots-v10/ (viewfinder, styles, menu). Test-render limit remains: photo area is black in test renders (no camera), on a phone the live photo fills the frame.

## v11 (2026-10-25 ~19:10 WIB, Darren: "Still not good too rigid and not smooth" / "Make it 1:1 as my images", UNCOMMITTED, NOT pushed)
- Rebuilt to Darren's iPhone screenshots 1:1, not an interpretation: fixed photo height (no shrink on panel open), top pill TONE/COLOR/PALETTE, CLASSIC SLR pill, switch camera top left, Controls top right.
- Bottom area is an AnimatedSwitcher (400ms, easeOutCubic, fade + slide up) between three states: default shutter row, Styles grid + slider, Exposure slider. Photo never moves.
- Styles: grey gradient square, X left, reset right, slim grey slider beneath grid with white knob at right. Slider narrowed to 198px wide, centred, matching the right phone.
- Control menu: frosted overlay (BackdropFilter blur sigma 20, black 55% alpha, top radius 32) sliding up 450ms easeOutCubic, NOT an instant pop. Items exactly as in the left phone, in order: FLASH, LIVE, TIMER / EXPOSURE, STYLES, ASPECT / NIGHT MODE centred. STYLES icon is a dotted square. No red box: the red box in Darren's image was a magazine annotation highlighting STYLES, not iPhone UI, so it is not copied.
- Smoothness fixes: menu slide + fade (was instant), bottom area fade + slide (was instant), strip AnimatedSize 400ms easeOutCubic, shutter AnimatedScale 250ms easeOutBack, camera icon switcher 300ms easeOutCubic. No instant show/hide for main panels.
- Shutter redesigned: white ring with a separate white disc inside, like the iPhone shutter, instead of a flat white circle.
- Features kept without breaking the 1:1 menu: switch camera = top-left photo button; grid = double-tap photo; import = long-press Album; camera manager = long-press camera button. LIVE = Photo/Video toggle, NIGHT MODE = exposure boost 0.3, mapped from iPhone features that have no direct Android equivalent.
- Verified: analyze clean, 9 tests passed. Screenshots in screenshots-v11/ (viewfinder, styles, menu), checked by Muse first. Test limits: preview is black and a spinner shows in a test (on a phone it is the live camera); the soft glow in the menu test render is the blur over an empty test background, on a phone it blurs the photo.

## v12 (2026-10-25 ~19:12 WIB, Darren: "lacks that glass blur look" / "layout was still off", UNCOMMITTED, NOT pushed)
- Root cause of the missing glass look in v11: the menu sat mostly over the black bottom area, not over the photo, so BackdropFilter blur over black looked like flat black. In v12 the menu is a real frosted sheet: blur sigma 30 (was 20), gradient glass background (white 18% at top fading to black 45% at bottom), white top border, rounded top corners 36, sheet handle at top, taller spacing, and it closes by tapping outside the sheet or the Controls button (Close button removed to match iPhone).
- Top pill and style pill are now frosted too (blur sigma 12, black 35% alpha, white border), centred top pill with Controls at the far right.
- Layout closer to the iPhone screenshots: grid lines ON by default (as in Darren's right-phone photo), Styles X/reset buttons 36px and grid 128px, Photo/Video mode row below the shutter in default mode (fills the black bar like iPhone's mode names).
- Screenshot proof: v12 goldens use a colourful test photo behind the UI (testPreview parameter, null in the real app, where the live camera sits instead) so the blur is actually visible in the screenshot, not just claimed. Verified: analyze clean, 9 tests passed. Screenshots in screenshots-v12/.

## v13 (2026-10-25 ~19:35 WIB, Darren: "lil bit good but lacks transparency", UNCOMMITTED, NOT pushed)
- Transparency raised across all overlays: menu glass gradient white 10% to black 22% (was 18% to 45%), top and style pills black 35% to 20%, menu item circles black 54% to 30% with a lighter white border, so the blurred photo shows through instead of a dark sheet.
- Menu made taller (80px spacer after the handle, wider row spacing) so more of the photo sits blurred behind the sheet, not just its bottom edge.
- Bug found and fixed in v13: the new Photo/Video mode row plus the open camera strip overflowed the screen by 15px in tests. Mode row now hides when the strip is open (the strip already has its own Photo/Video buttons). Verified: analyze clean, 9 tests passed. Screenshots in screenshots-v13/.

## v14 (2026-10-25 ~19:49 WIB, Darren: "lacks rounded corners, icon inside blur too small, literally clone my references", UNCOMMITTED, NOT pushed)
- Measured directly from Darren's reference image (274551_3_5xk6.jpg) and matched sizes, not guessed: menu circles 56->68px, icons 24->32px, labels 11->13px with wider letter spacing, Styles dotted icon 24->32px, X/reset 36->44px, Controls icon 20->24px.
- Rounded corners raised everywhere: photo 16->24, top pill 16->20, style pill 12->16, Styles grid square 16->24, menu panel now an inset card (12px side/bottom margins) with all corners rounded 36, not just the top.
- Top pill now matches the reference text style: dim labels (TONE, COLOR, PALETTE) with bold white values, font 12.
- Styles slider now matches the reference slim bar: bar height 28->16, knob 24->26, so the knob stands proud of the slim bar like the right phone.
- Built with original Flutter code only, no Apple assets or code copied; layout, sizes and radii are cloned from the reference, labels stay Retro Cam's own filter names.
- Verified: analyze clean, 9 tests passed. Screenshots in screenshots-v14/.

## v15 (2026-10-25 ~19:54 WIB, Darren: "white too strong, LUT slider still doesn't match", UNCOMMITTED, NOT pushed)
- White softened to the reference's off-white: all pure white text, icons, shutter disc and knobs changed to #F2F2F7 (iOS system off-white), and the menu's white gradient sheen reduced from 10% to 6%, so whites no longer glare against the photo.
- LUT slider rebuilt to the right-phone reference: width 198->134px (padding 128), bar height 16->12px, flat white24 bar replaced with a dark-to-light grey gradient (#48484A to #8E8E93), knob 26->28px, centred on the bar. Same widget is used in Styles and in Darkroom, so both match now.
- Verified: analyze clean, 9 tests passed. Screenshots in screenshots-v15/.

## v16 (2026-10-25 ~20:03 WIB, Darren sent cropped LUT reference, "more smooth, too much offside, doesn't look like reference", UNCOMMITTED, NOT pushed)
- Measured from the crop, not the full image: X/reset were cramped near the grid in v15, in the reference they sit at the screen edges with the grid centred. Styles row is now spaceBetween with 16px side padding, so X is left edge, reset right edge, grid centred.
- X/reset are now outline-only, transparent, thin 1.5px border, 40px, thin icons, like the crop, not filled dark circles.
- Grid gradient was backwards (dark top-left to light bottom-right). Now vertical, light grey top to black bottom, like the crop. Dots are now 11x11, smaller (1.5px), with a bright cross through the handle and fading to dark at the bottom, like the crop.
- Slider: width 134->162px (1.27x grid, matching the crop), bar 12->16px, gradient changed from dark to light grey (#7C7C82 to #A6A6AB), knob 28->24px, so the knob sits smoothly on the bar instead of dwarfing it.
- Shutter ring changed from white to the crop's brown-grey (#8A7A5A, 4px), disc stays soft white.
- Verified: analyze clean, 9 tests passed. Screenshots in screenshots-v16/.

## v17 (2026-10-25 ~20:12 WIB, Darren: "font still bit off, bottom slider still cropped", UNCOMMITTED, NOT pushed)
- Font: Roboto was the off part, it is wider and more open than Apple's SF. SF Pro itself is Apple proprietary and cannot be bundled, so the app now uses Inter (open OFL font, the closest SF-like design) in Regular, Medium, SemiBold and Bold, set as the app font in pubspec and ThemeData. Menu labels are now 14px, letterSpacing 2.0, weight Medium; top pill 13px, spacing 1.0, values SemiBold; style pill 13px, Medium, spacing 1.5.
- Slider cropped: the old _LutIntensityBar was a 16px container with a 24px knob at top -4, so the Stack clipped the knob top and bottom. Now the bar is a 28px container with the 16px bar centred inside it and the 24px knob fully inside (top 2 to 26), with Clip.none, plus 16px padding below the slider in Styles so it is not tight to the home bar.
- Verified: analyze clean, 9 tests passed. Screenshots in screenshots-v17/ (test theme also set to Inter, so the shots show the real font).

## v32 - Darkroom editing fix, fluid sections, 2026-10-28 (pushed 2026-10-28)

- Phone report on v31 (11:41 WIB, Darren, with a Darkroom screenshot): v31 works great, the v30 filter and warp bugs are fixed, but editing in Darkroom after taking a photo still does not work properly, and the app lags and jitters when moving fast between sections. He also asked that the update keep the fixed bugs fixed, with no new bugs.
- Darkroom root cause, proven from code, not guessed: _scheduleReprocess() called itself again after 100ms instead of calling _reprocess(), so it looped forever and the preview never updated after any slider, chip, or switch change. Save worked because it processes directly, which is why a saved photo could look right while the preview stayed unchanged.
- Fix: _scheduleReprocess() now debounces correctly (100ms, latest change only, then _reprocess()). Preview, downscale, and Save processing all moved to isolates via compute (darkroomIsolateJob, downscaleIsolateJob, same parameters as before), because per-pixel processing used to run on the UI thread and freeze sliders, toggles, and page transitions. A permanent test, darkroom_isolate_test.dart, pins the isolate path with a null double-exposure source.
- Fluid sections, no visual change: thumb rebuilds in Picker and Viewfinder are batched (every 8 thumbs, and last, instead of 39 full rebuilds of every glass card and BackdropFilter); Picker and strip lists pre-build beyond the viewport (scrollCacheExtent 800 and 600, the current Flutter API, with a rendering import); bottom panel AnimatedSwitcher and AnimatedSize go from 400ms to 300ms, and the slide no longer applies the spring curve twice (switch curve, then CurvedAnimation again), which read as jitter on fast taps. Live filter, OverflowBox crop, liquid glass blur, Inter, and Camellia name are unchanged from v31.
- Verified: analyze clean, full local test suite passed 18/18 including the new Darkroom isolate test, 2026-10-28, before push. CI Analyze + Test are still the gate, and no APK will be built if they fail. Phone proof is still needed after a CI build, because sandbox tests cannot run a real camera or measure phone frame timing.

## v31 - Filter live preview restored, aspect warp fix, 2026-10-27 (pushed 2026-10-28)

- Phone report on v30 (12:18 WIB): filters not working, aspect ratio not working, image only warped more than changing photo aspect. Camera itself is now visible in v30, so black is fixed, but live colour and geometry are wrong.
- Filter reason, plainly: since v28 live preview was unfiltered by design, so tapping a filter changed the name pill, shutter icon, and captured photo, but not live colour. That looks broken now that preview is visible.
- Fix: live filter colour restored with ColorFiltered + livePreviewMatrix, but WITHOUT FittedBox, using the v30 OverflowBox cover method. If this goes black again on phone, the filter matrix itself is the black cause, and v32 will revert to unfiltered live preview. That is a phone test, not a golden test.
- Aspect warp reason: v30 used Center + SizedBox inside a Stack that forces fill, which can clamp the preview to the photo box instead of letting it overflow and be cropped, stretching sensor image to photo aspect. Fix: OverflowBox with maxWidth/maxHeight = cover size, centred, cropped by the photo area ClipRRect, so no stretch, only crop.
- Verified: analyze clean, 2026-10-28, before push, and full local test suite passed 17/17 in 12s, 2026-10-28, before push. CI Analyze + Test are still the gate, and no APK will be built if they fail. Golden screenshots were not regenerated, because the testPreview branch is unchanged from v30, so a golden would be identical and would not prove the live preview fix. Live preview fix is phone-proven only, after the CI APK is installed on the S23 via ADB. Warp code cause, confirmed 2026-10-28 from v30 HEAD: Center inside a Stack that forces fill clamps the larger preview dimension to the photo box, forcing sensor image to photo aspect instead of cropping. OverflowBox in v31 explicitly allows overflow, cropped by ClipRRect, so no stretch, only crop. If v31 goes black again on phone, the filter matrix itself is the black cause, and v32 will revert to unfiltered live preview.

## v30 - Camera black fix v2, picker lag, literal liquid glass, 2026-10-27 (pushed 2026-10-27)

- Camera still black on v29 phone shot (01:04 WIB, Camellia, SLIDE 35, black photo area with grid, no error, no spinner, strip working). That means controller reported initialized but texture was black, even after ColorFiltered was removed in v28/v29. Remaining likely cause: FittedBox scaling a native Texture can render black on Android with Impeller.
- Fix: live CameraPreview no longer uses FittedBox, no filter, no transform. Cover sizing is done with plain SizedBox dimensions only, from sensor aspect (1 / controller.aspectRatio) vs photo aspect, cropped by the photo area ClipRRect, so no warp. Camera also changed to ResolutionPreset.medium, enableAudio false, for the least demanding CameraX combination. Video in this build is therefore silent, but visible, which is better than black. Added a Restart camera button at the top-left of the viewfinder (refresh icon, next to the top pill), which re-initializes and shows a SnackBar with the camera name, so Darren can recover on phone and report if restart works.
- Picker lag: thumbs now process on an isolate via compute, not on the UI thread, so first open and scrolling no longer block on 39 filters at 256x256. Card glass blur 20 to 12 for speed, section blur stays 20.
- Literal liquid glass, Darren 01:05 WIB: picker page background is no longer purple to orange, which read pink/red on phone. It is now black with dark-blue, gold, and teal blurred blobs, matching the liquid glass reference backdrop, so glass panels read as glass over dark, not as coloured panels. Card gradient base changed from pink/green/teal to dark neutral, section opacity 0.15 to 0.12, and LiquidGlassContainer gained a top gloss gradient and a brighter border (white 0.25), for a specular liquid glass edge.
- Verified: analyze clean, 17 tests pass. Screenshots checked with own eyes: viewfinder shows Restart icon, picker shows dark glass over dark backdrop, no red/purple/orange, icons centred, labels readable. Honest limits: golden screenshots cannot prove live camera texture, because goldens use a Flutter gradient, not a real camera, and Image.memory thumbs are black in goldens even when they are colourful on phone. Live camera fix is phone-proven only, by Darren's next test, with Restart button as a fallback to report.

## v29 - Camellia rename, Inter font, Japanese typography, 2026-10-27 (pushed 2026-10-27)

- Name: Emulsion renamed to Camellia, still with Cam in it, as Darren asked 2026-10-26 23:52 WIB. Changed in AndroidManifest label, MaterialApp title, PickerPage AppBar title, and pubspec description. Package com.darrenlabs.retrocam and class RetroCamApp deliberately not changed, so an install still updates in place.
- Font correction, Darren 2026-10-27 00:18 WIB: Spectral was rejected as worse. Reverted to Inter, the clean bold sans that matches the Button font in his liquid glass reference image, and the font the app used before Spectral. Inter is the closest open font we can legally bundle for that look; the reference font itself cannot be identified with certainty from a raster image and may be proprietary, so Inter is stated as a match, not as the exact same file. Spectral TTFs removed, Inter OTFs restored from git.
- Japanese aesthetic typography, Darren 2026-10-27 00:19 WIB, applied as: bold headings with strong hierarchy, regular/medium body, generous line height, and more negative space. Concretely: Camellia title 22 bold height 1.2, section titles 20 bold height 1.3, top pill values bold height 1.4, shutter label and filter notice bold height 1.3, aspect number 36 bold, Photo/Video 16 bold when active height 1.4, card labels height 1.4 with medium unselected and bold selected, intro text 15 height 1.6, section title gap 12 to 16, card label gap 4 to 6. Strip height 96 to 104, because the taller card labels overflowed the old 96 strip by 2px in widget test, fixed and re-verified.
- This build also contains all v28 changes (high refresh, camera black fix, async thumbs), because v28 was never pushed. Next push will be v29, not v28, to avoid shipping a build named Emulsion after the rename.

## v28 - High refresh rate, smoother animation, camera/video black fix, 2026-10-26 (shipped in v29, 2026-10-27)

- High refresh: main() now calls FlutterDisplayMode.setHighRefreshRate() (highest display mode, e.g. 120 Hz, no-op if unsupported), AndroidManifest adds io.flutter.embedding.android.EnableImpeller=true. AnimationControllers already tick at display rate, so with a higher mode set they run at 120 Hz instead of being capped at 60 Hz.
- Camera black, root causes found: (1) no runtime permission request, so a fresh install could have Camera denied and initialize fail; (2) live preview was wrapped in ColorFiltered (livePreviewMatrix) and, when the menu opened, ImageFiltered, which work on Flutter images but are not reliable over a native camera texture on Android with Impeller and can render black. v4, with no ColorFiltered, was phone-proven.
- Fix: _initCamera now requests Camera + Microphone via permission_handler (5s timeout, then falls through to camera initialize), and if permission is denied it shows a clear error with a Grant permission button that retries _initCamera. Live CameraPreview now runs unfiltered, no ColorFiltered, no ImageFiltered. Menu/aspect dim is now a black opacity overlay, not a filter, so opening the menu cannot black the camera. The chosen filter still applies to captured photos, Darkroom, and picker thumbs, which are Flutter images.
- Video black: same camera fix, because recorded video came from the black preview. VideoPlayerPage now also shows a Video failed to play error instead of an endless spinner if initialize fails.
- Smoother: picker and viewfinder thumbs now load one filter at a time asynchronously after the first frame, instead of a synchronous 39-filter loop in initState that blocked the UI thread and delayed camera start. Glass cards show their gradient until a thumb is ready. RepaintBoundary added around each card glass stack and each PickerPage section panel, so scrolling does not repaint every glass layer every frame.
- Verified: analyze clean, 17 tests pass (widget test updated to pump past the 5s permission timeout, otherwise flutter_test reports a pending Timer at teardown). Screenshots checked with own eyes: viewfinder with test preview unchanged, picker glass sections unchanged, detailed icons centred, no eye. Honest limits: Grant button layout is code-verified, not golden-proven, because the test environment has no camera plugin and its permission request never completes there, so the no-camera golden shows a spinner, not the error. Live preview is now unfiltered, a deliberate trade-off to fix black preview, filter colour on live view is gone until a texture-safe method is found. High refresh and camera-on-phone are pending Darren's phone check, which is the delivery gate for v28.

## v27 - Warp fix, 9:16 + FULL, video recording, new icon, clean code, Emulsion rename, liquid glass, 2026-10-26 (pushed 2026-10-26)
- Warp root cause, confirmed in camera plugin code: CameraPreview in portrait uses AspectRatio = 1 / controller.value.aspectRatio, not aspectRatio itself. v26 forced CameraPreview into a SizedBox at aspectRatio, so a portrait camera was squeezed into a landscape box, then scaled up, which is exactly the warp Darren saw. Fix: FittedBox cover around CameraPreview itself, no SizedBox forcing it, so CameraPreview defines its own correct size and is only cropped, never stretched. Test preview keeps a SizedBox at 0.75 display aspect for the same reason. Real-camera warp is only provable on Darren's phone, golden tests use a test preview.
- Aspect: list is now 3:4, 4:3, 1:1, 9:16, FULL. FULL is the phone screen aspect from MediaQuery (390/844 = 0.462 on test, about 0.45 on a 1080x2400 phone), not a fixed number, so the saved photo truly fills a phone screen when viewed full-screen. Photo sizing: width is full width for wide ratios, capped by max height 62% of screen for tall ratios, centred horizontally, so 9:16 and FULL never overflow and never stretch. Capture crops to the same dynamic aspect list, so saved photos match the viewfinder ratio.
- Video: actually records now, it did not before (Video mode previously only changed the filter and still took a photo). Shutter in Video mode is a red disc, while recording it is a red square (stop), with a REC timer pill on the photo, and a "Video saves unfiltered" note under Photo/Video. Start/stop via camera plugin, audio enabled (was false), saved as video_<millis>.mp4 in retro_cam, Album lists .mp4 with a play icon and opens a VideoPlayerPage (play/pause on tap, delete in AppBar, returns to Album refreshed). During recording, filter, mode, and camera switch are locked to avoid controller errors. Honest limit: recorded video is unfiltered, because Retro Cam filters are photo post-processing, not live video processing. The preview still shows the colour matrix, so the note in Video mode states this plainly.
- New launcher icon: original, text-free, drawn programmatically (no copied asset, no text, so it works with any new name). Warm amber to burnt orange gradient rounded square, white SLR body with prism hump, large black lens with amber ring and aperture dots, checked with own eyes at 1024px, installed in all five mipmap folders. Name chosen: Emulsion, 2026-10-26 01:34 WIB (Darren tapped Emulsion). Android label, MaterialApp title, and PickerPage title updated to Emulsion. Package com.darrenlabs.retrocam and internal class names unchanged, so existing installs update without uninstall. App label change verified: analyze clean, 17 tests pass after rename.
- Clean code: flutter analyze clean (0 issues), 17 tests pass, no TODO/FIXME, no print statements in lib, no unused imports/fields. dart format was tried on the whole codebase and reverted: format split pre-existing single-line ifs into multi-line form and exposed 18 curly_braces lints, and would have buried the functional v27 diff in whitespace, so the format was reverted to keep the diff surgical, with analyze clean as the gate. During that revert, an uncommitted v27 main.dart was lost by a git checkout and was fully rebuilt from the same edits, then re-verified by analyze, 17 tests, and screenshots below, so the current main.dart is the verified rebuilt version, not a partial file.
- Picker layout fix, 2026-10-26 12:20 WIB (Darren: layout still offside and not concentric, make icons more attractive): root cause was PickerPage Wrap default left alignment, so rows had a big right gap and the last row sat left, and the hide eye was also top-right, covering the frame icon at top-right on every card. Fix: Wrap alignment and runAlignment both center, spacing 12/16, card fixed width 76 so image center equals label center equals card center, hide eye moved to top-left. Icons more attractive: frameless icon circle 40 to 48 with icon 28 to 36, frame corner circle 30 to 36 with icon 24 to 28, both with amber ring, darker background, and shadow, so the camera pops over dark or colourful thumbs. Strip cards share _cameraCard, so they get the larger amber-ringed icons too, with image size unchanged, so strip height stays 96. Verified: analyze clean, 17 tests, screenshots checked with own eyes at screenshots-v27-picker/picker_centered_top.png (rows centered, last Vintage 135 pair centered, large amber-ringed icons, eye top-left) and picker_scrolled.png (single Vintage Instant card centered, not left-aligned). Temporary screenshot test deleted after use, never committed.
- Distinctive colored icons, 2026-10-26 13:29 WIB (Darren: too generic): root cause was almost every icon used the same off-white body and dark lens, only a tiny top shape or accent dot differed, so at picker size they all read as the same generic white camera. Fix: per-category body colours and coloured lens flares in camera_icons.dart, shapes unchanged so icons still read as cameras. Vintage 135 cream with brass ring and amber flare, rangefinders silver, disposables yellow and red, Vintage 120 brown leather, Inst pastel pink/mint/purple/cream, Digital silver/teal/cyan, Video black bodies with red ring and red flare, Mono black bodies, Infrared purple body and flare. Launcher icon also made less generic: cream body, brass ring, multi-colour light-leak flare (teal/purple/amber/white) and a pink light-leak diagonal, instead of a plain white camera on plain orange. Verified: analyze clean, 17 tests, screenshots checked with own eyes at screenshots-v27-color/icon_sheet_color.png (colourful grid, categories distinct at a glance) and picker_color.png (yellow/red/silver/cream bodies visible in picker), plus app-icon-preview.png (cream/brass/multi-colour flare, pink leak clear, bottom teal leak muted by the orange gradient). Temporary screenshot test deleted after use, never committed.
- Hazy circle dot, 2026-10-26 12:33 WIB (Darren: make the circle dot more hazed): interpreted as the white reflection dot inside the camera lens, which was a hard white circle. Fix: Flutter _lens reflection dot changed from solid white 0.22 of lens size to a radial gradient dot 0.50 of lens size, bright centre fading to transparent edge, so it reads as a soft lens flare, not a hard dot. _cameraCard icon circles also got a soft amber glow shadow (blur 12) so the circle edge reads softer. Launcher icon PNG regenerated the same way: concentric white circles fading out over the black lens, checked at 1024px. Honest limit: at picker/strip size the dot is only about 9px, so the haze is subtle there by nature, clearest in the large launcher icon. If Darren meant a different dot, that dot needs naming.
- Verified: analyze clean, 17 tests, screenshots checked with own eyes at screenshots-v27/video_mode.png (red record shutter, VHS Tape, unfiltered note), aspect_9_16.png (tall 9:16 box, side bars, gradient not warped), aspect_full.png (narrow FULL box, side bars, gradient not warped). Temporary screenshot test deleted after use, never committed.
- Name: Emulsion, chosen 2026-10-26 01:34 WIB. See above.
- HD, much more rounded, no yellow circle, concentric sections, 2026-10-26 13:37-13:38 WIB: picker thumb sample 96x96/q80 to 256x256/q95; lens gained a thin inner glass ring; camera body gained a top highlight gradient and a much rounder radius (fixed 4 to size*0.20); picker card radius 12 to 24; launcher regenerated at 8x supersample (was 4x) with square radius 0.22 to 0.35 and a double lens ring (a white stripe highlight was tried, looked like a bar, and was removed before delivery); thin amber ring removed from every picker icon circle, leaving only the dark circle background, so no yellow circle remains around icons; lens brass ring itself kept, as it is part of the lens; PickerPage intro and every category title centred, so title and cards together sit in the middle of each section, cards already centred by Wrap. Screenshots checked with own eyes: icon sheet grid (no yellow circles, rounder bodies), picker top and scrolled (centred titles, centred last rows, rounder cards). Analyze clean, 17 tests pass. Still local only, not pushed.
- Picker background fix, 2026-10-26 14:14 WIB: Darren sent a phone shot where Digital cards looked black with only the eye icon visible. Checked filter processing directly: Digital thumbs are not black in code (average brightness about 100, same as Vintage), so the black look was the card defaulting to black while its JPEG thumb was still decoding, plus the eye icon sitting on top of the photo at top-left, plus the large 48px dark centre circle on frameless Digital filters covering most of the 64px card. Fix: eye moved off the photo to below the label (intro text updated to match), frameless centre circle 48 to 40px with lighter black45, thumb fit contain to cover, and a colourful gradient now sits behind every thumb, so a card shows colour instantly and never stays black if a thumb is slow or fails; the filtered thumb still paints over the gradient when it arrives. Screenshots checked with own eyes: Vintage 135 and Digital cards both show gradient backgrounds, eye below label, no eye on photo. Analyze clean, 17 tests pass. Still local only, not pushed.
- Eye removed, liquid glass icons, 2026-10-26 14:24 WIB: Darren said the eye icon still showed, so it is removed entirely, not moved: no visibility_off icon remains in main.dart (verified by grep, 0 matches), hide is now long-press on a card, with Show all in the AppBar to restore hidden cameras, intro text updated to match. Every icon card background is now liquid glass in the Flutter sense used for the menu (Gaussian blur, not true iOS refraction): filtered thumb blurred sigma 10 behind a translucent top-gloss to bottom-dark overlay, light white38 border, rounded 24px corners, icon sharp on top; a colourful gradient base behind the thumb keeps a card from ever looking black while decoding. Screenshots checked with own eyes: no eye icon on any card or below any label, Vintage, Inst, Digital, and Video cards all show soft frosted backgrounds. Analyze clean, 17 tests pass. Still local only, not pushed.
- Minimalist icon + true transparent glass, 2026-10-26 14:32 WIB: Darren sent a liquid glass reference and said the icon was not concentric and the glass was not transparent. Fix: detailed coloured camera icons replaced by a simple white outline camera, centred as a group in every card, no corner icon, no dark circle, no filled body, no colour; multi-lens filters keep the same outline language with two or four small outline circles, frame filters keep a simple outline shape. Card is now transparent glass: thumb at 0.7 opacity behind a BackdropFilter blur sigma 18 with a translucent white 0.12 layer, bright top edge, white38 border, rounded 24px; PickerPage background is now dark blue with a gold blob top-right and a teal blob bottom-left, like the reference, so the glass has colour to refract. Defect caught before delivery: twin and golf multi-lens icons overflowed by 0.2px and drew a red stripe, fixed by shrinking those circles to fit the body height, screenshot test then passes. Screenshots checked with own eyes: no red stripes, white outline icons centred in every card, glass shows page colours through it, no eye icon. Analyze clean, 17 tests pass. Still local only, not pushed.
- User LiquidGlassContainer + before icon restored, 2026-10-26 14:49 WIB: Darren said the last glass was still bad and supplied his LiquidGlassContainer code, and that the before icon was better than the new minimalist one. Fix: LiquidGlassContainer added exactly as supplied (ClipRRect, BackdropFilter blur 20, white 0.1, border white 0.2 at 1.5, radius 24 to keep the much more rounded corners), with withValues instead of deprecated withOpacity at the same values; thumb sits behind it at 0.6, PickerPage background changed to his example gradient purple to orangeAccent so the glass pops; minimalist white outline icon removed entirely, detailed coloured camera icon restored and centred in every card, no corner, no dark circle, no eye icon. Screenshots checked with own eyes: purple to orange page, frosted glass cards with light borders, detailed coloured icons centred and distinct per filter, no eye, no red stripes. Analyze clean, 17 tests pass, screenshot test passes. Still local only, not pushed.
- Section glass panel, 2026-10-26 17:38 WIB: Darren said the icon block had good glass but the section holding it did not show glass. Fix: each PickerPage category section, title and cards together, is now wrapped in a large LiquidGlassContainer panel, radius 28, blur 20, opacity 0.15 (slightly stronger than the 0.1 card glass so the panel reads as a sheet), border white 0.2 at 1.5, padding 16, margin 12 horizontal and 8 vertical, over the purple to orange page gradient. Icon blocks inside keep their own 0.1 glass, centred, detailed coloured, no eye. Screenshots checked with own eyes: Vintage 135, Vintage 120, and Inst panels are large frosted rectangles with light borders, clearly distinct from the page gradient between panels. Analyze clean, 17 tests pass, screenshot test passes. Still local only, not pushed. Note for phone check: nested glass filters are heavier to render than a single glass layer, so watch PickerPage scroll smoothness on a real phone.

## v26 - Phone bugs: filter picker, aspect window, flashlight, Darkroom lag, 2026-10-26 (pushed 2026-10-26)
Darren tested v25 on his phone and reported 4 bugs, with a Darkroom screenshot: (1) filter picker in both Photo and Video does not change the filter, (2) aspect ratio change needs its own window with ratio text and slight blur so the change is clear, (3) flashlight cannot be opened, (4) Darkroom (the snapshot section) is laggy and not working properly. New SOUL.md loaded first in this turn (the current version with How You Think, How You Build, How You Own Outcomes).
Root cause for (1), found in code: the v23 spring menu, when closed, stayed in the tree translated down only 400px with opacity 0. The menu card is about 490px tall, so about 90px of invisible menu still covered the bottom strip area and swallowed strip taps in both modes. Shutter still worked because it sits above that overlap, which matches Darren's report. Fix: when menuValue <= 0.01 the menu builder now returns an empty widget, so a closed menu cannot block anything. Strip taps also now show a clear centred filter name pill for 1.2 seconds (via _selectFilter), so a change is unmistakable even when the colour shift between two filters is subtle.
Fix for (2): ASPECT now cycles the ratio, closes the menu, and shows its own window on the photo for 1.5 seconds (tap to dismiss early): a frosted card with ASPECT RATIO, the ratio text large (3:4 / 4:3 / 1:1), and a rectangle outline in that exact shape, with the photo behind it blurred slightly (sigma 8) so the change stands out. The photo AspectRatio itself already changed underneath.
Fix for (3): FLASH used FlashMode.always, which only flashes on capture, so the light never stayed on in the viewfinder. It now uses FlashMode.torch for a continuous flashlight, in both the menu toggle and camera start, and if torch fails it reverts the toggle and shows "Flashlight unavailable" instead of leaving a lit amber icon with no light.
Fix for (4): Darkroom preview is now 720px wide at JPEG quality 70 instead of 1080px at 85 (about half the pixels to process and decode), the captured photo shows immediately on open instead of a blank screen while the preview builds, and every slider/chip/switch change is debounced 100ms and coalesced, so dragging LUT or Tint no longer stacks full processes. Save still processes the full-resolution original, so saved quality is unchanged.
Verified: analyze clean, 16 tests pass, screenshot test (temporary, deleted after use, never committed) proved the strip tap in code: tapping Slide 35 shows the SLIDE 35 notice, the SLIDE 35 style pill, and the Slide 35 camera button, and tapping ASPECT shows the 4:3 window with a shorter photo and blurred background. Flashlight torch and Darkroom speed on a real phone are NOT proven by golden tests (no real camera in tests); they are the two items Darren's phone test of v26 must confirm.
Screenshots checked by Muse: screenshots-v26/strip_notice.png, screenshots-v26/aspect.png.
Liquid glass update, same v26 before push (Darren 2026-10-26 00:42 WIB: "Make the transparency are liquid glass level of blurr"): blur is now much stronger and more transparent everywhere glass is used, so the photo shows through as a soft wash, not a dark veil. Menu BackdropFilter sigma 30 to 45, background gradient off-white 6% to 12% top and black 20% to 15% bottom, top border white24 to white38. Top pill and style pill sigma 12 to 24, borders white24 to white38. Aspect overlay background sigma 8 to 24, card black 45% to 30%, border white38. Filter notice and zoom pill are now frosted too (BackdropFilter sigma 20, black 30% / 25%, brighter borders) instead of solid dark pills. Note: this is Flutter Gaussian blur, not true iOS 26 Liquid Glass refraction (that needs native iOS), but it is the closest Flutter approximation: high blur, high transparency, bright edge. Verified: analyze clean, 16 tests pass, glass screenshots checked by Muse: menu_glass shows a smooth blurred wash behind the menu with a bright top edge, viewfinder_glass shows frosted pills with blurred photo inside, aspect_glass shows a heavily blurred photo behind the ratio card. Screenshots: screenshots-v26-glass/viewfinder_glass.png, screenshots-v26-glass/menu_glass.png, screenshots-v26-glass/aspect_glass.png.
Aspect crop fix, same v26 before push (Darren 2026-10-26 00:47 WIB: aspect change warped the image instead of changing its ratio, and did not look correct). He was right: the old code put CameraPreview directly inside an AspectRatio box, so the preview filled the new box and stretched, and capture never cropped at all, so the saved photo was always the full sensor ratio. Fix: viewfinder preview is now FittedBox cover around a SizedBox at the camera's display aspect (controller.value.aspectRatio, or 0.75 for test preview), so the preview is centre-cropped to 3:4 / 4:3 / 1:1, never stretched, inside the same rounded ClipRRect. Capture now crops with new cropToAspectBytes in filters.dart (centre crop, no re-encode if the aspect already matches, original bytes returned on any decode failure so a failed crop never breaks capture) before Darkroom, so the saved photo is actually the chosen ratio. Imported photos are not cropped to the viewfinder aspect, only captured photos are. Verified: analyze clean, 17 tests pass (new crop test: 400x300 to 1:1 gives 300x300, to 0.75 gives 225x300, same aspect returns original bytes, invalid bytes return unchanged), and crop screenshots checked by Muse: 3:4 shows the full gradient, 4:3 shows only the centre horizontal band with the same diagonal angle, 1:1 shows the centre square, none stretched. Screenshots: screenshots-v26-crop/aspect_3_4.png, screenshots-v26-crop/aspect_4_3_crop.png, screenshots-v26-crop/aspect_1_1_crop.png. Real-phone camera aspect (controller.value.aspectRatio on Darren's device) is still the one item only his phone test can confirm, because golden tests use a test preview, not a real camera.
Preview blur fix, same v26 before push (Darren 2026-10-26 00:56 WIB: blur still does not effect the background). Root cause, owned plainly: golden tests use a Flutter gradient preview, and BackdropFilter does blur that, so the earlier liquid glass screenshots showed a blur. On a real phone the preview is a live camera, a native texture, and on Android BackdropFilter does not blur a native texture behind it, it only tints it, so raising sigma 30 to 45 changed nothing on his phone. Fix: blur the preview itself with ImageFiltered, which filters the camera layer, not the backdrop. Preview is now wrapped in an AnimatedBuilder on the menu controller: blur = menu open amount * 15 + aspect window open * 12, closed preview stays sharp (blur 0, ImageFiltered skipped). Menu keeps its BackdropFilter for Flutter-drawn content, but the visible background blur on a real phone now comes from the preview blur, not the backdrop. Pills stay translucent with a bright edge, because a small pill over a live camera cannot be backdrop-blurred on Android in Flutter alone, and blurring the whole preview just for a pill would make the camera blurry all the time. Verified: analyze clean, 17 tests pass, and blur screenshots checked by Muse: closed preview is sharp with clear gradient bands, menu-open preview is soft with smeared bands and sharp grid lines on top (grid is UI, not photo, so it stays sharp). Honest limit: test screenshots show preview blur + menu backdrop blur together for Flutter content, so they look softer than a real phone will, where only the preview blur (15) will show. If 15 is still not enough on his phone, raise that number, do not raise BackdropFilter sigma again. Screenshots: screenshots-v26-blur/preview_sharp.png, screenshots-v26-blur/preview_blurred_menu.png.

## v25 - Bolder camera icons, 2026-10-26 (pushed 2026-10-26)
Darren: "The filter camera icon still looks off". Diagnosis from a large icon sheet checked by Muse: the old icons were white rectangles with a small black dot for a lens, and the prism/reel/slide top element was merged into the body, so most filters looked identical.
Fix in camera_icons.dart: lens is now much larger (about half the icon size, with a thick off-white ring and a reflection dot, not a small dot), top elements are separated by a larger gap and are larger themselves (prism with rounded top, reel with holes around the centre, slide mount, film strip), and UI icon sizes are larger (button 32 to 36, card centre circle 36 to 40 with icon 24 to 28, card corner circle 28 to 30 with icon 22 to 24). A reel overflow found by the camera test (cinema/16mm body + reel exceeded the icon size by 1.6px) was fixed by reducing those bodies to 0.5.
Verified: analyze clean, 16 tests pass, icon sheet and strip screenshots checked by Muse: at large size every icon now reads as its camera type, and in the strip the centre and corner icons are clearer, with no overflow.

## v24 - New camera icon for every filter, 2026-10-25 (pushed 2026-10-26)
Darren: "Create new camera icon for every filter bar it has".
New app/lib/camera_icons.dart: original camera drawings for all 39 filters, built from plain Flutter shapes (body, lens, prism hump, viewfinder, flash, reel, handle, accent), no copied IPA asset, no brand logo, no shared Material icon. Each filter has a different combination: SLR with prism hump, rangefinder with viewfinder, point-and-shoot compact, disposable with flash bar, half frame with two lenses, 3D with two large lenses, golf with 2x2 lenses, twin lens with two stacked lenses, square/medium SLR, instant cameras with flash bar, CCD with screen/accent, VHS/8mm/DCR/16mm/cinema with handle or reel, slide cameras with slide mount on top, mono inverted, infrared purple ring, and so on.
Used in strip cards and the camera button via _filterIcon, which now returns newCameraIcon for every filter. Card corner icon enlarged 20/14 to 28/22 so the new camera is visible in the corner, centre icon 22 to 24 for frameless filters. Old cameraIconForFilter and frame-icon switch removed to avoid unused code.
Verified: analyze clean, 15 tests pass (14 previous + new camera_icons_test that builds all 39 icons), strip screenshot checked by Muse: button shows an SLR camera, Classic SLR centre shows SLR with prism, Point and Shoot shows a compact camera without prism, Slide and Sprocket corners show slide/film cameras, layout intact, no overflow.

## v22+v23 - Picker cards 1:1 + spring animation system, 2026-10-25 (pushed 2026-10-26)
Darren: "if not load then make it same 1:1" and "use this and implement this on the animation" (spring, rubber-band, interruptibility, momentum, Reduce Motion).
v22 cards: strip and manager cards now use BoxFit.contain, not cover, so the full frame shows 1:1: sprocket keeps its bands, 3D keeps both panels, instant keeps its white border, instead of being cropped to a square. Card background is black, so wide/tall frames letterbox correctly. The frame itself is the icon, so the centre dark circle no longer covers it; a small frame icon sits in the top-right corner instead, and frameless filters keep the centre icon. Sample thumbnail raised 48 to 96 for sharper cards. Unused _cardGradient removed.
Known test limit, stated honestly: in golden screenshots JPEG thumbnails do not paint, so frame cards look dark in the test screenshot, with only the corner icon visible. On a real phone Image.memory does paint, so the full frame photo will fill the card.
v23 animation, new app/lib/spring.dart, Flutter not iOS: springFromResponse converts response/dampingFraction to stiffness/damping (button 0.2/0.7, sheet 0.5/0.9, pop 0.3/0.6, default 0.4/0.8), animateWithSpring uses SpringSimulation starting from controller.value with controller.velocity (interruptible, velocity handoff, never from the old target), springStep is the per-frame integrator with dt clamped to 0.05, rubberBand is (x*d*c)/(d+c*x) with c 0.55 and ceiling d. Applied: shutter press springs down with buttonSpring and pops back with popSpring, menu slides with sheetSpring via _menuController (Controls, barrier, EXPOSURE and STYLES closes all go through _setMenu, so a rapid toggle springs from the live value), all scroll lists (strip, Picker, Darkroom chips/effects, Album, Collage) use BouncingScrollPhysics for rubber-band overscroll and flick momentum, and Reduce Motion is respected: MediaQuery.disableAnimations jumps menu/shutter instantly and zeroes AnimatedSwitcher/AnimatedSize durations.
Verified: analyze clean (the one info was only in the temporary screenshot test, deleted), 14 tests pass at v23, then 16 after the 2026-10-26 spring-curve completion (11 previous + 3 spring tests for rubber-band ceiling/symmetry, spring stiffness/damping, springStep convergence/overshoot, + 1 camera test + 1 SpringCurve test). Spring-curve completion 2026-10-26: the last easing curves in main.dart (bottom panel AnimatedSwitcher, camera icon AnimatedSwitcher, strip AnimatedSize) were replaced with SpringCurve, a closed-form damped harmonic motion curve in spring.dart, so no Curves.easeOutCubic/easeInCubic remain in main.dart. Strip screenshot checked by Muse: corner frame icons visible, layout intact, no overflow.

## v21 - Frame-style icons cloned in style from the IPA reference, 2026-10-25 (pushed 2026-10-26)
Darren: "Make the icon cloned from that ipa reference". Limit stated honestly: no icon file was taken out of the IPA, that would be copying its artwork, and the IPA is untrusted. Instead the icons were rebuilt as original Flutter drawings in the same style as the reference picker: the shape matches what each filter produces.
Change: new _filterIcon in main.dart, plus a frame getter in filters.dart. Slide filters show a slide mount (black frame, white border, photo inside), Sprocket shows a film band with white sprocket holes top and bottom, Instant shows a white-bordered photo with a thick bottom bar, Square Instant the same in square, Half Frame a split with a black divider, 3D a side-by-side pair, Golf a 2x2 grid. Filters with no frame keep their per-filter Material icon (Classic SLR camera, VHS TV, 8mm movie, DCR videocam, mono contrast, and so on). The strip cards and the top-right camera button both use _filterIcon, so the button matches the filter too. Unused _cameraIconFor removed.
Verified: analyze clean after the removal, 11 tests pass, strip screenshot checked by Muse: Slide 35 now shows a slide mount, Sprocket Panorama a film band, Classic SLR a camera, all distinct, no overflow.

## v20 - Filter picker icons, live preview, Darkroom speed, 2026-10-25 (pushed 2026-10-26)
Darren on his phone, after v19: strip icons were generic per category, tapping a filter did not visibly change the viewfinder, and Darkroom was laggy and the photo would not load properly on every tool change.
Root causes found in code: strip cards used one icon per category (photo_camera for all Vintage 135, videocam for all Video), live preview had no filter colour at all (only temp and exposure tint overlays), and Darkroom reprocessed the full-resolution phone photo on every slider, chip, and switch change, and hid the photo behind a spinner while processing, so it felt like it never loaded.
Fixes, original code only, main viewfinder layout unchanged:
- Per-filter icons: cameraIconForFilter now maps each of the 39 filters to its own Material icon (Slide 35 slideshow, Sprocket Panorama film, Classic SLR photo_camera, Point and Shoot camera_alt, VHS TV, 8mm movie, DCR videocam, 16mm local_movies, mono contrast, infrared invert_colors, and so on). The strip cards and the top-right camera button both use it, so the button now matches the filter too.
- Live preview: new livePreviewMatrix in filters.dart approximates the filter colour pass (temperature, tint, saturation, contrast, brightness, fade, LUT intensity) as a GPU colour matrix, and the viewfinder wraps CameraPreview in ColorFiltered with it. Tapping a strip card now changes the live photo colour immediately. Grain, vignette, scanlines, and frames are still applied on capture and in Darkroom, not live, stated honestly.
- Darkroom speed: live preview now processes a downscaled copy (max 1080px wide) instead of the full photo, changes are coalesced so rapid slider drags run one process with the latest values instead of stacking several, and the photo stays visible while processing with only a small spinner in the corner. Save always processes the full-resolution original with the current settings, so saved quality is unchanged.
Verified: analyze clean, 11 tests pass (10 previous plus a new livePreviewMatrix test: LUT 0 is identity, monoClassic greys a colour pixel). Strip screenshot checked by Muse: Slide 35 slideshow icon, Sprocket film icon, Classic SLR camera icon, all distinct, no overflow.

## v19 - IPA function audit, 2026-10-25 (pushed 2026-10-26)
Audit against IPA metadata only (storyboard names, file prefixes, App Store feature list). No IPA code, LUT, asset, or brand copied, and no IPA installed. IPA internal calls cannot be matched 1:1 on Android: it is an iOS arm64 Metal engine (DZImageFilter), Retro Cam is Flutter camera plugin plus original Dart image math, so the system calls differ by platform by necessity.
Fixed gaps, original code only, main viewfinder layout unchanged (Darren approved v18 as decent enough):
- Tint was in the filter math but never wired: _tint was a constant 0. Darkroom now has a Tint slider (-1 to 1) with its own state, passed to processPhotoBytes, plus the LUT slider.
- Focal length was missing in v18: viewfinder photo now supports pinch-to-zoom (setZoomLevel, clamped 1.0x to 4.0x, resets on camera switch). A small zoom pill shows only while zoom is above 1.0x, so the default layout is untouched.
- Starburst was missing: original starburst post-effect added to filters.dart (bright pixels over luminance 235 get 4-point spikes, length by brightness) and a Starburst switch in Darkroom.
Verified: analyze clean, 10 tests pass (9 previous plus a new starburst/tint test; the first version of that test used a bright pixel at 8,8 which the spike sampler skips, fixed to 9,9 and re-verified).
Still cannot be matched on Android with this architecture, stated honestly: real video recording with filters (Video looks are photo presets only), manual ISO and shutter speed (Flutter camera plugin does not expose them for photos; exposure compensation is the Android equivalent, already present as post-processing), photo stabilisation toggle (plugin does not expose it), iOS widget and capture extension (needs native Android widget code, separate build), BuyPro payment (needs store setup and real money approval), and Dazz's own LUTs and camera parameters (proprietary, never copied; Retro Cam filters are original approximations in the same categories).

## v18 (2026-10-25 ~20:25 WIB, Darren: "icon layout not concentric, font thinner, white on icon not too strong", UNCOMMITTED, NOT pushed)
- Concentric fix, root cause: menu rows used spaceBetween with different label widths, so EXPOSURE's circle was shifted versus FLASH's, and the shutter was 18px left of screen centre because Album (28px) and camera (64px) had different widths. Menu items now have a fixed 106px column (NIGHT MODE 140px so it stays on one line), so FLASH aligns over EXPOSURE, LIVE over STYLES, TIMER over ASPECT, with icons explicitly centred in their circles. Shutter row now uses equal 64px left and right items, so the shutter is exactly screen centre.
- Font thinner: menu labels Medium->Regular, style pill Medium->Regular, top pill values SemiBold->Medium, Photo/Video active Bold->Medium, matching the reference's thinner look.
- White on icons softer: menu, X, reset, Controls, switch and camera icons now use off-white at 85% alpha, and circle borders went from white38 back to white24.
- Verified: analyze clean, 9 tests passed. Screenshots in screenshots-v18/.
