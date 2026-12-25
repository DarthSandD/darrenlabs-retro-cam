import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// Original vintage looks. Descriptive names only, grouped the way
/// a vintage camera picker groups them. No other product's names,
/// artwork, textures, or LUTs are used here.
enum RetroFilter {
  // Vintage 135
  slide35,
  sprocketPanorama,
  classicSLR,
  pointShoot35,
  premiumCompact,
  classicRangefinder,
  expRangefinder,
  funDisposable,
  halfFrame,
  simpleDisposable,
  threeD,
  golfLens,
  streetCompact,
  everydayCompact,
  sharpCompact,
  // Vintage 120
  toyMedium,
  squareSLR88,
  mediumSLR67,
  twinLensClassic,
  // Inst collection
  instantMini,
  instantSquare,
  instantNeo,
  // Digital
  ccd2000,
  ccdTeal,
  earlyCompact,
  y2kSparkle,
  // Video looks, as photo presets in v2
  vhsLook,
  eightMm,
  dcrLook,
  sixteenMm,
  slideHolder,
  cinemaKino,
  classicSlide,
  instantClassic,
  vintageInstant,
  crossProcess,
  monoClassic,
  monoContrast,
  falseInfrared,
}

extension RetroFilterInfo on RetroFilter {
  String get category {
    switch (this) {
      case RetroFilter.slide35:
      case RetroFilter.sprocketPanorama:
      case RetroFilter.classicSLR:
      case RetroFilter.pointShoot35:
      case RetroFilter.premiumCompact:
      case RetroFilter.classicRangefinder:
      case RetroFilter.expRangefinder:
      case RetroFilter.funDisposable:
      case RetroFilter.halfFrame:
      case RetroFilter.simpleDisposable:
      case RetroFilter.threeD:
      case RetroFilter.golfLens:
      case RetroFilter.streetCompact:
      case RetroFilter.everydayCompact:
      case RetroFilter.sharpCompact:
      case RetroFilter.slideHolder:
      case RetroFilter.classicSlide:
      case RetroFilter.crossProcess:
        return 'Vintage 135';
      case RetroFilter.toyMedium:
      case RetroFilter.squareSLR88:
      case RetroFilter.mediumSLR67:
      case RetroFilter.twinLensClassic:
        return 'Vintage 120';
      case RetroFilter.instantMini:
      case RetroFilter.instantSquare:
      case RetroFilter.instantNeo:
      case RetroFilter.instantClassic:
      case RetroFilter.vintageInstant:
        return 'Inst collection';
      case RetroFilter.ccd2000:
      case RetroFilter.ccdTeal:
      case RetroFilter.earlyCompact:
      case RetroFilter.y2kSparkle:
      case RetroFilter.monoClassic:
      case RetroFilter.monoContrast:
      case RetroFilter.falseInfrared:
        return 'Digital';
      case RetroFilter.vhsLook:
      case RetroFilter.eightMm:
      case RetroFilter.dcrLook:
      case RetroFilter.sixteenMm:
      case RetroFilter.cinemaKino:
        return 'Video looks';
    }
  }

  String get label {
    switch (this) {
      case RetroFilter.slide35:
        return 'Slide 35';
      case RetroFilter.sprocketPanorama:
        return 'Sprocket Panorama';
      case RetroFilter.classicSLR:
        return 'Classic SLR';
      case RetroFilter.pointShoot35:
        return 'Point and Shoot 35';
      case RetroFilter.premiumCompact:
        return 'Premium Compact';
      case RetroFilter.classicRangefinder:
        return 'Classic Rangefinder';
      case RetroFilter.expRangefinder:
        return 'Exp Rangefinder';
      case RetroFilter.funDisposable:
        return 'Fun Disposable';
      case RetroFilter.halfFrame:
        return 'Half Frame';
      case RetroFilter.simpleDisposable:
        return 'Simple Disposable';
      case RetroFilter.threeD:
        return '3D Four Lens';
      case RetroFilter.golfLens:
        return 'Golf Multi Lens';
      case RetroFilter.streetCompact:
        return 'Street Compact';
      case RetroFilter.everydayCompact:
        return 'Everyday Compact';
      case RetroFilter.sharpCompact:
        return 'Sharp Compact';
      case RetroFilter.toyMedium:
        return 'Toy Medium Format';
      case RetroFilter.squareSLR88:
        return 'Square SLR 88';
      case RetroFilter.mediumSLR67:
        return 'Medium SLR 67';
      case RetroFilter.twinLensClassic:
        return 'Twin Lens Classic';
      case RetroFilter.instantMini:
        return 'Instant Mini';
      case RetroFilter.instantSquare:
        return 'Instant Square';
      case RetroFilter.instantNeo:
        return 'Instant Neo Classic';
      case RetroFilter.ccd2000:
        return 'CCD 2000';
      case RetroFilter.ccdTeal:
        return 'CCD Teal Street';
      case RetroFilter.earlyCompact:
        return 'Early Digital Compact';
      case RetroFilter.y2kSparkle:
        return 'Y2K Sparkle';
      case RetroFilter.vhsLook:
        return 'VHS Tape';
      case RetroFilter.eightMm:
        return '8mm Film';
      case RetroFilter.dcrLook:
        return 'DCR Camcorder';
      case RetroFilter.sixteenMm:
        return '16mm Film';
      case RetroFilter.slideHolder:
        return 'Slide Holder';
      case RetroFilter.cinemaKino:
        return 'Cinema Kino';
      case RetroFilter.classicSlide:
        return 'Classic Slide';
      case RetroFilter.instantClassic:
        return 'Instant Classic';
      case RetroFilter.vintageInstant:
        return 'Vintage Instant';
      case RetroFilter.crossProcess:
        return 'Cross Process';
      case RetroFilter.monoClassic:
        return 'Mono Classic';
      case RetroFilter.monoContrast:
        return 'Mono Contrast';
      case RetroFilter.falseInfrared:
        return 'False Infrared';
    }
  }

  FrameKind get frame => _params[this]!.frame;

