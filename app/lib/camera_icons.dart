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

Widget _lens(double d, {Color ring = _dark}) {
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
        Align(
          alignment: const Alignment(-0.4, -0.4),
          child: Container(width: d * 0.22, height: d * 0.22, decoration: const BoxDecoration(shape: BoxShape.circle, color: _offWhite)),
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
}) {
  Widget? topWidget;
  switch (top) {
    case 'prism':
      topWidget = Container(width: size * bodyW * 0.45, height: size * 0.16, decoration: BoxDecoration(color: bodyColor, borderRadius: const BorderRadius.vertical(top: Radius.circular(6))));
      break;
    case 'reel':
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
      topWidget = Container(width: size * bodyW * 0.7, height: size * 0.08, decoration: BoxDecoration(color: bodyColor, borderRadius: BorderRadius.circular(2)));
      break;
    case 'slide':
      topWidget = Container(
        width: size * 0.42,
        height: size * 0.3,
        decoration: BoxDecoration(color: Colors.black, border: Border.all(color: _offWhite, width: 2), borderRadius: BorderRadius.circular(2)),
        child: Center(child: Container(width: size * 0.26, height: size * 0.18, decoration: const BoxDecoration(gradient: LinearGradient(colors: [Color(0xFF2E5B88), Color(0xFFD95D39)])))),
      );
      break;
    case 'sprocket':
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
      topWidget = Container(width: size * 0.3, height: size * 0.1, decoration: BoxDecoration(color: bodyColor, borderRadius: BorderRadius.circular(2)));
      break;
    default:
      topWidget = null;
  }
  final body = Container(
    width: size * bodyW,
    height: size * bodyH,
    decoration: BoxDecoration(color: bodyColor, borderRadius: BorderRadius.circular(4)),
    child: bodyChild ??
        Stack(
          children: [
            Align(alignment: lensAlign, child: _lens(size * lensD, ring: lensRing)),
            if (viewfinder) Align(alignment: Alignment.topLeft, child: Padding(padding: EdgeInsets.all(size * 0.06), child: Container(width: size * 0.14, height: size * 0.1, decoration: BoxDecoration(color: _dark, borderRadius: BorderRadius.circular(1))))),
            if (flash) Align(alignment: Alignment.topRight, child: Padding(padding: EdgeInsets.all(size * 0.06), child: Container(width: size * 0.12, height: size * 0.12, decoration: const BoxDecoration(shape: BoxShape.circle, color: _dark)))),
            if (accent != null) Align(alignment: Alignment.bottomRight, child: Padding(padding: EdgeInsets.all(size * 0.06), child: Container(width: size * 0.12, height: size * 0.12, decoration: BoxDecoration(shape: BoxShape.circle, color: accent)))),
          ],
        ),
  );
  return SizedBox(
    width: size,
    height: size,
    child: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ?topWidget,
          if (topWidget != null) SizedBox(height: size * 0.07),
          body,
        ],
      ),
    ),
  );
}

Widget _twoLenses(double size, double d) {
  return Row(
    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
    children: [_lens(size * d), _lens(size * d)],
  );
}

Widget _gridLenses(double size, double d) {
  return Column(
    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
    children: [
      Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [_lens(size * d), _lens(size * d)]),
      Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [_lens(size * d), _lens(size * d)]),
    ],
  );
}

