import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'camera_engine.dart';

/// The pieces of the viewfinder that hold no camera state: round
/// buttons, the zoom stops, the mode switch, the level line and the
/// glass panels. All glyphs here are original line drawings.

const Color kInk = Color(0xFFF2F2F7);

/// Warm yellow for everything that is switched on.
const Color kActive = Color(0xFFFFDE33);
const Color kButton = Color(0xFF1D1D1E);

/// Every control is at least this large to touch.
const double kTouch = 48;

enum Glyph { controls, film, flash, flashOff, night, timer, exposure, styles, grain, grid, level, lenses, flip }

class GlyphIcon extends StatelessWidget {
  const GlyphIcon(this.glyph, {super.key, this.size = 30, this.color = kInk, this.auto = false});
  final Glyph glyph;
  final double size;
  final Color color;

  /// A small A in the corner: the camera decides per photo.
  final bool auto;
  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.square(size), painter: _GlyphPainter(glyph, color, auto));
}

/// Thin line drawings on a 28 by 28 grid.
class _GlyphPainter extends CustomPainter {
  const _GlyphPainter(this.glyph, this.color, this.auto);
  final Glyph glyph;
  final Color color;
  final bool auto;

  @override
  void paint(Canvas canvas, Size size) {
    final fill = Paint()..color = color;
    final line = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      // The same thin line at every size.
      ..strokeWidth = 1.4 * 28 / size.width
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.save();
    canvas.scale(size.width / 28);
    canvas.translate(14, 14);
    // Cut-outs need a layer of their own.
    final layered = auto || glyph == Glyph.flashOff;
    if (layered) canvas.saveLayer(const Rect.fromLTRB(-16, -16, 16, 16), Paint());
    void seg(double x1, double y1, double x2, double y2) => canvas.drawLine(Offset(x1, y1), Offset(x2, y2), line);
    void dot(double x, double y, double r) => canvas.drawCircle(Offset(x, y), r, fill);
    switch (glyph) {
      case Glyph.controls:
        for (final x in const [-7.0, 0.0, 7.0]) {
          dot(x, -3.5, 2.3);
          dot(x, 3.5, 2.3);
        }
      case Glyph.film:
        // An old compact camera: body, raised finder, lens, button.
        canvas.drawPath(
          Path()
            ..moveTo(-9, -5)
            ..lineTo(-4.6, -5)
            ..lineTo(-3, -8)
            ..lineTo(3, -8)
            ..lineTo(4.6, -5)
            ..lineTo(9, -5)
            ..quadraticBezierTo(11, -5, 11, -3)
            ..lineTo(11, 6)
            ..quadraticBezierTo(11, 8, 9, 8)
            ..lineTo(-9, 8)
            ..quadraticBezierTo(-11, 8, -11, 6)
            ..lineTo(-11, -3)
            ..quadraticBezierTo(-11, -5, -9, -5),
          line,
        );
        canvas.drawCircle(const Offset(0, 1.4), 4, line);
        dot(7.6, -1.8, 0.95);
      case Glyph.flash:
      case Glyph.flashOff:
        canvas.drawPath(Path()..addPolygon(const [Offset(2.6, -11), Offset(-6.6, 1.8), Offset(-0.9, 1.8), Offset(-2.6, 11), Offset(6.6, -2.6), Offset(0.9, -2.6)], true), glyph == Glyph.flash ? fill : line);
        if (glyph == Glyph.flashOff) {
          canvas.drawLine(
            const Offset(-9, -9),
            const Offset(9, 9),
            Paint()
              ..blendMode = BlendMode.clear
              ..strokeWidth = 4.6,
          );
          seg(-9, -9, 9, 9);
        }
      case Glyph.night:
        canvas.drawPath(
          Path.combine(PathOperation.difference, Path()..addOval(Rect.fromCircle(center: const Offset(-1.5, 1.5), radius: 9.5)), Path()..addOval(Rect.fromCircle(center: const Offset(4, -3.6), radius: 9))),
          fill,
        );
        for (final (x, y, r) in const [(0.5, -8.0, 0.8), (4.5, -10.0, 1.1), (4.0, -4.6, 0.8), (8.6, -6.6, 0.8), (1.0, -2.4, 0.7), (7.6, -1.6, 1.1)]) {
          dot(x, y, r);
        }
      case Glyph.timer:
        canvas.drawCircle(Offset.zero, 9.6, line);
        seg(0, -9.6, 0, -6.4);
        seg(0, 0, 4.2, -4.2);
        dot(0, 0, 1.1);
      case Glyph.exposure:
        seg(-6, -3.5, 6, -3.5);
        seg(0, -9.5, 0, 2.5);
        seg(-6, 8.5, 6, 8.5);
      case Glyph.styles:
        for (var x = -2; x <= 2; x++) {
          for (var y = -2; y <= 2; y++) {
            if (x == 0 && y == 0) continue;
            dot(x * 4.6, y * 4.6, x == 0 || y == 0 ? 1.25 : 0.65);
          }
        }
        canvas.drawCircle(Offset.zero, 2, line);
      case Glyph.grain:
        canvas.drawCircle(Offset.zero, 9.6, line);
        for (final (x, y, r) in const [(-4.6, -3.2, 1.0), (-1.0, -6.0, 0.7), (3.4, -4.2, 1.1), (6.0, -0.4, 0.7), (0.6, -0.8, 1.0), (-3.4, 1.6, 0.7), (-5.6, 3.6, 0.9), (-0.8, 4.8, 1.1), (3.6, 2.8, 0.7), (3.2, 6.4, 0.9)]) {
          dot(x, y, r);
        }
      case Glyph.grid:
        for (final v in const [-3.4, 3.4]) {
          seg(v, -9.6, v, 9.6);
          seg(-9.6, v, 9.6, v);
        }
      case Glyph.level:
        canvas.drawCircle(Offset.zero, 8.6, line);
        seg(-12.6, 0, 12.6, 0);
      case Glyph.lenses:
        // Three lenses, as on the back of a phone.
        canvas.drawCircle(const Offset(-4.6, -4.2), 4.4, line);
        canvas.drawCircle(const Offset(5.6, -4.2), 4.4, line);
        canvas.drawCircle(const Offset(0.5, 5.4), 4.4, line);
      case Glyph.flip:
        const r = 8.6;
        for (final start in [0.0, math.pi]) {
          canvas.drawArc(Rect.fromCircle(center: Offset.zero, radius: r), start + 0.5, math.pi - 0.75, false, line);
          // An arrow head where each half circle ends.
          final end = start + math.pi - 0.2;
          final out = Offset(math.cos(end), math.sin(end));
          final along = Offset(-math.sin(end), math.cos(end));
          canvas.drawPath(Path()..addPolygon([out * r + along * 3.4, out * (r + 3), out * (r - 3)], true), fill);
        }
    }
    if (auto) {
      const at = Offset(7.6, 7.2);
      canvas.drawCircle(at, 6.4, Paint()..blendMode = BlendMode.clear);
      canvas.drawCircle(at, 5.2, fill);
      final cut = Paint()
        ..blendMode = BlendMode.clear
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..strokeCap = StrokeCap.round;
      canvas.drawPath(
        Path()
          ..moveTo(at.dx - 2.2, at.dy + 2.6)
          ..lineTo(at.dx, at.dy - 2.9)
          ..lineTo(at.dx + 2.2, at.dy + 2.6)
          ..moveTo(at.dx - 1.4, at.dy + 0.9)
          ..lineTo(at.dx + 1.4, at.dy + 0.9),
        cut,
      );
    }
    if (layered) canvas.restore();
    canvas.restore();
  }