  String get hint {
    switch (this) {
      case RetroFilter.slide35:
        return 'Cool, faded slide blacks';
      case RetroFilter.sprocketPanorama:
        return 'Wide panorama, sprocket bands';
      case RetroFilter.classicSLR:
        return 'Warm, gentle grain';
      case RetroFilter.pointShoot35:
        return 'Soft, near natural colour';
      case RetroFilter.premiumCompact:
        return 'Sharp, clean premium look';
      case RetroFilter.classicRangefinder:
        return 'Warm street rangefinder';
      case RetroFilter.expRangefinder:
        return 'Sharp classic rangefinder';
      case RetroFilter.funDisposable:
        return 'Bright, simple disposable';
      case RetroFilter.halfFrame:
        return 'Half frame, black divider';
      case RetroFilter.simpleDisposable:
        return 'Everyday disposable, date stamp';
      case RetroFilter.threeD:
        return 'Side by side 3D pair';
      case RetroFilter.golfLens:
        return 'Four panel multi lens grid';
      case RetroFilter.streetCompact:
        return 'Soft teal street compact';
      case RetroFilter.everydayCompact:
        return 'Casual everyday compact';
      case RetroFilter.sharpCompact:
        return 'Sharp premium compact';
      case RetroFilter.toyMedium:
        return 'Heavy vignette, lo-fi medium';
      case RetroFilter.squareSLR88:
        return 'Square, moody medium format';
      case RetroFilter.mediumSLR67:
        return 'Large negative portrait look';
      case RetroFilter.twinLensClassic:
        return 'Soft twin lens classic';
      case RetroFilter.instantMini:
        return 'Warm instant, white border';
      case RetroFilter.instantSquare:
        return 'Square instant, white border';
      case RetroFilter.instantNeo:
        return 'Neo instant, warm and soft';
      case RetroFilter.ccd2000:
        return 'Crisp, cool CCD contrast';
      case RetroFilter.ccdTeal:
        return 'Cool teal CCD street';
      case RetroFilter.earlyCompact:
        return 'Crunchy early digital';
      case RetroFilter.y2kSparkle:
        return 'Bright pastel Y2K sparkle';
      case RetroFilter.vhsLook:
        return 'VHS tracking, muted colour';
      case RetroFilter.eightMm:
        return 'Warm, grainy 8mm film';
      case RetroFilter.dcrLook:
        return 'Camcorder video look';
      case RetroFilter.sixteenMm:
        return 'Rich 16mm film grain';
      case RetroFilter.slideHolder:
        return 'Slide holder, cool and clean';
      case RetroFilter.cinemaKino:
        return 'Cinematic, rich grain';
      case RetroFilter.classicSlide:
        return 'Classic slide, soft fade';
      case RetroFilter.instantClassic:
        return 'Classic instant, warm border';
      case RetroFilter.vintageInstant:
        return 'Vintage instant, milky blacks';
      case RetroFilter.crossProcess:
        return 'Green shadows, blown highlights';
      case RetroFilter.monoClassic:
        return 'Classic black and white';
      case RetroFilter.monoContrast:
        return 'High contrast black and white';
      case RetroFilter.falseInfrared:
        return 'False colour infrared feel';
    }
  }
}

enum FrameKind { none, instant, slide, sprocket, half, threeD, golf, squareInstant }

class _Params {
  const _Params({
    required this.temp,
    required this.saturation,
    required this.contrast,
    required this.brightness,
    required this.fade,
    required this.grain,
    required this.vignette,
    this.frame = FrameKind.none,
  });
  final double temp;
  final double saturation;
  final double contrast;
  final double brightness;
  final double fade;
  final double grain;
  final double vignette;
  final FrameKind frame;
}

const Map<RetroFilter, _Params> _params = {
  RetroFilter.slide35: _Params(temp: -0.30, saturation: 0.82, contrast: 0.98, brightness: 0, fade: 0.14, grain: 7, vignette: 0.22, frame: FrameKind.slide),
  RetroFilter.sprocketPanorama: _Params(temp: 0.20, saturation: 0.95, contrast: 1.05, brightness: 0, fade: 0.05, grain: 11, vignette: 0.25, frame: FrameKind.sprocket),
  RetroFilter.classicSLR: _Params(temp: 0.35, saturation: 0.95, contrast: 1.08, brightness: 2, fade: 0.04, grain: 10, vignette: 0.28),
  RetroFilter.pointShoot35: _Params(temp: 0.10, saturation: 0.98, contrast: 1.02, brightness: 1, fade: 0.03, grain: 6, vignette: 0.20),
  RetroFilter.premiumCompact: _Params(temp: 0.05, saturation: 1.00, contrast: 1.12, brightness: 0, fade: 0.02, grain: 4, vignette: 0.18),
  RetroFilter.classicRangefinder: _Params(temp: 0.45, saturation: 0.92, contrast: 1.05, brightness: 2, fade: 0.05, grain: 9, vignette: 0.30),
  RetroFilter.expRangefinder: _Params(temp: 0.15, saturation: 0.95, contrast: 1.10, brightness: 0, fade: 0.03, grain: 7, vignette: 0.22),
  RetroFilter.funDisposable: _Params(temp: 0.25, saturation: 1.08, contrast: 1.05, brightness: 6, fade: 0.03, grain: 14, vignette: 0.30),
  RetroFilter.halfFrame: _Params(temp: 0.20, saturation: 0.95, contrast: 1.05, brightness: 0, fade: 0.04, grain: 9, vignette: 0.25, frame: FrameKind.half),
  RetroFilter.simpleDisposable: _Params(temp: 0.10, saturation: 0.92, contrast: 1.10, brightness: 10, fade: 0.03, grain: 18, vignette: 0.30),
  RetroFilter.threeD: _Params(temp: 0.15, saturation: 0.95, contrast: 1.05, brightness: 0, fade: 0.04, grain: 8, vignette: 0.25, frame: FrameKind.threeD),
  RetroFilter.golfLens: _Params(temp: 0.15, saturation: 0.95, contrast: 1.05, brightness: 0, fade: 0.04, grain: 10, vignette: 0.25, frame: FrameKind.golf),
  RetroFilter.streetCompact: _Params(temp: -0.20, saturation: 0.88, contrast: 1.05, brightness: 0, fade: 0.06, grain: 6, vignette: 0.22),
  RetroFilter.everydayCompact: _Params(temp: 0.05, saturation: 0.97, contrast: 1.00, brightness: 0, fade: 0.03, grain: 7, vignette: 0.20),
  RetroFilter.sharpCompact: _Params(temp: 0.0, saturation: 1.00, contrast: 1.15, brightness: 0, fade: 0.02, grain: 5, vignette: 0.18),
  RetroFilter.toyMedium: _Params(temp: 0.15, saturation: 0.78, contrast: 0.92, brightness: 0, fade: 0.08, grain: 9, vignette: 0.62),
  RetroFilter.squareSLR88: _Params(temp: 0.10, saturation: 0.90, contrast: 1.05, brightness: 0, fade: 0.07, grain: 8, vignette: 0.35),
  RetroFilter.mediumSLR67: _Params(temp: 0.20, saturation: 0.95, contrast: 1.08, brightness: 1, fade: 0.04, grain: 7, vignette: 0.30),
  RetroFilter.twinLensClassic: _Params(temp: 0.25, saturation: 0.88, contrast: 0.95, brightness: 1, fade: 0.08, grain: 9, vignette: 0.40),
  RetroFilter.instantMini: _Params(temp: 0.45, saturation: 0.90, contrast: 1.02, brightness: 4, fade: 0.06, grain: 8, vignette: 0.42, frame: FrameKind.instant),
  RetroFilter.instantSquare: _Params(temp: 0.40, saturation: 0.90, contrast: 1.00, brightness: 3, fade: 0.07, grain: 8, vignette: 0.40, frame: FrameKind.squareInstant),
  RetroFilter.instantNeo: _Params(temp: 0.40, saturation: 0.92, contrast: 1.02, brightness: 3, fade: 0.05, grain: 7, vignette: 0.38, frame: FrameKind.instant),
  RetroFilter.ccd2000: _Params(temp: -0.15, saturation: 1.02, contrast: 1.18, brightness: 0, fade: 0.02, grain: 5, vignette: 0.18),
  RetroFilter.ccdTeal: _Params(temp: -0.35, saturation: 0.92, contrast: 1.08, brightness: 0, fade: 0.05, grain: 6, vignette: 0.22),
  RetroFilter.earlyCompact: _Params(temp: -0.10, saturation: 0.95, contrast: 1.12, brightness: 2, fade: 0.03, grain: 12, vignette: 0.20),
  RetroFilter.y2kSparkle: _Params(temp: 0.20, saturation: 1.05, contrast: 1.00, brightness: 8, fade: 0.06, grain: 6, vignette: 0.20),
  RetroFilter.vhsLook: _Params(temp: 0.05, saturation: 0.80, contrast: 0.95, brightness: 0, fade: 0.10, grain: 14, vignette: 0.25),
  RetroFilter.eightMm: _Params(temp: 0.30, saturation: 0.90, contrast: 1.02, brightness: 0, fade: 0.08, grain: 16, vignette: 0.45),
  RetroFilter.dcrLook: _Params(temp: -0.05, saturation: 0.92, contrast: 1.05, brightness: 2, fade: 0.04, grain: 10, vignette: 0.25),
  RetroFilter.sixteenMm: _Params(temp: 0.20, saturation: 0.95, contrast: 1.08, brightness: 0, fade: 0.05, grain: 13, vignette: 0.35),
  RetroFilter.slideHolder: _Params(temp: -0.20, saturation: 0.85, contrast: 1.00, brightness: 0, fade: 0.12, grain: 6, vignette: 0.25, frame: FrameKind.slide),
  RetroFilter.cinemaKino: _Params(temp: 0.25, saturation: 0.90, contrast: 1.10, brightness: 0, fade: 0.06, grain: 12, vignette: 0.35),
  RetroFilter.classicSlide: _Params(temp: 0.0, saturation: 0.95, contrast: 1.05, brightness: 0, fade: 0.10, grain: 7, vignette: 0.25, frame: FrameKind.slide),
  RetroFilter.instantClassic: _Params(temp: 0.45, saturation: 0.92, contrast: 1.02, brightness: 3, fade: 0.05, grain: 8, vignette: 0.40, frame: FrameKind.instant),
  RetroFilter.vintageInstant: _Params(temp: 0.35, saturation: 0.85, contrast: 0.98, brightness: 0, fade: 0.10, grain: 10, vignette: 0.45, frame: FrameKind.instant),
  RetroFilter.crossProcess: _Params(temp: -0.10, saturation: 1.10, contrast: 1.15, brightness: 4, fade: 0.03, grain: 9, vignette: 0.25),
  RetroFilter.monoClassic: _Params(temp: 0.0, saturation: 0.0, contrast: 1.05, brightness: 0, fade: 0.04, grain: 8, vignette: 0.25),
  RetroFilter.monoContrast: _Params(temp: 0.0, saturation: 0.0, contrast: 1.25, brightness: 0, fade: 0.02, grain: 6, vignette: 0.25),
  RetroFilter.falseInfrared: _Params(temp: -0.50, saturation: 1.30, contrast: 1.10, brightness: 0, fade: 0.04, grain: 8, vignette: 0.25),
};

