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

img.Image edgeImage() {
  final image = solid(8, 8, 100, 100, 100);
  for (var y = 0; y < 8; y++) {
    for (var x = 4; x < 8; x++) {
      image.setPixelRgba(x, y, 200, 200, 200, 255);
    }
  }
  return image;
}

void main() {
  test('sharpen leaves a flat area unchanged and lifts an edge', () {
    final flat = sharpenImage(solid(8, 8, 120, 120, 120));
    expect(flat.getPixel(4, 4).r, 120);
    final edged = sharpenImage(edgeImage(), amount: 0.5);
    // Edge pixel on the dark side gets pulled down, bright side up.
    expect(edged.getPixel(3, 4).r, lessThan(100));
    expect(edged.getPixel(4, 4).r, greaterThan(200));
  });

  test('hdrToneMap lifts shadows and tames highlights', () {
    final src = solid(4, 4, 40, 40, 40);
    final lifted = hdrToneMap(src);
    expect(lifted.getPixel(2, 2).r, greaterThan(40));
    final bright = solid(4, 4, 240, 240, 240);
    final tamed = hdrToneMap(bright);
    expect(tamed.getPixel(2, 2).r, lessThan(240));
  });

  test('mergeHdrFrames blends dark and bright frames toward mid', () {
    final dark = solid(4, 4, 30, 30, 30);
    final mid = solid(4, 4, 128, 128, 128);
    final bright = solid(4, 4, 230, 230, 230);
    final merged = mergeHdrFrames([dark, mid, bright]);
    final p = merged.getPixel(2, 2);
    expect(p.r, greaterThan(60));
    expect(p.r, lessThan(200));
  });

  test('mergeHdrBracketBytes returns a decodable image', () {
    final dark = img.encodeJpg(solid(8, 8, 30, 30, 30));
    final bright = img.encodeJpg(solid(8, 8, 230, 230, 230));
    final out = mergeHdrBracketBytes([dark, bright]);
    final decoded = img.decodeImage(out);
    expect(decoded, isNotNull);
    expect(decoded!.width, 8);
    expect(decoded.height, 8);
  });

  test('processPhotoBytes with hdrLook and sharpen changes output', () {
    final bytes = img.encodeJpg(edgeImage());
    final plain = processPhotoBytes(bytes, RetroFilter.classicSLR);
    final enhanced = processPhotoBytes(bytes, RetroFilter.classicSLR, hdrLook: true, sharpen: true);
    expect(enhanced, isNot(equals(plain)));
    final decoded = img.decodeImage(enhanced);
    expect(decoded, isNotNull);
    expect(decoded!.width, 8);
  });

  test('enhancePhotoBytes fallback lifts shadows and stays decodable', () {
    final bytes = img.encodeJpg(solid(8, 8, 40, 40, 40));
    final out = enhancePhotoBytes(bytes);
    final decoded = img.decodeImage(out);
    expect(decoded, isNotNull);
    expect(decoded!.width, 8);
    expect(decoded.getPixel(4, 4).r, greaterThan(40));
  });

  test('estimateFrameShift recovers a hand-shake shift', () {
    final reference = solid(96, 96, 0, 0, 0);
    for (var y = 0; y < 96; y++) {
      for (var x = 0; x < 96; x++) {
        final v = ((x * 37 + y * 91 + ((x ~/ 8) * (y ~/ 8)) * 53) % 200) + 28;
        reference.setPixelRgba(x, y, v, v, v, 255);
      }
    }
    // Frame is the same scene shifted by (+8, -4): frame(x, y)
    // holds reference(x - 8, y + 4), so the estimator, which
    // samples frame(x + dx, y + dy), should report dx = 8, dy = -4
    // up to its 4px search step.
    final shifted = solid(96, 96, 0, 0, 0);
    for (var y = 0; y < 96; y++) {
      for (var x = 0; x < 96; x++) {
        final rx = x - 8;
        final ry = y + 4;
        if (rx < 0 || rx >= 96 || ry < 0 || ry >= 96) continue;
        final px = reference.getPixel(rx, ry);
        shifted.setPixelRgba(x, y, px.r, px.g, px.b, 255);
      }
    }
    final shift = estimateFrameShift(reference, shifted);
    expect((shift.$1 - 8).abs(), lessThanOrEqualTo(4));
    expect((shift.$2 + 4).abs(), lessThanOrEqualTo(4));
  });

  test('processPhotoBytes caps a very large frame to 4000px', () {
    final big = solid(5000, 3000, 120, 100, 80);
    final bytes = img.encodeJpg(big, quality: 80);
    final out = processPhotoBytes(bytes, RetroFilter.classicSLR);
    final decoded = img.decodeImage(out);
    expect(decoded, isNotNull);
    expect(decoded!.width, lessThanOrEqualTo(4000));
  });
}
