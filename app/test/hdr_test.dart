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

  test('tone curve keeps pure black black and pure white white', () {
    expect(hdrToneMap(solid(4, 4, 0, 0, 0)).getPixel(1, 1).r, 0);
    expect(hdrToneMap(solid(4, 4, 255, 255, 255)).getPixel(1, 1).r, 255);
  });

  test('instant border stays white when the enhance pass runs', () {
    final bytes = img.encodeJpg(solid(400, 400, 90, 90, 90));
    final out = img.decodeImage(processPhotoBytes(bytes, RetroFilter.instantMini, hdrLook: true, sharpen: true))!;
    expect(out.getPixel(3, 3).r, greaterThanOrEqualTo(254));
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

  test('processPhotoBytes caps a very large frame to 4000px', () {
    final big = solid(5000, 3000, 120, 100, 80);
    final bytes = img.encodeJpg(big, quality: 80);
    final out = processPhotoBytes(bytes, RetroFilter.classicSLR);
    final decoded = img.decodeImage(out);
    expect(decoded, isNotNull);
    expect(decoded!.width, lessThanOrEqualTo(4000));
  });
}