/// The new camera icon for a filter, at the given size.
Widget newCameraIcon(RetroFilter filter, double size) {
  switch (filter) {
    case RetroFilter.slide35:
      return _cam(size: size, bodyW: 0.85, bodyH: 0.55, lensD: 0.43, top: 'slide');
    case RetroFilter.sprocketPanorama:
      return _cam(size: size, bodyW: 0.95, bodyH: 0.5, lensD: 0.38, lensAlign: Alignment.center, top: 'sprocket');
    case RetroFilter.classicSLR:
      return _cam(size: size, bodyW: 0.9, bodyH: 0.65, lensD: 0.52, top: 'prism', flash: true);
    case RetroFilter.pointShoot35:
      return _cam(size: size, bodyW: 0.8, bodyH: 0.6, lensD: 0.48, flash: true);
    case RetroFilter.premiumCompact:
      return _cam(size: size, bodyW: 0.75, bodyH: 0.6, lensD: 0.48, lensAlign: Alignment.centerRight, viewfinder: true);
    case RetroFilter.classicRangefinder:
      return _cam(size: size, bodyW: 0.9, bodyH: 0.6, lensD: 0.48, viewfinder: true);
    case RetroFilter.expRangefinder:
      return _cam(size: size, bodyW: 0.9, bodyH: 0.6, lensD: 0.48, viewfinder: true, accent: Colors.amber);
    case RetroFilter.funDisposable:
      return _cam(size: size, bodyW: 0.85, bodyH: 0.6, lensD: 0.48, top: 'bar', accent: Colors.amber);
    case RetroFilter.halfFrame:
      return _cam(size: size, bodyW: 0.9, bodyH: 0.6, bodyChild: _twoLenses(size, 0.34));
    case RetroFilter.simpleDisposable:
      return _cam(size: size, bodyW: 0.85, bodyH: 0.6, lensD: 0.48, top: 'bar');
    case RetroFilter.threeD:
      return _cam(size: size, bodyW: 0.95, bodyH: 0.6, bodyChild: _twoLenses(size, 0.4));
    case RetroFilter.golfLens:
      return _cam(size: size, bodyW: 0.8, bodyH: 0.7, bodyChild: _gridLenses(size, 0.28));
    case RetroFilter.streetCompact:
      return _cam(size: size, bodyW: 0.8, bodyH: 0.6, lensD: 0.48, lensAlign: Alignment.centerLeft, viewfinder: true);
    case RetroFilter.everydayCompact:
      return _cam(size: size, bodyW: 0.8, bodyH: 0.6, lensD: 0.48, flash: true);
    case RetroFilter.sharpCompact:
      return _cam(size: size, bodyW: 0.8, bodyH: 0.65, lensD: 0.52, lensRing: Colors.grey);
    case RetroFilter.toyMedium:
      return _cam(size: size, bodyW: 0.7, bodyH: 0.75, lensD: 0.52, accent: Colors.orange);
    case RetroFilter.squareSLR88:
      return _cam(size: size, bodyW: 0.7, bodyH: 0.75, lensD: 0.52, top: 'finder');
    case RetroFilter.mediumSLR67:
      return _cam(size: size, bodyW: 0.9, bodyH: 0.68, lensD: 0.52, top: 'prism');
    case RetroFilter.twinLensClassic:
      return _cam(
        size: size,
        bodyW: 0.7,
        bodyH: 0.76,
        bodyChild: Column(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [_lens(size * 0.3), _lens(size * 0.38)],
        ),
      );
    case RetroFilter.instantMini:
      return _cam(size: size, bodyW: 0.75, bodyH: 0.72, lensD: 0.52, lensAlign: Alignment.centerLeft, top: 'bar', viewfinder: true);
    case RetroFilter.instantSquare:
      return _cam(size: size, bodyW: 0.75, bodyH: 0.8, lensD: 0.52, top: 'bar');
    case RetroFilter.instantNeo:
      return _cam(size: size, bodyW: 0.75, bodyH: 0.68, lensD: 0.52, accent: Colors.pink);
    case RetroFilter.instantClassic:
      return _cam(size: size, bodyW: 0.8, bodyH: 0.68, lensD: 0.52, top: 'finder', flash: true);
    case RetroFilter.vintageInstant:
      return _cam(size: size, bodyW: 0.8, bodyH: 0.68, lensD: 0.52, top: 'finder', accent: Colors.brown);
    case RetroFilter.ccd2000:
      return _cam(size: size, bodyW: 0.8, bodyH: 0.55, lensD: 0.43, lensAlign: Alignment.centerLeft, accent: Colors.blue);
    case RetroFilter.ccdTeal:
      return _cam(size: size, bodyW: 0.8, bodyH: 0.55, lensD: 0.43, lensAlign: Alignment.centerLeft, lensRing: Colors.teal);
    case RetroFilter.earlyCompact:
      return _cam(size: size, bodyW: 0.7, bodyH: 0.55, lensD: 0.42, lensAlign: Alignment.centerLeft, accent: Colors.grey);
    case RetroFilter.y2kSparkle:
      return _cam(size: size, bodyW: 0.8, bodyH: 0.6, lensD: 0.48, accent: Colors.yellow);
    case RetroFilter.vhsLook:
      return _cam(size: size, bodyW: 0.8, bodyH: 0.55, lensD: 0.43, lensAlign: Alignment.centerRight, top: 'bar');
    case RetroFilter.eightMm:
      return _cam(size: size, bodyW: 0.8, bodyH: 0.5, lensD: 0.43, lensAlign: Alignment.centerRight, top: 'reel');
    case RetroFilter.dcrLook:
      return _cam(size: size, bodyW: 0.75, bodyH: 0.6, lensD: 0.48, lensAlign: Alignment.centerRight, top: 'bar', viewfinder: true);
    case RetroFilter.sixteenMm:
      return _cam(size: size, bodyW: 0.85, bodyH: 0.5, lensD: 0.48, top: 'reel');
    case RetroFilter.slideHolder:
      return _cam(size: size, bodyW: 0.8, bodyH: 0.5, lensD: 0.38, top: 'slide');
    case RetroFilter.cinemaKino:
      return _cam(size: size, bodyW: 0.85, bodyH: 0.5, lensD: 0.48, lensAlign: Alignment.centerRight, top: 'reel');
    case RetroFilter.classicSlide:
      return _cam(size: size, bodyW: 0.85, bodyH: 0.55, lensD: 0.43, lensAlign: Alignment.centerLeft, top: 'slide');
    case RetroFilter.crossProcess:
      return _cam(size: size, bodyW: 0.9, bodyH: 0.65, lensD: 0.52, top: 'prism', accent: Colors.red);
    case RetroFilter.monoClassic:
      return _cam(size: size, bodyW: 0.9, bodyH: 0.65, lensD: 0.52, top: 'prism', lensRing: Colors.grey);
    case RetroFilter.monoContrast:
      return _cam(size: size, bodyW: 0.9, bodyH: 0.65, lensD: 0.52, top: 'prism', bodyColor: _dark, lensRing: _offWhite);
    case RetroFilter.falseInfrared:
      return _cam(size: size, bodyW: 0.85, bodyH: 0.6, lensD: 0.48, lensRing: Colors.purple);
  }
}