  @override
  bool shouldRepaint(_GlyphPainter old) => old.glyph != glyph || old.color != color || old.auto != auto;
}

/// HDR as a word. With the A it is on, and takes extra frames only
/// when a scene needs them. Crossed out it is off.
class HdrGlyph extends StatelessWidget {
  const HdrGlyph({super.key, required this.on, this.size = 30, this.color = kInk});
  final bool on;
  final double size;
  final Color color;
  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.square(size), painter: _HdrPainter(on, color, DefaultTextStyle.of(context).style.fontFamily));
}

class _HdrPainter extends CustomPainter {
  const _HdrPainter(this.on, this.color, this.font);
  final bool on;
  final Color color;
  final String? font;

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / 28;
    final word = TextPainter(text: TextSpan(text: 'HDR', style: TextStyle(fontFamily: font, color: color, fontSize: 11 * k, letterSpacing: 0.2 * k, fontWeight: FontWeight.w500, height: 1)), textDirection: TextDirection.ltr)..layout();
    word.paint(canvas, Offset((size.width - word.width) / 2, size.height / 2 - word.height / 2 - (on ? 3 * k : 0)));
    word.dispose();
    if (on) {
      final a = TextPainter(text: TextSpan(text: 'AUTO', style: TextStyle(fontFamily: font, color: color, fontSize: 6 * k, letterSpacing: 0.8 * k, fontWeight: FontWeight.w500, height: 1)), textDirection: TextDirection.ltr)..layout();
      a.paint(canvas, Offset((size.width - a.width + 0.8 * k) / 2, size.height / 2 + 5.5 * k));
      a.dispose();
    } else {
      canvas.drawLine(Offset(3 * k, 22 * k), Offset(25 * k, 6 * k), Paint()..color = color..strokeWidth = 1.45 * k..strokeCap = StrokeCap.round);
    }
  }

  @override
  bool shouldRepaint(_HdrPainter old) => old.on != on || old.color != color || old.font != font;
}

