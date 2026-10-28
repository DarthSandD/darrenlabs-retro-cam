import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:retrocam/filters.dart';
import 'package:retrocam/main.dart';

void main() {
  test('video filter chain carries colour, grain, and vignette', () {
    final chain = ffmpegVideoFilter(RetroFilter.classicSLR);
    expect(chain, contains('eq='));
    expect(chain, contains('colorbalance='));
    expect(chain, contains('vignette'));
    expect(chain, contains('noise=alls=10'));
  });

  test('mono video filter is black and white through eq', () {
    final chain = ffmpegVideoFilter(RetroFilter.monoClassic);
    expect(chain, contains('saturation=0.000'));
  });

  test('vhs video filter adds scanlines', () {
    final chain = ffmpegVideoFilter(RetroFilter.vhsLook);
    expect(chain, contains('drawgrid='));
  });

  test('lut intensity 0 means no video filter effect', () {
    final chain = ffmpegVideoFilter(RetroFilter.classicSLR, lutIntensity: 0.0);
    expect(chain, contains('saturation=1.000'));
    expect(chain, contains('contrast=1.000'));
    expect(chain, isNot(contains('vignette')));
    expect(chain, isNot(contains('noise=')));
  });

  test('captured millis comes from the Camellia filename', () {
    expect(capturedMillis(File('/tmp/retro_123456789.jpg')), 123456789);
    expect(capturedMillis(File('/tmp/video_987654321.mp4')), 987654321);
  });
}
