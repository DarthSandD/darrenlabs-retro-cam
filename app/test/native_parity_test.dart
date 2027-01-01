import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:retrocam/filters.dart';

/// The colour pass exists in Dart (Darkroom, fallback) and in Kotlin
/// (capture). golden/colour_pass.txt holds the pixels both must give:
/// this test checks Dart, PhotoMathTest.kt checks Kotlin. After a
/// deliberate look change, rerun with UPDATE_GOLDEN=1 set.
void main() {
  const cases = [
    (RetroFilter.classicSLR, 0.0, 0.0, 0.0, 0.0, 1.0),
    (RetroFilter.vhsLook, 0.0, 0.0, 0.0, 0.0, 1.0),
    (RetroFilter.toyMedium, 0.5, 0.0, 0.4, -0.1, 1.0),
    (RetroFilter.falseInfrared, -1.0, 0.6, -0.8, 0.2, 0.6),
    (RetroFilter.monoContrast, 0.0, 0.0, 0.0, 0.0, 0.35),
    (RetroFilter.slide35, 1.0, -1.0, 1.0, 0.2, 1.0),
  ];

  test('colour pass matches the pixels shared with the native engine', () {
    final src = img.Image(width: 32, height: 24, numChannels: 4);
    for (var y = 0; y < 24; y++) {
      for (var x = 0; x < 32; x++) {
        src.setPixelRgba(x, y, x * 8, y * 10, (x * y * 3) % 256, 255);
      }
    }
    final lines = [
      for (final (f, temp, tint, exposure, sat, lut) in cases)
        () {
          final out = processBase(src, f, tempAdjust: temp, tintAdjust: tint, exposureAdjust: exposure, saturationAdjust: sat, lutIntensity: lut);
          final look = nativeLook(f, tempAdjust: temp, tintAdjust: tint, exposureAdjust: exposure, saturationAdjust: sat, lutIntensity: lut);
          final pixels = [for (final p in out) ((p.r.toInt() << 16) | (p.g.toInt() << 8) | p.b.toInt()).toRadixString(16)].join(' ');
          final matrix = (look['matrix']! as List<double>).map((v) => v.toStringAsFixed(6)).join(',');
          return '${f.name} ${look['vignette']} ${look['grain']} ${look['seed']} ${look['scanlines']} $matrix ${look['lut']} | $pixels';
        }(),
    ];
    final golden = File('test/golden/colour_pass.txt');
    if (Platform.environment['UPDATE_GOLDEN'] == '1') golden.writeAsStringSync('${lines.join('\n')}\n');
    expect('${lines.join('\n')}\n', golden.readAsStringSync());
  });
}