/// File type over its size in megapixels.
class FormatLabel extends StatelessWidget {
  const FormatLabel({super.key, required this.type, required this.detail, this.size = 13.5});
  final String type;
  final String detail;
  final double size;
  @override
  Widget build(BuildContext context) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(type, style: TextStyle(color: kInk, fontSize: size, height: 1.15, letterSpacing: 0.4, fontWeight: FontWeight.w500)),
          Text(detail, style: TextStyle(color: kInk, fontSize: size * 0.72, height: 1.4, letterSpacing: 0.3, fontWeight: FontWeight.w400)),
        ],
      );
}

/// The aspect ratio in corner brackets.
class AspectGlyph extends StatelessWidget {
  const AspectGlyph(this.label, {super.key, this.size = 32, this.color = kInk});
  final String label;
  final double size;
  final Color color;
  @override
  Widget build(BuildContext context) => CustomPaint(
        painter: _BracketPainter(color),
        child: SizedBox.square(
          dimension: size,
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: FittedBox(child: Text(label, style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w400))),
          ),
        ),
      );
}

class _BracketPainter extends CustomPainter {
  const _BracketPainter(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final r = RRect.fromRectAndRadius((Offset.zero & size).deflate(1), Radius.circular(size.width * 0.2));
    final w = size.width;
    final h = size.height;
    // The frame with the middle of every side left open.
    canvas.saveLayer(Offset.zero & size, Paint());
    canvas.drawRRect(r, Paint()..color = color..style = PaintingStyle.stroke..strokeWidth = 1.6);
    final clear = Paint()..blendMode = BlendMode.clear;
    canvas.drawRect(Rect.fromLTRB(w * 0.34, 0, w * 0.66, h), clear);
    canvas.drawRect(Rect.fromLTRB(0, h * 0.34, w, h * 0.66), clear);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_BracketPainter old) => old.color != color;
}

/// A round button on the black area under the preview. The circle is
/// small, the area that reacts to a finger is larger.
class RoundButton extends StatelessWidget {
  const RoundButton({super.key, required this.label, required this.child, required this.onTap, this.onLongPress, this.active = false});
  final String label;
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final bool active;

  static const double circle = 46;
  static const double reach = 58;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: label,
        // A long press belongs to the button itself where it has one.
        triggerMode: onLongPress == null ? TooltipTriggerMode.longPress : TooltipTriggerMode.manual,
        child: Semantics(
          button: true,
          selected: active,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            onLongPress: onLongPress,
            child: SizedBox.square(
              dimension: reach,
              child: Center(
                child: Container(
                  width: circle,
                  height: circle,
                  clipBehavior: Clip.antiAlias,
                  decoration: const BoxDecoration(shape: BoxShape.circle, color: kButton),
                  child: Center(child: child),
                ),
              ),
            ),
          ),
        ),
      );
}

/// One control in the sheet. Switched on turns the drawing yellow, the
/// word under it stays white. A control that has no effect in the current mode is dimmed and does not react.
class SheetControl extends StatelessWidget {
  const SheetControl({super.key, required this.label, required this.icon, required this.onTap, this.active = false, this.lit, this.enabled = true, this.value});

  static const double circle = 65;
  static const double height = 92;

  final String label;
  final Widget Function(Color color) icon;
  final VoidCallback onTap;
  final bool active;

  /// Yellow. The same as active, except for controls on automatic.
  final bool? lit;
  final bool enabled;

