import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:retrocam/filters.dart';

Uint8List sampleBytes(int w, int h) {
  final image = img.Image(width: w, height: h, numChannels: 4);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      image.setPixelRgba(x, y, 200 + (x % 40), 80 + (y % 40), 60, 255);
    }
  }
  return Uint8List.fromList(img.encodeJpg(image, quality: 95));
}

void main() {
  test('processPhotoBytes cropAspect centre-crops in memory', () {
    final out = img.decodeImage(
      processPhotoBytes(sampleBytes(400, 300), RetroFilter.classicSLR, cropAspect: 1.0),
    )!;
    expect(out.width, 300);
    expect(out.height, 300);
  });

  test('processPhotoBytes without cropAspect keeps size', () {
    final out = img.decodeImage(
      processPhotoBytes(sampleBytes(400, 300), RetroFilter.classicSLR),
    )!;
    expect(out.width, 400);
    expect(out.height, 300);
  });

}