double _clamp255(double v) => v < 0 ? 0 : (v > 255 ? 255 : v);

double _grainNoise(int x, int y, int seed) {
  var h = (x * 374761393 + y * 668265263 + seed * 974634) & 0x7fffffff;
  h = (h ^ (h >> 13)) & 0x7fffffff;
  h = (h * 1274126177) & 0x7fffffff;
  return ((h % 1000) / 1000.0 - 0.5) * 2.0;
}

img.Image _colourPass(
  img.Image src,
  RetroFilter filter, {
  double tempAdjust = 0,
  double tintAdjust = 0,
  double exposureAdjust = 0,
  double saturationAdjust = 0,
  double grainScale = 1.0,
  bool grainEnabled = true,
}) {
  final p = _params[filter]!;
  final temp = p.temp + tempAdjust;
  final out = img.Image(width: src.width, height: src.height, numChannels: 4);
  final cx = src.width / 2.0;
  final cy = src.height / 2.0;
  final maxDist = math.sqrt(cx * cx + cy * cy);
  for (var y = 0; y < src.height; y++) {
    for (var x = 0; x < src.width; x++) {
      final px = src.getPixel(x, y);
      var r = px.r.toDouble();
      var g = px.g.toDouble();
      var b = px.b.toDouble();
      r += temp * 12;
      b -= temp * 12;
      // Tint: positive is magenta, negative is green.
      g -= tintAdjust * 12;
      r += tintAdjust * 6;
      b += tintAdjust * 6;
      final lum = 0.299 * r + 0.587 * g + 0.114 * b;
      final sat = (p.saturation + saturationAdjust).clamp(0.0, 2.0);
      r = lum + (r - lum) * sat;
      g = lum + (g - lum) * sat;
      b = lum + (b - lum) * sat;
      final bright = p.brightness + exposureAdjust * 20;
      r = ((r - 128) * p.contrast + 128) + bright;
      g = ((g - 128) * p.contrast + 128) + bright;
      b = ((b - 128) * p.contrast + 128) + bright;
      r = r * (1 - p.fade) + 32 * p.fade;
      g = g * (1 - p.fade) + 32 * p.fade;
      b = b * (1 - p.fade) + 32 * p.fade;
      final dx = (x - cx) / maxDist;
      final dy = (y - cy) / maxDist;
      final dist2 = dx * dx + dy * dy;
      final vig = (1 - p.vignette * dist2 * 2.2).clamp(0.35, 1.0);
      r *= vig;
      g *= vig;
      b *= vig;
      // Grain, softened for end-user output (v40): sampled in 2px
      // cells so it reads as film grain instead of digital speckle,
      // and at half strength. grainEnabled off removes it entirely,
      // grainScale halves it again when re-editing a photo that
      // already carries grain from its first pass.
      final noise = grainEnabled
          ? _grainNoise(x ~/ 2, y ~/ 2, filter.index + 1) * p.grain * 0.5 * grainScale
          : 0.0;
      r += noise;
      g += noise;
      b += noise;
      out.setPixelRgba(x, y, _clamp255(r), _clamp255(g), _clamp255(b), 255);
    }
  }
  // VHS scanlines, drawn after colour, before frames.
  if (filter == RetroFilter.vhsLook) {
    for (var y = 0; y < out.height; y += 3) {
      for (var x = 0; x < out.width; x++) {
        final px = out.getPixel(x, y);
        out.setPixelRgba(x, y, px.r * 0.88, px.g * 0.88, px.b * 0.88, 255);
      }
    }
  }
  return out;
}