  /// For screen readers, where the picture shows more than on or off.
  final String? value;

  @override
  Widget build(BuildContext context) {
    final color = (lit ?? active) && enabled ? kActive : kInk;
    return Semantics(
      button: true,
      enabled: enabled,
      toggled: active,
      value: value,
      label: label,
      excludeSemantics: true,
      onTap: enabled ? onTap : null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: enabled ? onTap : null,
        child: Opacity(
          opacity: enabled ? 1 : 0.32,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: circle,
                height: circle,
                decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.black.withValues(alpha: 0.44)),
                child: Center(child: icon(color)),
              ),
              const SizedBox(height: 10),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(label, maxLines: 1, style: const TextStyle(color: Color(0xFFEBEBEF), fontSize: 13, letterSpacing: 1.1, height: 1.25, fontWeight: FontWeight.w400)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Smoky glass. The blur is light, so the picture can still be made out
/// behind it. The tint is even, so white text stays readable on a white
/// picture, also where a phone cannot blur the camera picture.
class GlassPanel extends StatelessWidget {
  const GlassPanel({super.key, required this.child, this.radius = 24, this.tint = 0.7, this.padding = EdgeInsets.zero});
  final Widget child;
  final double radius;
  final double tint;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 3.5, sigmaY: 3.5),
          child: CustomPaint(
            foregroundPainter: _RimPainter(radius),
            child: Container(
              padding: padding,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [const Color(0xFF454547).withValues(alpha: tint - 0.06), const Color(0xFF353537).withValues(alpha: tint + 0.02)],
                ),
              ),
              child: child,
            ),
          ),
        ),
      );
}

/// A thin light edge, brightest at the top.
class _RimPainter extends CustomPainter {
  const _RimPainter(this.radius);
  final double radius;
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect.deflate(0.5), Radius.circular(radius)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.white.withValues(alpha: 0.42), Colors.white.withValues(alpha: 0.12), Colors.white.withValues(alpha: 0.24)]).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_RimPainter old) => old.radius != radius;
}

