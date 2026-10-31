import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import 'package:retrocam/main.dart';

Uint8List makeJpg(int w, int h) {
  final image = img.Image(width: w, height: h);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      image.setPixelRgb(x, y, x % 256, y % 256, 60);
    }
  }
  return Uint8List.fromList(img.encodeJpg(image, quality: 90));
}

/// A decompression bomb: a PNG header claiming 100000x100000 pixels
/// with no image data behind it. The old cap decoded fully first
/// and would try to allocate the full frame; the fixed cap must
/// fail fast on it instead of allocating.
Uint8List makeBombPng() {
  final bytes = <int>[];
  bytes.addAll([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);
  bytes.addAll([0, 0, 0, 13]);
  bytes.addAll([0x49, 0x48, 0x44, 0x52]);
  bytes.addAll([0, 1, 0x86, 0xA0]); // width 100000
  bytes.addAll([0, 1, 0x86, 0xA0]); // height 100000
  bytes.addAll([8, 2, 0, 0, 0]); // bit depth, color type, compression, filter, interlace
  bytes.addAll([0, 0, 0, 0]); // dummy CRC
  return Uint8List.fromList(bytes);
}

void main() {
  test('capImageBytes leaves a small photo byte-identical', () async {
    final small = makeJpg(200, 150);
    expect(await capImageBytes(small), small);
  });

  test('capImageBytes downscales a large photo to the cap', () async {
    final large = makeJpg(8000, 4000);
    final capped = await capImageBytes(large);
    final decoded = img.decodeImage(capped)!;
    expect(decoded.width, 4000);
    expect(decoded.height, 2000);
  });

  test('capImageBytes throws on corrupt bytes instead of passing them on', () async {
    final corrupt = Uint8List.fromList([1, 2, 3, 4, 5]);
    await expectLater(capImageBytes(corrupt), throwsA(anything));
  });

  test('capImageBytes throws fast on a decompression bomb, without allocating it', () async {
    await expectLater(capImageBytes(makeBombPng()), throwsA(anything));
  });
}