img.Image _addWhiteBorder(img.Image src) {
  final border = (math.min(src.width, src.height) * 0.06).round().clamp(12, 120);
  final bottom = border * 2;
  final out = img.Image(width: src.width + border * 2, height: src.height + border + bottom, numChannels: 4);
  img.fill(out, color: img.ColorRgb8(255, 255, 255));
  img.compositeImage(out, src, dstX: border, dstY: border);
  return out;
}

img.Image _addSlideBorder(img.Image src) {
  final border = (math.min(src.width, src.height) * 0.03).round().clamp(6, 60);
  final out = img.Image(width: src.width + border * 2, height: src.height + border * 2, numChannels: 4);
  img.fill(out, color: img.ColorRgb8(0, 0, 0));
  img.compositeImage(out, src, dstX: border, dstY: border);
  return out;
}

img.Image _addHalfDivider(img.Image src) {
  final out = img.Image(width: src.width, height: src.height, numChannels: 4);
  img.compositeImage(out, src, dstX: 0, dstY: 0);
  final mid = src.width ~/ 2;
  img.fillRect(out, x1: mid - 2, y1: 0, x2: mid + 2, y2: src.height - 1, color: img.ColorRgb8(0, 0, 0));
  return out;
}

img.Image _addThreeD(img.Image src) {
  const gap = 8;
  final out = img.Image(width: src.width * 2 + gap, height: src.height, numChannels: 4);
  img.fill(out, color: img.ColorRgb8(0, 0, 0));
  img.compositeImage(out, src, dstX: 0, dstY: 0);
  img.compositeImage(out, src, dstX: src.width + gap, dstY: 0);
  return out;
}

img.Image _addGolfGrid(img.Image src) {
  final pw = src.width ~/ 2;
  final ph = src.height ~/ 2;
  final small = img.copyResize(src, width: pw, height: ph);
  const gap = 6;
  final out = img.Image(width: pw * 2 + gap, height: ph * 2 + gap, numChannels: 4);
  img.fill(out, color: img.ColorRgb8(0, 0, 0));
  img.compositeImage(out, small, dstX: 0, dstY: 0);
  img.compositeImage(out, small, dstX: pw + gap, dstY: 0);
  img.compositeImage(out, small, dstX: 0, dstY: ph + gap);
  img.compositeImage(out, small, dstX: pw + gap, dstY: ph + gap);
  return out;
}

img.Image _addSprocket(img.Image src) {
  // Wide centre crop, then black bands with drawn sprocket holes.
  final cropH = (src.width * 0.42).round().clamp(10, src.height);
  final top = (src.height - cropH) ~/ 2;
  final cropped = img.copyCrop(src, x: 0, y: top, width: src.width, height: cropH);
  final band = (cropH * 0.28).round().clamp(10, 120);
  final out = img.Image(width: src.width, height: cropH + band * 2, numChannels: 4);
  img.fill(out, color: img.ColorRgb8(0, 0, 0));
  img.compositeImage(out, cropped, dstX: 0, dstY: band);
  // Holes: white rectangles along both bands, drawn, not copied art.
  final holeW = (src.width / 14).round().clamp(8, 80);
  final holeH = (band * 0.55).round();
  for (var i = 0; i < 12; i++) {
    final x = 8 + i * (holeW + 10);
    if (x + holeW >= src.width) break;
    img.fillRect(out, x1: x, y1: (band - holeH) ~/ 2, x2: x + holeW, y2: (band - holeH) ~/ 2 + holeH, color: img.ColorRgb8(240, 240, 240));
    img.fillRect(out, x1: x, y1: band + cropH + (band - holeH) ~/ 2, x2: x + holeW, y2: band + cropH + (band - holeH) ~/ 2 + holeH, color: img.ColorRgb8(240, 240, 240));
  }
  return out;
}

img.Image _squareCrop(img.Image src) {
  final size = math.min(src.width, src.height);
  final x = (src.width - size) ~/ 2;
  final y = (src.height - size) ~/ 2;
  return img.copyCrop(src, x: x, y: y, width: size, height: size);
}

img.Image _applyFrame(img.Image src, RetroFilter filter, {bool border = true}) {
  if (!border) return src;
  final frame = _params[filter]!.frame;
  switch (frame) {
    case FrameKind.instant:
      return _addWhiteBorder(src);
    case FrameKind.squareInstant:
      return _addWhiteBorder(_squareCrop(src));
    case FrameKind.slide:
      return _addSlideBorder(src);
    case FrameKind.sprocket:
      return _addSprocket(src);
    case FrameKind.half:
      return _addHalfDivider(src);
    case FrameKind.threeD:
      return _addThreeD(src);
    case FrameKind.golf:
      return _addGolfGrid(src);
    case FrameKind.none:
      return src;
  }
}

img.Image applyFilter(
  img.Image src,
  RetroFilter filter, {
  bool dateStamp = false,
  String? dateText,
  bool whiteBorder = false,
  bool border = true,
  double tempAdjust = 0,
  double tintAdjust = 0,
  double exposureAdjust = 0,
}) {
  var result = _colourPass(src, filter, tempAdjust: tempAdjust, tintAdjust: tintAdjust, exposureAdjust: exposureAdjust);
  if (whiteBorder) {
    result = _addWhiteBorder(result);
  } else {
    result = _applyFrame(result, filter, border: border);
  }
  if (dateStamp && dateText != null && dateText.isNotEmpty) {
    _drawStamp(result, dateText);
  }
  return result;
}

void _drawStamp(img.Image image, String text) {
  final textWidth = text.length * 14;
  final sx = math.max(8, image.width - textWidth - 16);
  final sy = math.max(8, image.height - 40);
  img.drawString(image, text, font: img.arial24, x: sx, y: sy, color: img.ColorRgb8(255, 200, 60));
}

img.Image warpFisheye(img.Image src) {
  final out = img.Image(width: src.width, height: src.height, numChannels: 4);
  final cx = src.width / 2.0;
  final cy = src.height / 2.0;
  final maxR = math.sqrt(cx * cx + cy * cy);
  for (var y = 0; y < src.height; y++) {
    for (var x = 0; x < src.width; x++) {
      final dx = (x - cx) / maxR;
      final dy = (y - cy) / maxR;
      final r = math.sqrt(dx * dx + dy * dy);
      final factor = r == 0 ? 1.0 : (math.tan(r * 1.1) / r);
      final sx = (cx + dx * factor * maxR).round().clamp(0, src.width - 1);
      final sy = (cy + dy * factor * maxR).round().clamp(0, src.height - 1);
      final px = src.getPixel(sx, sy);
      out.setPixelRgba(x, y, px.r, px.g, px.b, 255);
    }
  }
  return out;
}