/// Zoom stops over the bottom of the preview. The lit one shows the
/// real zoom while pinching.
class ZoomStops extends StatelessWidget {
  const ZoomStops({super.key, required this.stops, required this.zoom, required this.onPick});
  final List<double> stops;
  final double zoom;
  final ValueChanged<double> onPick;
  @override
  Widget build(BuildContext context) {
    final lit = activeZoomPreset(stops, zoom);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (i, stop) in stops.indexed)
          Semantics(
            button: true,
            selected: i == lit,
            label: 'Zoom ${stop.toStringAsFixed(1)}',
            excludeSemantics: true,
            onTap: () => onPick(stop),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => onPick(stop),
              child: SizedBox(
                width: i == lit ? 44 : 37,
                height: kTouch,
                child: Center(
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    width: 37,
                    height: 37,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.black.withValues(alpha: i == lit ? 0.5 : 0)),
                    alignment: Alignment.center,
                    child: Text(
                      zoomLabel(i == lit ? zoom : stop, active: i == lit),
                      style: TextStyle(
                        color: i == lit ? kActive : Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w400,
                        // Without a circle, a soft shadow carries the
                        // number over a bright picture.
                        shadows: i == lit ? null : const [Shadow(color: Color(0x99000000), blurRadius: 5)],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// What the shutter does.
enum ShootMode { video, photo, night }

/// VIDEO, PHOTO and NIGHT in one pill, the chosen one raised and yellow.
class ModeSwitch extends StatelessWidget {
  const ModeSwitch({super.key, required this.mode, required this.onChanged});
  final ShootMode mode;
  final ValueChanged<ShootMode> onChanged;
  @override
  Widget build(BuildContext context) {
    Widget part(ShootMode value, int flex) {
      final on = mode == value;
      return Expanded(
        flex: flex,
        child: Semantics(
          button: true,
          selected: on,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => onChanged(value),
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(value.name.toUpperCase(), style: TextStyle(color: on ? kActive : Colors.white, fontSize: 13, letterSpacing: 0.4, fontWeight: FontWeight.w400)),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      width: 214,
      height: RoundButton.circle,
      decoration: BoxDecoration(color: const Color(0xFF191919), borderRadius: BorderRadius.circular(RoundButton.circle / 2)),
      padding: const EdgeInsets.all(3),
      child: Stack(
        children: [
          AnimatedAlign(
            duration: MediaQuery.of(context).disableAnimations ? Duration.zero : const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment(mode.index - 1, 0),
            child: FractionallySizedBox(
              widthFactor: 0.36,
              heightFactor: 1,
              child: CustomPaint(
                foregroundPainter: const _RimPainter(20),
                child: DecoratedBox(decoration: BoxDecoration(color: const Color(0xFF2B2A29), borderRadius: BorderRadius.circular(20))),
              ),
            ),
          ),
          // The words sit over the middle of each raised place.
          Row(children: [part(ShootMode.video, 34), part(ShootMode.photo, 32), part(ShootMode.night, 34)]),
        ],
      ),
    );
  }
}

/// Hairline grid of thirds.
class GridLines extends StatelessWidget {
  const GridLines({super.key});
  @override
  Widget build(BuildContext context) => const IgnorePointer(child: CustomPaint(size: Size.infinite, painter: _GridPainter()));
}

class _GridPainter extends CustomPainter {
  const _GridPainter();
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.45)
      ..strokeWidth = 0.7;
    for (final f in const [1 / 3, 2 / 3]) {
      canvas.drawLine(Offset(size.width * f, 0), Offset(size.width * f, size.height), paint);
      canvas.drawLine(Offset(0, size.height * f), Offset(size.width, size.height * f), paint);
    }
  }

  @override
  bool shouldRepaint(_GridPainter old) => false;
}

/// A line that stays level while the phone turns, between two fixed
/// marks. Yellow when the phone is straight. Hidden when the phone
/// points at the floor or the sky, or has no tilt sensor. The sensor
/// only runs while this is on screen and the app is in front.
class LevelLine extends StatefulWidget {
  const LevelLine({super.key, this.source});

  /// Degrees the phone is turned. The sensor of the phone when null.
  final Stream<double?> Function()? source;
  @override
  State<LevelLine> createState() => _LevelLineState();
}

class _LevelLineState extends State<LevelLine> {
  final ValueNotifier<double?> _tilt = ValueNotifier(null);
  StreamSubscription<double?>? _sub;
  late final AppLifecycleListener _lifecycle = AppLifecycleListener(onShow: _listen, onHide: _stop);

  @override
  void initState() {
    super.initState();
    _lifecycle;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Off while another page covers the viewfinder.
    TickerMode.valuesOf(context).enabled ? _listen() : _stop();
  }

  void _listen() {
    if (_sub != null || !TickerMode.valuesOf(context).enabled) return;
    _sub = (widget.source ?? nativeTilt)().listen((v) {
      final last = _tilt.value;
      // Smoothed, or the line trembles with the hand. A turn to
      // another side is not smoothed through.
      _tilt.value = v == null || last == null || (v - last).abs() > 20 ? v : last + (v - last) * 0.35;
    }, onError: (_) => _tilt.value = null);
  }

  void _stop() {
    _sub?.cancel();
    _sub = null;
  }

  @override
  void dispose() {
    _stop();
    _lifecycle.dispose();
    _tilt.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(child: RepaintBoundary(child: CustomPaint(size: Size.infinite, painter: LevelPainter(_tilt))));
}

class LevelPainter extends CustomPainter {
  LevelPainter(this.tilt) : super(repaint: tilt);
  final ValueNotifier<double?> tilt;

  @override
  void paint(Canvas canvas, Size size) {
    final t = tilt.value;
    if (t == null) return;
    final off = offLevel(t);
    final straight = off.abs() < 0.8;
    final paint = Paint()
      ..color = straight ? kActive : Colors.white.withValues(alpha: 0.85)
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round;
    final half = math.min(size.width, size.height) * 0.16;
    final mark = half * 0.34;
    canvas.translate(size.width / 2, size.height / 2);
    // The marks belong to the phone, on whichever side it is held.
    canvas.rotate(-(t - off) * math.pi / 180);
    canvas.drawLine(Offset(-half - 6 - mark, 0), Offset(-half - 6, 0), paint);
    canvas.drawLine(Offset(half + 6, 0), Offset(half + 6 + mark, 0), paint);
    if (!straight) canvas.rotate(-off * math.pi / 180);
    canvas.drawLine(Offset(-half, 0), Offset(half, 0), paint);
  }

  @override
  bool shouldRepaint(LevelPainter old) => old.tilt != tilt;
}
