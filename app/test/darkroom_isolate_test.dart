import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:retrocam/filters.dart';
import 'package:retrocam/main.dart';

// Guards the v32 Darkroom fix: preview and save processing must run on
// an isolate, with a null double-exposure source, and must actually
// change pixels. The old main-thread schedule bug meant preview never
// updated at all, so this test pins the isolate path that replaced it.
void main() {
  test('darkroom isolate job processes on an isolate, with null double source', () async {
    final image = img.Image(width: 64, height: 64, numChannels: 4);
    for (var y = 0; y < 64; y++) {
      for (var x = 0; x < 64; x++) {
        image.setPixelRgba(x, y, x * 4, y * 4, 120, 255);
      }
    }
    final bytes = Uint8List.fromList(img.encodeJpg(image, quality: 95));
    final out = await compute(darkroomIsolateJob, {
      'source': bytes,
      'filter': RetroFilter.classicSLR.index,
      'dateStamp': true,
      'dateText': '2026.10.28',
      'doubleSource': null,
      'tempAdjust': 0.0,
      'tintAdjust': 0.5,
      'exposureAdjust': 0.0,
      'saturationAdjust': 0.0,
      'lutIntensity': 1.0,
      'fisheye': false,
      'lightLeak': true,
      'dust': false,
      'prism': false,
      'colorFlash': false,
      'nd': false,
      'beauty': false,
      'starburst': false,
    });
    expect(out, isNotEmpty);
    expect(out.length, isNot(equals(bytes.length)));
    final decoded = img.decodeImage(out);
    expect(decoded, isNotNull);
    expect(decoded!.width, 64);
    final down = await compute(downscaleIsolateJob, bytes);
    expect(down, isNotEmpty);
  });
}
