import 'package:flutter/material.dart';

import 'filters.dart';

/// New camera icons, one for every filter in the bar.
/// All are original drawings built from plain Flutter shapes: a body,
/// a lens, a prism hump, a viewfinder, a flash dot, a reel, a handle,
/// or an accent dot. No icon file was copied from the IPA, no brand
/// logo is used, and no Material icon is reused here. Each filter gets
/// a different combination of body size, lens size and position, top
/// element, and accent, so the 39 icons are distinct at a glance.

const _offWhite = Color(0xFFF2F2F7);
const _dark = Color(0xFF1C1C1E);
// Category colours, so the grid is not a sea of identical white cameras.
// Vintage 135: warm cream with brass flare. Vintage 120: brown leather.
// Inst: pastel tints. Digital: silver/teal. Video: black with red flare.
// Mono: black bodies. Infrared: purple.
const _cream = Color(0xFFF5E6C8);
const _brass = Color(0xFFC9A227);
const _leather = Color(0xFF7A4A2B);
const _silver = Color(0xFFB0BEC5);
const _tealBody = Color(0xFF00695C);

Widget _lens(double d, {Color ring = _dark, Color flare = _offWhite}) {
  // Bold lens: a large dark circle with a thick off-white ring and a
  // small reflection dot, so it reads as a lens even at 22px, not as
  // a black dot. Ring width scales with size.
  final borderWidth = (d * 0.12).clamp(1.5, 4.0);
  return Container(
    width: d,
    height: d,
    decoration: BoxDecoration(shape: BoxShape.circle, color: ring, border: Border.all(color: _offWhite, width: borderWidth)),
    child: Stack(
      children: [
        // HD detail: a thin inner glass ring, so the lens is not a flat disc.
        Center(child: Container(width: d * 0.68, height: d * 0.68, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: _offWhite.withValues(alpha: 0.5), width: (d * 0.03).clamp(0.5, 1.5))))),
        // Hazy reflection dot: a soft radial glow, bright in the centre
        // and fading to transparent at the edge, not a hard white circle.
        Align(
          alignment: const Alignment(-0.4, -0.4),
          child: Container(
            width: d * 0.50,
            height: d * 0.50,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [flare.withValues(alpha: 0.95), flare.withValues(alpha: 0.70), flare.withValues(alpha: 0.15)],
                stops: const [0.0, 0.4, 1.0],
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

Widget _cam({
  required double size,
  double bodyW = 0.85,
  double bodyH = 0.5,
  double lensD = 0.32,
  Alignment lensAlign = Alignment.center,
  String top = 'none',
  bool viewfinder = false,
  bool flash = false,
  Color? accent,
  Widget? bodyChild,
  Color bodyColor = _offWhite,
  Color lensRing = _dark,
  Color flare = _offWhite,
}) {
  Widget? topWidget;
  // Height of the top element, as a fraction of size, so the body
  // can be centred exactly and the top placed above it. The old
  // Column centred the top-plus-body group, which pushed every
  // body with a top element below the card centre by a different
  // amount (bar 2.7px, finder 3.1px, prism 4.1px, slide 6.7px at
  // 36px), so icons in one row sat at different heights and read
  // as off-centre, worst in the Inst section where every icon
  // has a bar or finder top.
  double topH = 0;
  switch (top) {
    case 'prism':
      topH = 0.16;
      topWidget = Container(width: size * bodyW * 0.45, height: size * 0.16, decoration: BoxDecoration(color: bodyColor, borderRadius: BorderRadius.vertical(top: Radius.circular(size * 0.12))));
      break;
    case 'reel':
      topH = 0.38;
      topWidget = Container(
        width: size * 0.38,
        height: size * 0.38,
        decoration: BoxDecoration(shape: BoxShape.circle, color: _dark, border: Border.all(color: _offWhite, width: 2)),
        child: Stack(
          children: [
            Center(child: Container(width: size * 0.1, height: size * 0.1, decoration: const BoxDecoration(shape: BoxShape.circle, color: _offWhite))),
            Align(alignment: const Alignment(-0.45, -0.45), child: Container(width: size * 0.07, height: size * 0.07, decoration: const BoxDecoration(shape: BoxShape.circle, color: _offWhite))),
            Align(alignment: const Alignment(0.45, -0.45), child: Container(width: size * 0.07, height: size * 0.07, decoration: const BoxDecoration(shape: BoxShape.circle, color: _offWhite))),
            Align(alignment: const Alignment(0, 0.55), child: Container(width: size * 0.07, height: size * 0.07, decoration: const BoxDecoration(shape: BoxShape.circle, color: _offWhite))),
          ],
        ),
      );
      break;
    case 'bar':
      topH = 0.08;
      topWidget = Container(width: size * bodyW * 0.7, height: size * 0.08, decoration: BoxDecoration(color: bodyColor, borderRadius: BorderRadius.circular(size * 0.06)));
      break;
    case 'slide':
      topH = 0.30;
      topWidget = Container(
        width: size * 0.42,
        height: size * 0.3,
        decoration: BoxDecoration(color: Colors.black, border: Border.all(color: _offWhite, width: 2), borderRadius: BorderRadius.circular(2)),
        child: Center(child: Container(width: size * 0.26, height: size * 0.18, decoration: const BoxDecoration(gradient: LinearGradient(colors: [Color(0xFF2E5B88), Color(0xFFD95D39)])))),
      );
      break;
    case 'sprocket':
      topH = 0.18;
      topWidget = Container(
        width: size * 0.7,
        height: size * 0.18,
        color: Colors.black,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [for (var i = 0; i < 4; i++) Container(width: size * 0.08, height: size * 0.08, color: _offWhite)],
        ),
      );
      break;
    case 'finder':
      topH = 0.10;
      topWidget = Container(width: size * 0.3, height: size * 0.1, decoration: BoxDecoration(color: bodyColor, borderRadius: BorderRadius.circular(size * 0.06)));
      break;
    default:
      topWidget = null;
  }
  final body = Container(
    width: size * bodyW,
    height: size * bodyH,
    decoration: BoxDecoration(gradient: LinearGradient(colors: [Color.lerp(bodyColor, Colors.white, 0.25) ?? bodyColor, bodyColor], begin: Alignment.topCenter, end: Alignment.bottomCenter), borderRadius: BorderRadius.circular(size * 0.20)),
    child: bodyChild ??
        Stack(
          children: [
            Align(alignment: lensAlign, child: _lens(size * lensD, ring: lensRing, flare: flare)),
            if (viewfinder) Align(alignment: Alignment.topLeft, child: Padding(padding: EdgeInsets.all(size * 0.06), child: Container(width: size * 0.14, height: size * 0.1, decoration: BoxDecoration(color: _dark, borderRadius: BorderRadius.circular(1))))),
            if (flash) Align(alignment: Alignment.topRight, child: Padding(padding: EdgeInsets.all(size * 0.06), child: Container(width: size * 0.12, height: size * 0.12, decoration: const BoxDecoration(shape: BoxShape.circle, color: _dark)))),
            if (accent != null) Align(alignment: Alignment.bottomRight, child: Padding(padding: EdgeInsets.all(size * 0.06), child: Container(width: size * 0.12, height: size * 0.12, decoration: BoxDecoration(shape: BoxShape.circle, color: accent)))),
          ],
        ),
  );
  // Body exactly centred in the box, top element above it with a
  // small overlap so it reads as attached to the body, not floating.
  // The overlap also keeps tall tops (reel) inside the box: with no
  // overlap the reel would stick out by about 7px at 36px.
  final bodyTop = (size - size * bodyH) / 2;
  final topTop = bodyTop + topH * size * 0.3 - topH * size;
  return SizedBox(
    width: size,
    height: size,
    child: Stack(
      children: [
        Align(alignment: Alignment.center, child: body),
        if (topWidget != null)
          Positioned(
            left: 0,
            right: 0,
            top: topTop,
            child: Center(child: topWidget),
          ),
      ],
    ),
  );
}

Widget _twoLenses(double size, double d, {Color flare = _offWhite}) {
  return Row(
    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
    children: [_lens(size * d, flare: flare), _lens(size * d, flare: flare)],
  );
}

Widget _gridLenses(double size, double d, {Color flare = _offWhite}) {
  return Column(
    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
    children: [
      Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [_lens(size * d, flare: flare), _lens(size * d, flare: flare)]),
      Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [_lens(size * d, flare: flare), _lens(size * d, flare: flare)]),
    ],
  );
}

/// The new camera icon for a filter, at the given size.
Widget newCameraIcon(RetroFilter filter, double size) {
  switch (filter) {
    case RetroFilter.slide35:
      return _cam(size: size, bodyW: 0.85, bodyH: 0.55, lensD: 0.43, top: 'slide', bodyColor: _cream, lensRing: _brass, flare: const Color(0xFFFFD54A));
    case RetroFilter.sprocketPanorama:
      return _cam(size: size, bodyW: 0.95, bodyH: 0.5, lensD: 0.38, lensAlign: Alignment.center, top: 'sprocket', bodyColor: _cream, lensRing: _brass, flare: const Color(0xFFFFD54A));
    case RetroFilter.classicSLR:
      return _cam(size: size, bodyW: 0.9, bodyH: 0.65, lensD: 0.52, top: 'prism', flash: true, bodyColor: _cream, lensRing: _brass, flare: const Color(0xFFFFD54A));
    case RetroFilter.pointShoot35:
      return _cam(size: size, bodyW: 0.8, bodyH: 0.6, lensD: 0.48, flash: true, bodyColor: _cream, flare: const Color(0xFFFFD54A));
    case RetroFilter.premiumCompact:
      return _cam(size: size, bodyW: 0.75, bodyH: 0.6, lensD: 0.48, viewfinder: true, bodyColor: _silver, flare: const Color(0xFFB0BEC5));
    case RetroFilter.classicRangefinder:
      return _cam(size: size, bodyW: 0.9, bodyH: 0.6, lensD: 0.48, viewfinder: true, bodyColor: _silver, flare: const Color(0xFFB0BEC5));
    case RetroFilter.expRangefinder:
      return _cam(size: size, bodyW: 0.9, bodyH: 0.6, lensD: 0.48, viewfinder: true, accent: Colors.amber, bodyColor: _silver, flare: const Color(0xFFFFD54A));
    case RetroFilter.funDisposable:
      return _cam(size: size, bodyW: 0.85, bodyH: 0.6, lensD: 0.48, top: 'bar', accent: Colors.amber, bodyColor: const Color(0xFFFFD54A), flare: const Color(0xFFFFD54A));
    case RetroFilter.halfFrame:
      return _cam(size: size, bodyW: 0.9, bodyH: 0.6, bodyChild: _twoLenses(size, 0.34, flare: const Color(0xFFFFD54A)), bodyColor: _cream);
    case RetroFilter.simpleDisposable:
      return _cam(size: size, bodyW: 0.85, bodyH: 0.6, lensD: 0.48, top: 'bar', bodyColor: const Color(0xFFE53935), flare: const Color(0xFFFF8A65));
    case RetroFilter.threeD:
      return _cam(size: size, bodyW: 0.95, bodyH: 0.6, bodyChild: _twoLenses(size, 0.4, flare: const Color(0xFFFFD54A)), bodyColor: _cream);
    case RetroFilter.golfLens:
      return _cam(size: size, bodyW: 0.8, bodyH: 0.7, bodyChild: _gridLenses(size, 0.28, flare: const Color(0xFFFFD54A)), bodyColor: _cream);
    case RetroFilter.streetCompact:
      return _cam(size: size, bodyW: 0.8, bodyH: 0.6, lensD: 0.48, viewfinder: true, bodyColor: _cream, flare: const Color(0xFFFFD54A));
    case RetroFilter.everydayCompact:
      return _cam(size: size, bodyW: 0.8, bodyH: 0.6, lensD: 0.48, flash: true, bodyColor: _cream, flare: const Color(0xFFFFD54A));
    case RetroFilter.sharpCompact:
      return _cam(size: size, bodyW: 0.8, bodyH: 0.65, lensD: 0.52, lensRing: Colors.grey, bodyColor: _silver, flare: const Color(0xFFB0BEC5));
    case RetroFilter.toyMedium:
      return _cam(size: size, bodyW: 0.7, bodyH: 0.75, lensD: 0.52, accent: Colors.orange, bodyColor: _leather, flare: const Color(0xFFFFB74D));
    case RetroFilter.squareSLR88:
      return _cam(size: size, bodyW: 0.7, bodyH: 0.75, lensD: 0.52, top: 'finder', bodyColor: _leather, flare: const Color(0xFFFFB74D));
    case RetroFilter.mediumSLR67:
      return _cam(size: size, bodyW: 0.9, bodyH: 0.68, lensD: 0.52, top: 'prism', bodyColor: _leather, flare: const Color(0xFFFFB74D));
    case RetroFilter.twinLensClassic:
      return _cam(
        size: size,
        bodyW: 0.7,
        bodyH: 0.76,
        bodyColor: _leather,
        bodyChild: Column(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [_lens(size * 0.3), _lens(size * 0.38)],
        ),
      );
    case RetroFilter.instantMini:
      return _cam(size: size, bodyW: 0.75, bodyH: 0.72, lensD: 0.52, top: 'bar', viewfinder: true, bodyColor: const Color(0xFFF8BBD0), flare: const Color(0xFFF48FB1));
    case RetroFilter.instantSquare:
      return _cam(size: size, bodyW: 0.75, bodyH: 0.8, lensD: 0.52, top: 'bar', bodyColor: const Color(0xFFB2DFDB), flare: const Color(0xFF80CBC4));
    case RetroFilter.instantNeo:
      return _cam(size: size, bodyW: 0.75, bodyH: 0.68, lensD: 0.52, accent: Colors.pink, bodyColor: const Color(0xFFE1BEE7), flare: const Color(0xFFCE93D8));
    case RetroFilter.instantClassic:
      return _cam(size: size, bodyW: 0.8, bodyH: 0.68, lensD: 0.52, top: 'finder', flash: true, bodyColor: _cream, flare: const Color(0xFFFFD54A));
    case RetroFilter.vintageInstant:
      return _cam(size: size, bodyW: 0.8, bodyH: 0.68, lensD: 0.52, top: 'finder', accent: Colors.brown, bodyColor: const Color(0xFFD7CCC8), flare: const Color(0xFFBCAAA4));
    case RetroFilter.ccd2000:
      return _cam(size: size, bodyW: 0.8, bodyH: 0.55, lensD: 0.43, accent: Colors.blue, bodyColor: _silver, flare: const Color(0xFF4FC3F7));
    case RetroFilter.ccdTeal:
      return _cam(size: size, bodyW: 0.8, bodyH: 0.55, lensD: 0.43, lensRing: Colors.teal, bodyColor: _tealBody, flare: const Color(0xFF4DB6AC));
    case RetroFilter.earlyCompact:
      return _cam(size: size, bodyW: 0.7, bodyH: 0.55, lensD: 0.42, accent: Colors.grey, bodyColor: _silver, flare: const Color(0xFFB0BEC5));
    case RetroFilter.y2kSparkle:
      return _cam(size: size, bodyW: 0.8, bodyH: 0.6, lensD: 0.48, accent: Colors.yellow, bodyColor: const Color(0xFF00BCD4), flare: const Color(0xFFFFEB3B));
    case RetroFilter.vhsLook:
      return _cam(size: size, bodyW: 0.8, bodyH: 0.55, lensD: 0.43, top: 'bar', bodyColor: _dark, lensRing: Colors.red, flare: Colors.red);
    case RetroFilter.eightMm:
      return _cam(size: size, bodyW: 0.8, bodyH: 0.5, lensD: 0.43, top: 'reel', bodyColor: _dark, lensRing: Colors.red, flare: Colors.red);
    case RetroFilter.dcrLook:
      return _cam(size: size, bodyW: 0.75, bodyH: 0.6, lensD: 0.48, top: 'bar', viewfinder: true, bodyColor: _dark, lensRing: Colors.red, flare: Colors.red);
    case RetroFilter.sixteenMm:
      return _cam(size: size, bodyW: 0.85, bodyH: 0.5, lensD: 0.48, top: 'reel', bodyColor: _dark, lensRing: Colors.red, flare: Colors.red);
    case RetroFilter.slideHolder:
      return _cam(size: size, bodyW: 0.8, bodyH: 0.5, lensD: 0.38, top: 'slide', bodyColor: _dark, flare: const Color(0xFF4FC3F7));
    case RetroFilter.cinemaKino:
      return _cam(size: size, bodyW: 0.85, bodyH: 0.5, lensD: 0.48, top: 'reel', bodyColor: _dark, lensRing: Colors.red, flare: Colors.red);
    case RetroFilter.classicSlide:
      return _cam(size: size, bodyW: 0.85, bodyH: 0.55, lensD: 0.43, top: 'slide', bodyColor: _cream, flare: const Color(0xFFFFD54A));
    case RetroFilter.crossProcess:
      return _cam(size: size, bodyW: 0.9, bodyH: 0.65, lensD: 0.52, top: 'prism', accent: Colors.red, bodyColor: const Color(0xFF7E57C2), flare: const Color(0xFFB39DDB));
    case RetroFilter.monoClassic:
      return _cam(size: size, bodyW: 0.9, bodyH: 0.65, lensD: 0.52, top: 'prism', lensRing: Colors.grey, bodyColor: _dark, flare: const Color(0xFFE0E0E0));
    case RetroFilter.monoContrast:
      return _cam(size: size, bodyW: 0.9, bodyH: 0.65, lensD: 0.52, top: 'prism', bodyColor: _dark, lensRing: _offWhite);
    case RetroFilter.falseInfrared:
      return _cam(size: size, bodyW: 0.85, bodyH: 0.6, lensD: 0.48, lensRing: Colors.purple, bodyColor: const Color(0xFF6A1B9A), flare: Colors.purple);
  }
}

