# Darren Labs Retro Cam

An original vintage camera for Android, built in Flutter.

- Viewfinder first: pick a camera next to the shutter, frame, shoot. Zoom stops, grid, level, and all controls in one sheet.
- Clean low light: several frames are aligned and averaged, and noise is removed before the film look goes on.
- Full camera list by category: Vintage 135, Vintage 120, Inst collection, Digital, Video looks.
- 39 original filters, with frames drawn in code: instant borders, slide borders, sprocket panorama, half frame divider, 3D pair, golf grid.
- Darkroom: reprocess from the saved original, with double exposure, date stamp, light leak, dust, fisheye, prism, colour flash, ND, and beauty smoothing.
- Album and Collage composer, all on device, no uploads.

## Build

Local checks: `flutter analyze` and `flutter test` in `app/`.

Release APK is built by GitHub Actions, manual trigger only:
`.github/workflows/android-apk.yml` (flutter analyze, test, build release APK, native engine tests).

Native engine tests need one Android build first, then `./gradlew :app:testDebugUnitTest` in `app/android/`.

An APK only updates an installed Camellia when both carry the same signing key. CI uses the permanent key from repository secrets, listed in the workflow file, and stops before building when one is missing.

## Notes

No IPA file, asset, texture, or proprietary code from any other camera app is included in this repo. The IPA used for study is excluded by `.gitignore` and is never pushed.