img.Image applyPostEffects(
  img.Image src, {
  bool lightLeak = false,
  bool dust = false,
  bool prism = false,
  bool colorFlash = false,
  bool nd = false,
  bool beauty = false,
  bool starburst = false,
}) {
  var image = src;
  if (beauty) {
    // Light 3x3 blur blended 50 percent, for skin smoothing.
    final blurred = img.Image(width: src.width, height: src.height, numChannels: 4);
    for (var y = 0; y < src.height; y++) {
      for (var x = 0; x < src.width; x++) {
        var sr = 0.0, sg = 0.0, sb = 0.0, n = 0.0;
        for (var dy = -1; dy <= 1; dy++) {
          for (var dx = -1; dx <= 1; dx++) {
            final nx = x + dx, ny = y + dy;
            if (nx < 0 || ny < 0 || nx >= src.width || ny >= src.height) continue;
            final px = src.getPixel(nx, ny);
            sr += px.r.toDouble(); sg += px.g.toDouble(); sb += px.b.toDouble(); n++;
          }
        }
        final orig = src.getPixel(x, y);
        blurred.setPixelRgba(x, y, (orig.r + sr / n) / 2, (orig.g + sg / n) / 2, (orig.b + sb / n) / 2, 255);
      }
    }
    image = blurred;
  }
  if (prism) {
    final out = img.Image(width: image.width, height: image.height, numChannels: 4);
    for (var y = 0; y < image.height; y++) {
      for (var x = 0; x < image.width; x++) {
        final a = image.getPixel(x, y);
        final left = image.getPixel((x - 18).clamp(0, image.width - 1), y);
        final right = image.getPixel((x + 18).clamp(0, image.width - 1), y);
        out.setPixelRgba(x, y, a.r * 0.6 + left.r * 0.2 + right.r * 0.2, a.g * 0.6 + left.g * 0.2 + right.g * 0.2, a.b * 0.6 + left.b * 0.2 + right.b * 0.2, 255);
      }
    }
    image = out;
  }
  if (lightLeak || dust || colorFlash || nd) {
    final out = img.Image(width: image.width, height: image.height, numChannels: 4);
    for (var y = 0; y < image.height; y++) {
      for (var x = 0; x < image.width; x++) {
        final px = image.getPixel(x, y);
        var r = px.r.toDouble(), g = px.g.toDouble(), b = px.b.toDouble();
        if (lightLeak) {
          final d1 = math.sqrt(x * x + y * y) / math.sqrt(image.width * image.width + image.height * image.height);
          final d2 = math.sqrt((image.width - x) * (image.width - x) + (image.height - y) * (image.height - y)) / math.sqrt(image.width * image.width + image.height * image.height);
          final leak = math.max(0.0, 1 - d1 * 2.2) * 45 + math.max(0.0, 1 - d2 * 2.2) * 30;
          r += leak; g += leak * 0.6; b += leak * 0.2;
        }
        if (colorFlash) {
          r += 22; g += 8; b -= 8;
        }
        if (nd) {
          r *= 0.72; g *= 0.72; b *= 0.72;
        }
        if (dust && _grainNoise(x, y, 999) > 0.985) {
          r = 255; g = 255; b = 255;
        }
        out.setPixelRgba(x, y, _clamp255(r), _clamp255(g), _clamp255(b), 255);
      }
    }
    image = out;
  }
  if (starburst) {
    final out = img.Image(width: image.width, height: image.height, numChannels: 4);
    for (var y = 0; y < image.height; y++) {
      for (var x = 0; x < image.width; x++) {
        final px = image.getPixel(x, y);
        out.setPixelRgba(x, y, px.r, px.g, px.b, 255);
      }
    }
    for (var y = 0; y < image.height; y++) {
      for (var x = 0; x < image.width; x++) {
        final px = image.getPixel(x, y);
        final lum = 0.299 * px.r + 0.587 * px.g + 0.114 * px.b;
        if (lum < 235 || x % 3 != 0 || y % 3 != 0) continue;
        final len = ((lum - 235) / 20 * 8).round().clamp(2, 12);
        for (var d = 1; d <= len; d++) {
          final add = (1 - d / (len + 1)) * 80;
          for (final pair in [
            [x + d, y],
            [x - d, y],
            [x, y + d],
            [x, y - d]
          ]) {
            final nx = pair[0], ny = pair[1];
            if (nx < 0 || ny < 0 || nx >= image.width || ny >= image.height) continue;
            final cur = out.getPixel(nx, ny);
            out.setPixelRgba(nx, ny, _clamp255(cur.r + add), _clamp255(cur.g + add), _clamp255(cur.b + add), 255);
          }
        }
      }
    }
    image = out;
  }
  return image;
}

img.Image blendImages(img.Image first, img.Image second) {
  final resized = (second.width == first.width && second.height == first.height)
      ? second
      : img.copyResize(second, width: first.width, height: first.height);
  final out = img.Image(width: first.width, height: first.height, numChannels: 4);
  for (var y = 0; y < first.height; y++) {
    for (var x = 0; x < first.width; x++) {
      final a = first.getPixel(x, y);
      final b = resized.getPixel(x, y);
      out.setPixelRgba(x, y, (a.r + b.r) / 2, (a.g + b.g) / 2, (a.b + b.b) / 2, 255);
    }
  }
  return out;
}

img.Image _processBase(
  img.Image decoded,
  RetroFilter filter, {
  double tempAdjust = 0,
  double tintAdjust = 0,
  double exposureAdjust = 0,
  double saturationAdjust = 0,
  bool fisheye = false,
  bool lightLeak = false,
  bool dust = false,
  bool prism = false,
  bool colorFlash = false,
  bool nd = false,
  bool beauty = false,
  bool starburst = false,
  double grainScale = 1.0,
  bool grainEnabled = true,
}) {
  var working = fisheye ? warpFisheye(decoded) : decoded;
  var coloured = _colourPass(working, filter, tempAdjust: tempAdjust, tintAdjust: tintAdjust, exposureAdjust: exposureAdjust, saturationAdjust: saturationAdjust, grainScale: grainScale, grainEnabled: grainEnabled);
  return applyPostEffects(coloured, lightLeak: lightLeak, dust: dust, prism: prism, colorFlash: colorFlash, nd: nd, beauty: beauty, starburst: starburst);
}

/// Centre-crop a JPEG to [aspect] (width / height) without stretching.
/// If the image already matches the aspect (within 0.01) or cannot be
/// decoded, the original bytes are returned unchanged, so a failed crop
/// never breaks a capture.
Uint8List cropToAspectBytes(Uint8List bytes, double aspect) {
  try {
    final decoded = img.decodeImage(bytes);
    if (decoded == null) return bytes;
    final imageAspect = decoded.width / decoded.height;
    if ((imageAspect - aspect).abs() < 0.01) return bytes;
    int cropW, cropH, x, y;
    if (imageAspect > aspect) {
      cropH = decoded.height;
      cropW = (decoded.height * aspect).round();
      x = (decoded.width - cropW) ~/ 2;
      y = 0;
    } else {
      cropW = decoded.width;
      cropH = (decoded.width / aspect).round();
      x = 0;
      y = (decoded.height - cropH) ~/ 2;
    }
    if (cropW < 10 || cropH < 10) return bytes;
    final cropped = img.copyCrop(decoded, x: x, y: y, width: cropW, height: cropH);
    return Uint8List.fromList(img.encodeJpg(cropped, quality: 95));
  } catch (_) {
    return bytes;
  }
}

