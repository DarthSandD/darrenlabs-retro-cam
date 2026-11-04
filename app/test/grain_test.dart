import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:retrocam/filters.dart';

/// Grain control, v40: the switch must actually remove grain, and
/// half grain must be visibly calmer than full grain. Grain is
/// high-frequency by construction (2px cells), while the vignette
/// gradient underneath is smooth, so the sum of adjacent-pixel
/// differences along one row separates the two.
int _rowVariation(Uint8List jpg) {
  final decoded = img.decodeImage(jpg)!;
  final y = decoded.height ~/ 2;
  var sum = 0;
  for (var x = 0; x < decoded.width - 1; x++) {
    sum += (decoded.getPixel(x + 1, y).r - decoded.getPixel(x, y).r)
        .abs()
        .toInt();
  }
  return sum;
}

Uint8List _flatGreyJpg() {
  final image = img.Image(width: 64, height: 64, numChannels: 4);
  img.fill(image, color: img.ColorRgb8(128, 128, 128));
  return Uint8List.fromList(img.encodeJpg(image, quality: 95));
}

void main() {
  test('grain off leaves only the smooth vignette gradient', () {
    final flat = _flatGreyJpg();
    final off = processPhotoBytes(
      flat,
      RetroFilter.simpleDisposable,
      grainEnabled: false,
    );
    expect(_rowVariation(off), lessThan(200));
  });

  test('grain on adds high-frequency variation', () {
    final flat = _flatGreyJpg();
    final off = processPhotoBytes(
      flat,
      RetroFilter.simpleDisposable,
      grainEnabled: false,
    );
    final on = processPhotoBytes(
      flat,
      RetroFilter.simpleDisposable,
      grainEnabled: true,
    );
    // Measured at half-strength grain: off 85, on 247, ratio 2.91.
    // Times 2 leaves margin without letting a weak grain pass.
    expect(_rowVariation(on), greaterThan(_rowVariation(off) * 2));
  });

  test('half grain (edit mode) is calmer than full grain', () {
    final flat = _flatGreyJpg();
    final full = processPhotoBytes(
      flat,
      RetroFilter.simpleDisposable,
      grainScale: 1.0,
    );
    final half = processPhotoBytes(
      flat,
      RetroFilter.simpleDisposable,
      grainScale: 0.5,
    );
    expect(_rowVariation(half), lessThan(_rowVariation(full)));
  });
}
