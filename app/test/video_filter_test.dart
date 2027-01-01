import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:retrocam/filters.dart';
import 'package:retrocam/main.dart';

void main() {
  test('video filter chain carries colour, grain, and vignette', () {
    final chain = ffmpegVideoFilter(RetroFilter.classicSLR);
    expect(chain, contains('colorchannelmixer='));
    expect(chain, contains('lutrgb='));
    expect(chain, contains('vignette'));
    expect(chain, contains('noise=alls=10'));
  });

  test('mono video filter gives every channel the same mix', () {
    final chain = ffmpegVideoFilter(RetroFilter.monoClassic);
    expect(chain, contains('rr=0.2990:rg=0.5870:rb=0.1140:gr=0.2990:gg=0.5870:gb=0.1140'));
  });

  test('vhs video filter adds scanlines', () {
    expect(ffmpegVideoFilter(RetroFilter.vhsLook), contains('drawgrid='));
  });

  test('lut intensity 0 means no video filter effect', () {
    final chain = ffmpegVideoFilter(RetroFilter.vhsLook, lutIntensity: 0.0);
    expect(chain, contains('rr=1.0000:rg=0.0000:rb=0.0000'));
    expect(chain, contains("lutrgb=r='clip(val*1.0000+0.0000,0,255)'"));
    expect(chain, isNot(contains('vignette')));
    expect(chain, isNot(contains('noise=')));
    expect(chain, isNot(contains('drawgrid=')));
  });

  test('a video recorded sideways is turned upright', () {
    expect(ffmpegVideoFilter(RetroFilter.vhsLook), isNot(contains('transpose')));
    expect(ffmpegVideoFilter(RetroFilter.vhsLook, quarterTurns: 1), startsWith('transpose=clock,'));
    expect(ffmpegVideoFilter(RetroFilter.vhsLook, quarterTurns: 3), startsWith('transpose=cclock,'));
  });

  test('captured millis comes from the Camellia filename', () {
    expect(capturedMillis(File('/tmp/retro_123456789.jpg')), 123456789);
    expect(capturedMillis(File('/tmp/video_987654321.mp4')), 987654321);
  });
}
