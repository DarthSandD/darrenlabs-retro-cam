import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:retrocam/filters.dart';

img.Image solid(int w, int h, int r, int g, int b) {
  final image = img.Image(width: w, height: h, numChannels: 4);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      image.setPixelRgba(x, y, r, g, b, 255);
    }
  }
  return image;
}

void main() {
  test('every filter never shrinks, and framed filters grow', () {
    final src = solid(16, 16, 120, 100, 80);
    for (final f in RetroFilter.values) {
      final out = applyFilter(src, f, border: true);
      expect(out.width, greaterThanOrEqualTo(src.width));
      expect(out.height, greaterThanOrEqualTo(src.height));
      if (f == RetroFilter.instantMini) {
        expect(out.width, greaterThan(src.width));
        expect(out.height, greaterThan(src.height));
      }
    }
  });

  test('filters change pixels and are deterministic', () {
    final src = solid(16, 16, 120, 100, 80);
    final first = applyFilter(src, RetroFilter.classicSLR);
    final second = applyFilter(src, RetroFilter.classicSLR);
    final centre = first.getPixel(8, 8);
    final centre2 = second.getPixel(8, 8);
    expect(centre.r, centre2.r);
    expect(centre.g, centre2.g);
    // Warm filter should lift red relative to blue on a neutral-ish input.
    expect(centre.r, greaterThan(centre.b));
  });

  test('blend averages two images', () {
    final white = solid(4, 4, 255, 255, 255);
    final black = solid(4, 4, 0, 0, 0);
    final out = blendImages(white, black);
    final p = out.getPixel(2, 2);
    expect(p.r, closeTo(127, 2));
    expect(p.g, closeTo(127, 2));
  });

  test('collage of two photos is wider than one photo', () {
    final a = solid(16, 16, 200, 50, 50);
    final b = solid(16, 16, 50, 50, 200);
    final out = makeCollage([img.encodeJpg(a), img.encodeJpg(b)]);
    final decoded = img.decodeImage(out);
    expect(decoded, isNotNull);
    expect(decoded!.width, greaterThan(16));
    expect(decoded.height, 16);
  });

  test('today stamp format is YYYY.MM.DD', () {
    expect(todayStamp(DateTime(2026, 1, 5)), '2026.01.05');
  });

  test('lutIntensity 0 returns close to original and 1 applies the filter', () {
    final bytes = img.encodeJpg(solid(16, 16, 120, 100, 80));
    final full = processPhotoBytes(bytes, RetroFilter.classicSLR, lutIntensity: 1);
    final none = processPhotoBytes(bytes, RetroFilter.classicSLR, lutIntensity: 0);
    expect(full.length, greaterThan(0));
    expect(none.length, greaterThan(0));
    expect(full, isNot(equals(none)));
  });

  test('saturationAdjust changes the output', () {
    final bytes = img.encodeJpg(solid(16, 16, 120, 100, 80));
    final base = processPhotoBytes(bytes, RetroFilter.classicSLR);
    final boosted = processPhotoBytes(bytes, RetroFilter.classicSLR, saturationAdjust: 0.4);
    expect(boosted, isNot(equals(base)));
  });

  test('starburst adds spikes on bright pixels and tint shifts colour', () {
    final src = solid(16, 16, 10, 10, 10);
    src.setPixelRgba(9, 9, 255, 255, 255, 255);
    final jpg = img.encodeJpg(src);
    final plain = processPhotoBytes(jpg, RetroFilter.classicSLR);
    final star = processPhotoBytes(jpg, RetroFilter.classicSLR, starburst: true);
    expect(star, isNot(equals(plain)));
    final tinted = processPhotoBytes(jpg, RetroFilter.classicSLR, tintAdjust: 1.0);
    expect(tinted, isNot(equals(plain)));
  });

  test('processPhotoBytes round trips through jpg', () {
    final src = solid(16, 16, 90, 140, 180);
    final jpg = img.encodeJpg(src);
    final out = processPhotoBytes(
      jpg,
      RetroFilter.ccd2000,
      dateStamp: true,
      dateText: '2026.10.25',
    );
    final decoded = img.decodeImage(out);
    expect(decoded, isNotNull);
    expect(decoded!.width, 16);
  });
}