/// GCam-style detail pass, v42: unsharp mask. A 3x3 box blur is the
/// soft version, the difference is the detail, and a fraction of it
/// is added back. On a flat area neighbours are equal, so nothing
/// changes; on an edge it lifts contrast. Amount 0.35 is the v42
/// capture default: visible at full zoom, not crunchy.
img.Image sharpenImage(img.Image src, {double amount = 0.35}) {
  if (src.width < 3 || src.height < 3 || amount <= 0) return src;
  final out = img.Image(width: src.width, height: src.height, numChannels: 4);
  for (var y = 0; y < src.height; y++) {
    for (var x = 0; x < src.width; x++) {
      var sr = 0.0, sg = 0.0, sb = 0.0, n = 0.0;
      for (var dy = -1; dy <= 1; dy++) {
        for (var dx = -1; dx <= 1; dx++) {
          final nx = x + dx, ny = y + dy;
          if (nx < 0 || ny < 0 || nx >= src.width || ny >= src.height) continue;
          final px = src.getPixel(nx, ny);
          sr += px.r.toDouble();
          sg += px.g.toDouble();
          sb += px.b.toDouble();
          n++;
        }
      }
      final orig = src.getPixel(x, y);
      out.setPixelRgba(
        x,
        y,
        _clamp255(orig.r + (orig.r - sr / n) * amount),
        _clamp255(orig.g + (orig.g - sg / n) * amount),
        _clamp255(orig.b + (orig.b - sb / n) * amount),
        255,
      );
    }
  }
  return out;
}

/// Single-frame HDR look, v42: lift shadows, tame highlights.
/// Dark pixels get a lift toward mid grey, bright pixels get a
/// small pull down. It cannot recover clipped detail the sensor
/// never recorded, that is what the 3-frame bracket is for, but it
/// gives the HDR feel on a single frame with no extra capture time.
img.Image hdrToneMap(img.Image src, {double strength = 1.0}) {
  if (strength <= 0) return src;
  final out = img.Image(width: src.width, height: src.height, numChannels: 4);
  for (var y = 0; y < src.height; y++) {
    for (var x = 0; x < src.width; x++) {
      final px = src.getPixel(x, y);
      double lift(double v) {
        if (v < 128) return v + (128 - v) * 0.18 * strength;
        if (v > 200) return v - (v - 200) * 0.12 * strength;
        return v;
      }

      out.setPixelRgba(x, y, _clamp255(lift(px.r.toDouble())), _clamp255(lift(px.g.toDouble())), _clamp255(lift(px.b.toDouble())), 255);
    }
  }
  return out;
}

/// Estimate how far [frame] is shifted from [reference], v44.
/// Hand shake between bracket frames used to ghost edges because
/// v42 merged unaligned. This searches integer shifts on a
/// luminance grid sampled every 4px, up to 24px each way, and
/// returns the shift that best matches the reference. Exposure
/// differs between bracket frames, so matching uses luminance
/// differences normalised per frame pair by their mean offset:
/// a constant brightness change does not move the best shift.
(int, int) estimateFrameShift(img.Image reference, img.Image frame) {
  const step = 4;
  const maxShift = 24;
  final w = math.min(reference.width, frame.width);
  final h = math.min(reference.height, frame.height);
  if (w < 32 || h < 32) return (0, 0);
  double lum(img.Image image, int x, int y) {
    final px = image.getPixel(x, y);
    return 0.299 * px.r + 0.587 * px.g + 0.114 * px.b;
  }

  var bestDx = 0;
  var bestDy = 0;
  var bestScore = double.infinity;
  for (var dy = -maxShift; dy <= maxShift; dy += step) {
    for (var dx = -maxShift; dx <= maxShift; dx += step) {
      var sum = 0.0;
      var sumSq = 0.0;
      var n = 0;
      for (var y = maxShift; y < h - maxShift; y += step * 2) {
        for (var x = maxShift; x < w - maxShift; x += step * 2) {
          final diff = lum(frame, x + dx, y + dy) - lum(reference, x, y);
          sum += diff;
          sumSq += diff * diff;
          n++;
        }
      }
      if (n == 0) continue;
      // Variance of the difference: exposure offset shifts the
      // mean, misalignment raises the variance.
      final score = sumSq / n - (sum / n) * (sum / n);
      if (score < bestScore) {
        bestScore = score;
        bestDx = dx;
        bestDy = dy;
      }
    }
  }
  return (bestDx, bestDy);
}

/// Exposure fusion for bracketed HDR, v42, aligned in v44. Per
/// pixel, each frame is weighted by how well exposed it is (a
/// Gaussian around mid grey) times its saturation, so shadows
/// come mostly from the bright frame and highlights mostly from
/// the dark frame. Each frame is first aligned to the middle
/// frame by estimateFrameShift, so hand shake no longer ghosts
/// static edges. Moving subjects can still ghost, that needs
/// deghosting, a later step.
img.Image mergeHdrFrames(List<img.Image> frames) {
  if (frames.isEmpty) throw ArgumentError('Need at least one frame');
  if (frames.length == 1) return frames.first;
  final w = frames.map((f) => f.width).reduce((a, b) => a < b ? a : b);
  final h = frames.map((f) => f.height).reduce((a, b) => a < b ? a : b);
  final resized = frames.map((f) => (f.width == w && f.height == h) ? f : img.copyResize(f, width: w, height: h)).toList();
  final reference = resized[resized.length ~/ 2];
  final shifts = resized.map((f) => identical(f, reference) ? (0, 0) : estimateFrameShift(reference, f)).toList();
  final out = img.Image(width: w, height: h, numChannels: 4);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      var sr = 0.0, sg = 0.0, sb = 0.0, sw = 0.0;
      for (var i = 0; i < resized.length; i++) {
        final f = resized[i];
        final sx = x + shifts[i].$1;
        final sy = y + shifts[i].$2;
        if (sx < 0 || sy < 0 || sx >= w || sy >= h) continue;
        final px = f.getPixel(sx, sy);
        final lum = (0.299 * px.r + 0.587 * px.g + 0.114 * px.b) / 255.0;
        final exposed = math.exp(-math.pow(lum - 0.5, 2) / (2 * 0.2 * 0.2));
        final sat = (math.max(px.r, math.max(px.g, px.b)) - math.min(px.r, math.min(px.g, px.b))) / 255.0;
        final weight = exposed * (0.5 + sat);
        sr += px.r * weight;
        sg += px.g * weight;
        sb += px.b * weight;
        sw += weight;
      }
      if (sw <= 0) {
        final px = resized[resized.length ~/ 2].getPixel(x, y);
        out.setPixelRgba(x, y, px.r, px.g, px.b, 255);
      } else {
        out.setPixelRgba(x, y, _clamp255(sr / sw), _clamp255(sg / sw), _clamp255(sb / sw), 255);
      }
    }
  }
  return out;
}

