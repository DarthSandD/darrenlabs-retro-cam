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

/// How much bigger a photo is than its 720px Darkroom preview. Sizes
/// that were fixed pixel counts (stamp, prism, dividers, scanlines)
/// multiply by this, so the saved photo matches the preview instead
/// of shrinking those details to almost nothing at 12 megapixels.
/// Same rule as PhotoMath.detailScale in Kotlin.
int detailScale(int width, int height) => math.max(1, (math.min(width, height) / 720).round());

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
    final scan = detailScale(out.width, out.height);
    for (var y = 0; y < out.height; y++) {
      if (y % (3 * scan) >= scan) continue;
      for (var x = 0; x < out.width; x++) {
        final px = out.getPixel(x, y);
        out.setPixelRgba(x, y, px.r * 0.88, px.g * 0.88, px.b * 0.88, 255);
      }
    }
  }
  return out;
}

img.Image _addWhiteBorder(img.Image src) {
  final border = (math.min(src.width, src.height) * 0.06).round().clamp(12, 1 << 20);
  final bottom = border * 2;
  final out = img.Image(width: src.width + border * 2, height: src.height + border + bottom, numChannels: 4);
  img.fill(out, color: img.ColorRgb8(255, 255, 255));
  img.compositeImage(out, src, dstX: border, dstY: border);
  return out;
}

img.Image _addSlideBorder(img.Image src) {
  final border = (math.min(src.width, src.height) * 0.03).round().clamp(6, 1 << 20);
  final out = img.Image(width: src.width + border * 2, height: src.height + border * 2, numChannels: 4);
  img.fill(out, color: img.ColorRgb8(0, 0, 0));
  img.compositeImage(out, src, dstX: border, dstY: border);
  return out;
}

img.Image _addHalfDivider(img.Image src) {
  final out = img.Image(width: src.width, height: src.height, numChannels: 4);
  img.compositeImage(out, src, dstX: 0, dstY: 0);
  final mid = src.width ~/ 2;
  final half = 2 * detailScale(src.width, src.height);
  img.fillRect(out, x1: mid - half, y1: 0, x2: mid + half, y2: src.height - 1, color: img.ColorRgb8(0, 0, 0));
  return out;
}

img.Image _addThreeD(img.Image src) {
  final gap = 8 * detailScale(src.width, src.height);
  final out = img.Image(width: src.width * 2 + gap, height: src.height, numChannels: 4);
  img.fill(out, color: img.ColorRgb8(0, 0, 0));
  img.compositeImage(out, src, dstX: 0, dstY: 0);
  img.compositeImage(out, src, dstX: src.width + gap, dstY: 0);
  return out;
}