/// Decode bracket JPEGs, merge them, re-encode. Returns the middle
/// frame unchanged when only one frame decodes, so a failed bracket
/// never loses the shot.
Uint8List mergeHdrBracketBytes(List<Uint8List> bracketBytes) {
  final frames = <img.Image>[];
  for (final b in bracketBytes) {
    final decoded = img.decodeImage(b);
    if (decoded != null) frames.add(decoded);
  }
  if (frames.isEmpty) throw ArgumentError('Could not decode HDR bracket');
  if (frames.length == 1) return bracketBytes.first;
  return Uint8List.fromList(img.encodeJpg(mergeHdrFrames(frames), quality: 95));
}

/// HDR look plus sharpening on already-processed bytes, v43. This is
/// the Dart fallback for the native Kotlin enhance pass in
/// MainActivity.kt: same tone curve, same unsharp amount, so a
/// photo looks the same whichever engine ran. Capture tries native
/// first because Kotlin pixel loops on a background thread are far
/// faster than Dart per-pixel loops, and falls back here when the
/// native channel is unavailable.
Uint8List enhancePhotoBytes(Uint8List bytes, {double amount = 0.35, double strength = 1.0}) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) throw ArgumentError('Could not decode photo to enhance');
  final enhanced = sharpenImage(hdrToneMap(decoded, strength: strength), amount: amount);
  return Uint8List.fromList(img.encodeJpg(enhanced, quality: 95));
}

Uint8List processPhotoBytes(
  Uint8List bytes,
  RetroFilter filter, {
  bool dateStamp = false,
  String? dateText,
  Uint8List? doubleExposureBytes,
  double tempAdjust = 0,
  double tintAdjust = 0,
  double exposureAdjust = 0,
  double saturationAdjust = 0,
  double lutIntensity = 1.0,
  bool fisheye = false,
  bool lightLeak = false,
  bool dust = false,
  bool prism = false,
  bool colorFlash = false,
  bool nd = false,
  bool beauty = false,
  bool starburst = false,
  double grainScale = 1.0,
  bool grainEnabled = true,
  double? cropAspect,
  bool hdrLook = false,
  bool sharpen = false,
  double sharpenAmount = 0.35,
}) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) {
    throw ArgumentError('Could not decode photo');
  }
  // Bound max-preset captures: a 50MP frame would hand the per-pixel
  // pipeline tens of millions of pixels. Cap the longest edge to
  // 4000px in memory, same bound as capImageBytes, before colour.
  var decodedCapped = decoded;
  if (decoded.width > 4000 || decoded.height > 4000) {
    decodedCapped = decoded.width >= decoded.height ? img.copyResize(decoded, width: 4000) : img.copyResize(decoded, height: 4000);
  }
  final decodedFinal = decodedCapped;
  // Centre-crop in memory before the colour pass: cropping here
  // keeps capture to a single decode/encode cycle. The old path
  // cropped to JPEG first (quality 95) and then processed and
  // re-encoded (quality 92), so every capture paid two lossy
  // generations before it was saved.
  var source = decodedFinal;
  if (cropAspect != null) {
    final imageAspect = decodedFinal.width / decodedFinal.height;
    if ((imageAspect - cropAspect).abs() >= 0.01) {
      int cropW, cropH, x, y;
      if (imageAspect > cropAspect) {
        cropH = decodedFinal.height;
        cropW = (decodedFinal.height * cropAspect).round();
        x = (decodedFinal.width - cropW) ~/ 2;
        y = 0;
      } else {
        cropW = decodedFinal.width;
        cropH = (decodedFinal.width / cropAspect).round();
        x = 0;
        y = (decodedFinal.height - cropH) ~/ 2;
      }
      if (cropW >= 10 && cropH >= 10) {
        source = img.copyCrop(decodedFinal, x: x, y: y, width: cropW, height: cropH);
      }
    }
  }
  var processed = _processBase(source, filter, tempAdjust: tempAdjust, tintAdjust: tintAdjust, exposureAdjust: exposureAdjust, saturationAdjust: saturationAdjust, fisheye: fisheye, lightLeak: lightLeak, dust: dust, prism: prism, colorFlash: colorFlash, nd: nd, beauty: beauty, starburst: starburst, grainScale: grainScale, grainEnabled: grainEnabled);
  if (hdrLook) processed = hdrToneMap(processed);
  if (doubleExposureBytes != null) {
    final second = img.decodeImage(doubleExposureBytes);
    if (second != null) {
      final secondBase = _processBase(second, filter, tempAdjust: tempAdjust, tintAdjust: tintAdjust, exposureAdjust: exposureAdjust, saturationAdjust: saturationAdjust, fisheye: fisheye, lightLeak: lightLeak, dust: dust, prism: prism, colorFlash: colorFlash, nd: nd, beauty: beauty, starburst: starburst, grainScale: grainScale, grainEnabled: grainEnabled);
      processed = blendImages(processed, secondBase);
    }
  }
  if (lutIntensity < 1.0) {
    final original = (source.width == processed.width && source.height == processed.height)
        ? source
        : img.copyResize(source, width: processed.width, height: processed.height);
    final blended = img.Image(width: processed.width, height: processed.height, numChannels: 4);
    for (var y = 0; y < processed.height; y++) {
      for (var x = 0; x < processed.width; x++) {
        final a = processed.getPixel(x, y);
        final b = original.getPixel(x, y);
        blended.setPixelRgba(x, y, a.r * lutIntensity + b.r * (1 - lutIntensity), a.g * lutIntensity + b.g * (1 - lutIntensity), a.b * lutIntensity + b.b * (1 - lutIntensity), 255);
      }
    }
    processed = blended;
  }
  if (sharpen) processed = sharpenImage(processed, amount: sharpenAmount);
  processed = _applyFrame(processed, filter);
  if (dateStamp && dateText != null && dateText.isNotEmpty) {
    _drawStamp(processed, dateText);
  }
  return Uint8List.fromList(img.encodeJpg(processed, quality: 95));
}