img.Image _addGolfGrid(img.Image src) {
  final pw = src.width ~/ 2;
  final ph = src.height ~/ 2;
  final small = img.copyResize(src, width: pw, height: ph, interpolation: img.Interpolation.average);
  final gap = 6 * detailScale(src.width, src.height);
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
  final band = (cropH * 0.28).round().clamp(10, 1 << 20);
  final out = img.Image(width: src.width, height: cropH + band * 2, numChannels: 4);
  img.fill(out, color: img.ColorRgb8(0, 0, 0));
  img.compositeImage(out, cropped, dstX: 0, dstY: band);
  // Holes: white rectangles along both bands, drawn, not copied art.
  // Twelve holes spread over the full width: fixed 80px holes used
  // to stop a third of the way across a full-size photo.
  final step = src.width / 12;
  final holeW = (step * 0.8).round();
  final holeH = (band * 0.55).round();
  for (var i = 0; i < 12; i++) {
    final x = (step * i + step * 0.1).round();
    for (final y in [(band - holeH) ~/ 2, band + cropH + (band - holeH) ~/ 2]) {
      img.fillRect(out, x1: x, y1: y, x2: x + holeW, y2: y + holeH, color: img.ColorRgb8(240, 240, 240));
    }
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
  final scale = detailScale(image.width, image.height);
  final textWidth = text.length * 14;
  var stamp = img.Image(width: textWidth, height: 30, numChannels: 4);
  img.drawString(stamp, text, font: img.arial24, x: 0, y: 0, color: img.ColorRgb8(255, 200, 60));
  if (scale > 1) {
    stamp = img.copyResize(stamp, width: textWidth * scale, interpolation: img.Interpolation.linear);
  }
  final sx = math.max(8, image.width - (textWidth + 16) * scale);
  final sy = math.max(8, image.height - 40 * scale);
  img.compositeImage(image, stamp, dstX: sx, dstY: sy);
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
  final scale = detailScale(src.width, src.height);
  if (beauty) {
    // Light 9-tap blur blended 50 percent, for skin smoothing. The
    // taps spread with photo size: neighbouring pixels at full
    // resolution are nearly equal, so a fixed 3x3 did nothing there.
    final blurred = img.Image(width: src.width, height: src.height, numChannels: 4);
    for (var y = 0; y < src.height; y++) {
      for (var x = 0; x < src.width; x++) {
        var sr = 0.0, sg = 0.0, sb = 0.0, n = 0.0;
        for (var dy = -1; dy <= 1; dy++) {
          for (var dx = -1; dx <= 1; dx++) {
            final nx = x + dx * scale, ny = y + dy * scale;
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
        final left = image.getPixel((x - 18 * scale).clamp(0, image.width - 1), y);
        final right = image.getPixel((x + 18 * scale).clamp(0, image.width - 1), y);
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
        if (dust && _grainNoise(x ~/ scale, y ~/ scale, 999) > 0.985) {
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
        final len = ((lum - 235) / 20 * 8).round().clamp(2, 12) * scale;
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

/// Resize to fill exactly [width] x [height] with a centre crop, so a
/// photo of another shape is trimmed instead of squashed.
img.Image _coverResize(img.Image src, int width, int height) {
  if (src.width == width && src.height == height) return src;
  final cropped = _cropToAspect(src, width / height);
  return img.copyResize(cropped, width: width, height: height, interpolation: img.Interpolation.average);
}

img.Image _cropToAspect(img.Image src, double aspect) {
  final current = src.width / src.height;
  if ((current - aspect).abs() < 0.01) return src;
  final cropW = current > aspect ? (src.height * aspect).round() : src.width;
  final cropH = current > aspect ? src.height : (src.width / aspect).round();
  if (cropW < 10 || cropH < 10) return src;
  return img.copyCrop(src, x: (src.width - cropW) ~/ 2, y: (src.height - cropH) ~/ 2, width: cropW, height: cropH);
}

img.Image blendImages(img.Image first, img.Image second) {
  final resized = (second.width == first.width && second.height == first.height)
      ? second
      : _coverResize(second, first.width, first.height);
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

/// The film look and effects on a decoded photo, without frame, stamp,
/// or encoding. Public so the parity test can compare exact pixels
/// with the native engine.
img.Image processBase(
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
  double lutIntensity = 1.0,
}) {
  final working = fisheye ? warpFisheye(decoded) : decoded;
  final coloured = _colourPass(working, filter, tempAdjust: tempAdjust, tintAdjust: tintAdjust, exposureAdjust: exposureAdjust, saturationAdjust: saturationAdjust, grainScale: grainScale, grainEnabled: grainEnabled);
  // LUT strength fades the film look only. It used to blend the whole
  // result with the untouched photo, which doubled the picture when
  // fisheye was on and hid every other effect at low strength.
  if (lutIntensity < 1.0) {
    for (var y = 0; y < coloured.height; y++) {
      for (var x = 0; x < coloured.width; x++) {
        final a = coloured.getPixel(x, y);
        final b = working.getPixel(x, y);
        coloured.setPixelRgba(x, y, a.r * lutIntensity + b.r * (1 - lutIntensity), a.g * lutIntensity + b.g * (1 - lutIntensity), a.b * lutIntensity + b.b * (1 - lutIntensity), 255);
      }
    }
  }
  return applyPostEffects(coloured, lightLeak: lightLeak, dust: dust, prism: prism, colorFlash: colorFlash, nd: nd, beauty: beauty, starburst: starburst);
}

/// Detail pass: unsharp mask on luminance. The difference between a
/// pixel and its 3x3 average is the detail, and a fraction of it is
/// added back. Differences under 3 levels are mostly noise and fade
/// out, so flat sky and skin stay clean. The native engine does the
/// same in PhotoMath.kt.
img.Image sharpenImage(img.Image src, {double amount = 0.35}) {
  if (src.width < 3 || src.height < 3 || amount <= 0) return src;
  final w = src.width, h = src.height;
  final lum = Float32List(w * h);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final px = src.getPixel(x, y);
      lum[y * w + x] = 0.299 * px.r + 0.587 * px.g + 0.114 * px.b;
    }
  }
  final out = img.Image(width: w, height: h, numChannels: 4);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      var sum = 0.0;
      var n = 0;
      for (var ny = math.max(0, y - 1); ny <= math.min(h - 1, y + 1); ny++) {
        for (var nx = math.max(0, x - 1); nx <= math.min(w - 1, x + 1); nx++) {
          sum += lum[ny * w + nx];
          n++;
        }
      }
      final d = lum[y * w + x] - sum / n;
      final add = amount * d * math.min(1.0, d.abs() / 3);
      final px = src.getPixel(x, y);
      out.setPixelRgba(x, y, _clamp255(px.r + add), _clamp255(px.g + add), _clamp255(px.b + add), 255);
    }
  }
  return out;
}

/// Shadow lift and highlight shaping, 0..255. Black stays 0 and white
/// stays 255: the first version lifted pure black to 23 and pulled
/// white to 248 on every photo, which read as haze next to a stock
/// camera. Same curve as toneCurve in PhotoMath.kt.
double hdrToneCurve(double v, {double strength = 1.0}) {
  if (strength <= 0) return v;
  if (v < 128) {
    final u = 1 - v / 128;
    return v + 0.6 * strength * v * u * u;
  }
  if (v > 200) {
    final t = (v - 200) / 55;
    return v - 8 * strength * t * (1 - t);
  }
  return v;
}

/// Single-frame HDR look: lift shadows, shape highlights. It cannot
/// recover detail the sensor clipped, that is what the extra HDR
/// frames in the native engine are for.
img.Image hdrToneMap(img.Image src, {double strength = 1.0}) {
  if (strength <= 0) return src;
  final curve = [for (var i = 0; i < 256; i++) _clamp255(hdrToneCurve(i.toDouble(), strength: strength)).round()];
  final out = img.Image(width: src.width, height: src.height, numChannels: 4);
  for (var y = 0; y < src.height; y++) {
    for (var x = 0; x < src.width; x++) {
      final px = src.getPixel(x, y);
      out.setPixelRgba(x, y, curve[px.r.toInt()], curve[px.g.toInt()], curve[px.b.toInt()], 255);
    }
  }
  return out;
}

/// What the native engine needs to know about a filter, ready for the
/// method channel. The colour matrix is the live preview matrix, so
/// viewfinder, native photo, and Dart fallback share one set of
/// numbers and Kotlin never holds a second copy of the filter table.
Map<String, Object> nativeLook(
  RetroFilter filter, {
  double tempAdjust = 0,
  double tintAdjust = 0,
  double exposureAdjust = 0,
  double saturationAdjust = 0,
  double lutIntensity = 1.0,
  bool grainEnabled = true,
}) {
  final p = _params[filter]!;
  return {
    'matrix': livePreviewMatrix(filter, tempAdjust: tempAdjust, tintAdjust: tintAdjust, exposureAdjust: exposureAdjust, saturationAdjust: saturationAdjust),
    'vignette': p.vignette,
    'grain': grainEnabled ? p.grain * 0.5 : 0.0,
    'seed': filter.index + 1,
    'scanlines': filter == RetroFilter.vhsLook,
    'lut': lutIntensity.clamp(0.0, 1.0),
    'frame': p.frame.name,
  };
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
  int quarterTurns = 0,
  bool hdrLook = false,
  bool sharpen = false,
  double sharpenAmount = 0.35,
}) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) {
    throw ArgumentError('Could not decode photo');
  }
  // Bound very large frames: cap the longest edge to 4000px, same
  // bound as capImageBytes, before the per-pixel passes.
  var source = decoded;
  if (source.width > 4000 || source.height > 4000) {
    source = source.width >= source.height
        ? img.copyResize(source, width: 4000, interpolation: img.Interpolation.average)
        : img.copyResize(source, height: 4000, interpolation: img.Interpolation.average);
  }
  // Crop in memory, in the upright viewfinder, then turn a photo that
  // was taken with the phone held sideways.
  if (cropAspect != null) source = _cropToAspect(source, cropAspect);
  if (quarterTurns % 4 != 0) source = img.copyRotate(source, angle: 90 * (quarterTurns % 4));
  // Detail work runs on the clean photo, before the film look. It
  // used to run last, where it sharpened the grain and turned white
  // instant borders grey.
  if (hdrLook) source = hdrToneMap(source);
  if (sharpen) source = sharpenImage(source, amount: sharpenAmount);
  var processed = processBase(source, filter, tempAdjust: tempAdjust, tintAdjust: tintAdjust, exposureAdjust: exposureAdjust, saturationAdjust: saturationAdjust, fisheye: fisheye, lightLeak: lightLeak, dust: dust, prism: prism, colorFlash: colorFlash, nd: nd, beauty: beauty, starburst: starburst, grainScale: grainScale, grainEnabled: grainEnabled, lutIntensity: lutIntensity);
  if (doubleExposureBytes != null) {
    final second = img.decodeImage(doubleExposureBytes);
    if (second != null) {
      final secondBase = processBase(second, filter, tempAdjust: tempAdjust, tintAdjust: tintAdjust, exposureAdjust: exposureAdjust, saturationAdjust: saturationAdjust, fisheye: fisheye, lightLeak: lightLeak, dust: dust, prism: prism, colorFlash: colorFlash, nd: nd, beauty: beauty, starburst: starburst, grainScale: grainScale, grainEnabled: grainEnabled, lutIntensity: lutIntensity);
      processed = blendImages(processed, secondBase);
    }
  }
  processed = _applyFrame(processed, filter);
  if (dateStamp && dateText != null && dateText.isNotEmpty) {
    _drawStamp(processed, dateText);
  }
  return Uint8List.fromList(img.encodeJpg(processed, quality: 95));
}

/// Two-column collage. Every cell has the same size and photos are
/// centre-cropped to fill it, never stretched. The output stays under
/// about 24 megapixels and photos are decoded one at a time, so a
/// collage of many full-size photos cannot run the app out of memory.
Uint8List makeCollage(List<Uint8List> photos) {
  if (photos.isEmpty) {
    throw ArgumentError('Need at least one photo for a collage');
  }
  var pw = 1 << 30, ph = 1 << 30;
  for (final bytes in photos) {
    final info = img.findDecoderForData(bytes)?.startDecode(bytes);
    if (info == null) throw ArgumentError('Could not decode photo');
    pw = math.min(pw, info.width);
    ph = math.min(ph, info.height);
  }
  const cols = 2;
  final rows = (photos.length + cols - 1) ~/ cols;
  final pixels = pw * cols * ph * rows;
  const maxPixels = 24000000;
  if (pixels > maxPixels) {
    final shrink = math.sqrt(maxPixels / pixels);
    pw = math.max(1, (pw * shrink).floor());
    ph = math.max(1, (ph * shrink).floor());
  }
  const gap = 6;
  final out = img.Image(width: pw * cols + gap * (cols - 1), height: ph * rows + gap * (rows - 1), numChannels: 4);
  img.fill(out, color: img.ColorRgb8(0, 0, 0));
  for (var i = 0; i < photos.length; i++) {
    final decoded = img.decodeImage(photos[i]);
    if (decoded == null) throw ArgumentError('Could not decode photo');
    img.compositeImage(out, _coverResize(decoded, pw, ph), dstX: (i % cols) * (pw + gap), dstY: (i ~/ cols) * (ph + gap));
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

/// FFmpeg filter chain for recorded video. The colour is the live
/// preview matrix, split into the two steps ffmpeg can run: a channel
/// mix, then a gain and offset per channel. The chain used to go
/// through eq and colorbalance, which brightened every faded filter
/// and barely applied temperature, so a saved video did not match its
/// own preview. Grain, vignette, and VHS scanlines are added on top.
/// Videos get no frame borders and no Darkroom effects. Only builds
/// the -vf string, it never runs ffmpeg itself.
/// [quarterTurns] turns a video recorded with the phone held sideways.
String ffmpegVideoFilter(
  RetroFilter filter, {
  double tempAdjust = 0,
  double tintAdjust = 0,
  double exposureAdjust = 0,
  double saturationAdjust = 0,
  double lutIntensity = 1.0,
  int quarterTurns = 0,
  bool grainEnabled = true,
}) {
  final params = _params[filter]!;
  final lut = lutIntensity.clamp(0.0, 1.0);
  final m = livePreviewMatrix(filter, tempAdjust: tempAdjust, tintAdjust: tintAdjust, exposureAdjust: exposureAdjust, saturationAdjust: saturationAdjust, lutIntensity: lut);
  // Every row of the matrix has the same sum, the overall gain. With
  // that divided out, the mix keeps grey as grey and cannot clip it.
  final gain = m[0] + m[1] + m[2];
  String num(double v) => v.toStringAsFixed(4);
  final turns = quarterTurns % 4;
  final grain = grainEnabled ? (params.grain * lut).round() : 0;
  return [
    if (turns == 1) 'transpose=clock',
    if (turns == 2) 'hflip,vflip',
    if (turns == 3) 'transpose=cclock',
    'format=gbrp',
    'colorchannelmixer=rr=${num(m[0] / gain)}:rg=${num(m[1] / gain)}:rb=${num(m[2] / gain)}'
        ':gr=${num(m[5] / gain)}:gg=${num(m[6] / gain)}:gb=${num(m[7] / gain)}'
        ':br=${num(m[10] / gain)}:bg=${num(m[11] / gain)}:bb=${num(m[12] / gain)}',
    "lutrgb=r='clip(val*${num(gain)}+${num(m[4])},0,255)'"
        ":g='clip(val*${num(gain)}+${num(m[9])},0,255)'"
        ":b='clip(val*${num(gain)}+${num(m[14])},0,255)'",
    'format=yuv420p',
    if (params.vignette * lut >= 0.18) 'vignette',
    if (grain >= 1) 'noise=alls=$grain:allf=t',
    if (filter == RetroFilter.vhsLook && lut > 0) 'drawgrid=x=0:y=0:w=iw:h=3:t=1:c=black@0.15',
  ].join(',');
}