Uint8List makeCollage(List<Uint8List> photos) {
  if (photos.isEmpty) {
    throw ArgumentError('Need at least one photo for a collage');
  }
  final decoded = photos.map((b) {
    final image = img.decodeImage(b);
    if (image == null) throw ArgumentError('Could not decode photo');
    return image;
  }).toList();
  final pw = decoded.map((i) => i.width).reduce((a, b) => a < b ? a : b);
  final ph = decoded.map((i) => i.height).reduce((a, b) => a < b ? a : b);
  const cols = 2;
  final rows = (decoded.length + cols - 1) ~/ cols;
  const gap = 6;
  final out = img.Image(width: pw * cols + gap * (cols - 1), height: ph * rows + gap * (rows - 1), numChannels: 4);
  img.fill(out, color: img.ColorRgb8(0, 0, 0));
  for (var i = 0; i < decoded.length; i++) {
    final small = img.copyResize(decoded[i], width: pw, height: ph);
    final col = i % cols;
    final row = i ~/ cols;
    img.compositeImage(out, small, dstX: col * (pw + gap), dstY: row * (ph + gap));
  }
  return Uint8List.fromList(img.encodeJpg(out, quality: 92));
}

String todayStamp(DateTime now) {
  final y = now.year.toString().padLeft(4, '0');
  final m = now.month.toString().padLeft(2, '0');
  final d = now.day.toString().padLeft(2, '0');
  return '$y.$m.$d';
}


/// Live preview colour matrix, approximating _colourPass without grain,
/// vignette, scanlines, or frames. Grain and frames are still applied on
/// capture and in Darkroom, where the full image is processed. The matrix
/// is GPU-accelerated in Flutter, so tapping a filter in the picker changes
/// the live viewfinder immediately instead of waiting for a full process.
List<double> livePreviewMatrix(
  RetroFilter filter, {
  double tempAdjust = 0,
  double tintAdjust = 0,
  double exposureAdjust = 0,
  double saturationAdjust = 0,
  double lutIntensity = 1.0,
}) {
  final params = _params[filter]!;
  final temp = params.temp + tempAdjust;
  final sat = (params.saturation + saturationAdjust).clamp(0.0, 2.0);
  final bright = params.brightness + exposureAdjust * 20;
  // Identity 4x5 matrix.
  List<double> m = [1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 1, 0];
  List<double> apply(List<double> next) {
    // out = next * m, for 4x5 colour matrices.
    final out = List<double>.filled(20, 0);
    for (var i = 0; i < 4; i++) {
      for (var j = 0; j < 4; j++) {
        var sum = 0.0;
        for (var k = 0; k < 4; k++) {
          sum += next[i * 5 + k] * m[k * 5 + j];
        }
        out[i * 5 + j] = sum;
      }
      var off = next[i * 5 + 4];
      for (var k = 0; k < 4; k++) {
        off += next[i * 5 + k] * m[k * 5 + 4];
      }
      out[i * 5 + 4] = off;
    }
    return out;
  }

  // 1. Temperature and tint, as additive offsets.
  m = apply([1, 0, 0, 0, temp * 12 + tintAdjust * 6, 0, 1, 0, 0, -tintAdjust * 12, 0, 0, 1, 0, -temp * 12 + tintAdjust * 6, 0, 0, 0, 1, 0]);
  // 2. Saturation around luminance.
  const lumR = 0.299, lumG = 0.587, lumB = 0.114;
  final inv = 1 - sat;
  m = apply([
    lumR * inv + sat, lumG * inv, lumB * inv, 0, 0,
    lumR * inv, lumG * inv + sat, lumB * inv, 0, 0,
    lumR * inv, lumG * inv, lumB * inv + sat, 0, 0,
    0, 0, 0, 1, 0,
  ]);
  // 3. Contrast and brightness: (v - 128) * contrast + 128 + bright.
  final c = params.contrast;
  final off = 128 * (1 - c) + bright;
  m = apply([c, 0, 0, 0, off, 0, c, 0, 0, off, 0, 0, c, 0, off, 0, 0, 0, 1, 0]);
  // 4. Fade toward 32 grey.
  final f = params.fade;
  final fadeOff = 32 * f;
  final fadeScale = 1 - f;
  m = apply([fadeScale, 0, 0, 0, fadeOff, 0, fadeScale, 0, 0, fadeOff, 0, 0, fadeScale, 0, fadeOff, 0, 0, 0, 1, 0]);
  // 5. LUT intensity: blend the processed matrix with identity.
  final lut = lutIntensity.clamp(0.0, 1.0);
  if (lut < 1.0) {
    final blended = List<double>.filled(20, 0);
    for (var i = 0; i < 20; i++) {
      final identity = (i % 6 == 0 && i < 16) ? 1.0 : 0.0;
      blended[i] = m[i] * lut + identity * (1 - lut);
    }
    m = blended;
  }
  return m;
}

/// FFmpeg filter chain for recorded video, approximating _colourPass
/// with the same per-filter parameters, so a video saved in Video mode
/// looks like the filtered live preview instead of raw camera output.
/// This is an approximation, not a pixel-identical copy of the photo
/// path: it has no per-pixel grain seed, no frame borders, and no
/// Darkroom post effects (light leak, dust, prism, fisheye, starburst).
/// LUT intensity scales every effect toward the original, so 0 means
/// no filter and 1 means the full filter. Grain and vignette are
/// included, VHS gets horizontal scanlines, mono filters get
/// saturation 0 through eq. Used only to build the ffmpeg -vf string;
/// it never runs ffmpeg itself, so it is safe to unit test.
String ffmpegVideoFilter(
  RetroFilter filter, {
  double tempAdjust = 0,
  double tintAdjust = 0,
  double exposureAdjust = 0,
  double saturationAdjust = 0,
  double lutIntensity = 1.0,
}) {
  final params = _params[filter]!;
  final lut = lutIntensity.clamp(0.0, 1.0);
  final sat = (1 + (params.saturation + saturationAdjust - 1) * lut).clamp(0.0, 2.0);
  // Fade pulls values toward mid grey: model it as a contrast pull
  // toward 1 plus a small brightness lift toward 32/255.
  final fade = params.fade * lut;
  final contrast = (1 + (params.contrast - 1) * lut) * (1 - fade);
  final bright = ((params.brightness + exposureAdjust * 20) * lut + fade * 32) / 255;
  final temp = (params.temp + tempAdjust) * lut;
  final tint = tintAdjust * lut;
  String num(double v) => v.toStringAsFixed(3);
  final parts = <String>[
    'eq=brightness=${num(bright.clamp(-1.0, 1.0))}:contrast=${num(contrast.clamp(0.0, 2.0))}:saturation=${num(sat)}',
    'colorbalance=rs=${num((temp * 0.08 + tint * 0.03).clamp(-1.0, 1.0))}:gs=${num((-tint * 0.06).clamp(-1.0, 1.0))}:bs=${num((-temp * 0.08 + tint * 0.03).clamp(-1.0, 1.0))}',
  ];
  if (params.vignette * lut >= 0.18) {
    parts.add('vignette');
  }
  final grain = (params.grain * lut).round();
  if (grain >= 1) {
    parts.add('noise=alls=$grain:allf=t');
  }
  if (filter == RetroFilter.vhsLook) {
    parts.add('drawgrid=x=0:y=0:w=iw:h=3:t=1:c=black@0.15');
  }
  return parts.join(',');
}
