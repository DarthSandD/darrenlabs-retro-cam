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
const Color kActive = Color(0xFFFFD54A);
const Color kButton = Color(0xFF1E1E20);

/// Every control is at least this large to touch.
const double kTouch = 48;

enum Glyph { controls, level, styles, grain, exposure, flip }

class GlyphIcon extends StatelessWidget {
  const GlyphIcon(this.glyph, {super.key, this.size = 28, this.color = kInk});
  final Glyph glyph;
  final double size;
  final Color color;
  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.square(size), painter: _GlyphPainter(glyph, color));
}

class _GlyphPainter extends CustomPainter {
  const _GlyphPainter(this.glyph, this.color);
  final Glyph glyph;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final u = size.width / 28;
    final fill = Paint()..color = color;
    final line = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2 * u
      ..strokeCap = StrokeCap.round;
    final c = size.center(Offset.zero);
    switch (glyph) {
      case Glyph.controls:
        for (final dx in const [-7.5, 0.0, 7.5]) {
          for (final dy in const [-3.75, 3.75]) {
            canvas.drawCircle(c + Offset(dx * u, dy * u), 2.6 * u, fill);
          }
        }
      case Glyph.level:
        canvas.drawCircle(c, 9 * u, line);
        canvas.drawLine(c - Offset(13 * u, 0), c + Offset(13 * u, 0), line);
      case Glyph.exposure:
        canvas.drawLine(c + Offset(-7.5 * u, -3.5 * u), c + Offset(7.5 * u, -3.5 * u), line);
        canvas.drawLine(c + Offset(0, -11 * u), c + Offset(0, 4 * u), line);
        canvas.drawLine(c + Offset(-7.5 * u, 10 * u), c + Offset(7.5 * u, 10 * u), line);
      case Glyph.styles:
        for (var x = -2; x <= 2; x++) {
          for (var y = -2; y <= 2; y++) {
            final cross = x == 0 || y == 0;
            canvas.drawCircle(c + Offset(x * 5.2 * u, y * 5.2 * u), (cross ? 1.7 : 1.0) * u, fill);
          }
        }
      case Glyph.grain:
        // Scattered specks inside a round frame.
        canvas.drawCircle(c, 12 * u, line..strokeWidth = 1.6 * u);
        const specks = [
          (-6.0, -4.0, 1.4), (-1.5, -7.0, 1.0), (4.0, -5.5, 1.6), (7.5, -1.0, 1.0), (1.0, -1.5, 1.5),
          (-4.0, 1.5, 1.0), (-7.5, 3.5, 1.3), (-1.5, 5.5, 1.6), (4.5, 3.0, 1.1), (3.0, 8.0, 1.2),
        ];
        for (final (x, y, r) in specks) {
          canvas.drawCircle(c + Offset(x * u, y * u), r * u, fill);
        }
      case Glyph.flip:
        final box = Rect.fromCircle(center: c, radius: 9.5 * u);
        for (final start in [0.0, math.pi]) {
          canvas.drawArc(box, start + 0.35, math.pi - 0.95, false, line);
          // Arrow head at the end of each half circle.
          final end = start + math.pi - 0.6;
          final tip = c + Offset(math.cos(end), math.sin(end)) * 9.5 * u;
          final along = Offset(-math.sin(end), math.cos(end));
          final out = Offset(math.cos(end), math.sin(end));
          canvas.drawPath(
            Path()
              ..addPolygon([tip + along * 5 * u, tip + out * 4 * u, tip - out * 4 * u], true),
            fill,
          );
        }
    }
  }

  @override
  bool shouldRepaint(_GlyphPainter old) => old.glyph != glyph || old.color != color;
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
            child: FittedBox(child: Text(label, style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600))),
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
    canvas.drawRRect(r, Paint()..color = color..style = PaintingStyle.stroke..strokeWidth = 2);
    final clear = Paint()..blendMode = BlendMode.clear;
    canvas.drawRect(Rect.fromLTRB(w * 0.34, 0, w * 0.66, h), clear);
    canvas.drawRect(Rect.fromLTRB(0, h * 0.34, w, h * 0.66), clear);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_BracketPainter old) => old.color != color;
}

/// A round button on the black area under the preview.
class RoundButton extends StatelessWidget {
  const RoundButton({super.key, required this.label, required this.child, required this.onTap, this.onLongPress, this.active = false, this.size = 56});
  final String label;
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final bool active;
  final double size;
  @override
  Widget build(BuildContext context) => Tooltip(
        message: label,
        // A long press belongs to the button itself where it has one.
        triggerMode: onLongPress == null ? TooltipTriggerMode.longPress : TooltipTriggerMode.manual,
        child: Semantics(
          button: true,
          selected: active,
          child: GestureDetector(
            onTap: onTap,
            onLongPress: onLongPress,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              width: size,
              height: size,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(shape: BoxShape.circle, color: kButton, border: Border.all(color: active ? kActive : Colors.white.withValues(alpha: 0.10), width: active ? 1.5 : 1)),
              child: Center(child: child),
            ),
          ),
        ),
      );
}

/// One control in the sheet. Switched on means yellow. A control that
/// has no effect in the current mode is dimmed and does not react.
class SheetControl extends StatelessWidget {
  const SheetControl({super.key, required this.label, required this.icon, required this.onTap, this.active = false, this.enabled = true, this.value});
  final String label;
  final Widget Function(Color color) icon;
  final VoidCallback onTap;
  final bool active;
  final bool enabled;

  /// For screen readers, where the picture shows more than on or off.
  final String? value;

  @override
  Widget build(BuildContext context) {
    final color = active && enabled ? kActive : kInk;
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
                width: 68,
                height: 68,
                decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.black.withValues(alpha: 0.42)),
                child: Center(child: icon(color)),
              ),
              const SizedBox(height: 9),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(label, maxLines: 1, style: TextStyle(color: color, fontSize: 12.5, letterSpacing: 1.1, height: 1.2, fontWeight: FontWeight.w500)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Dark glass. The camera picture is a native texture that some phones
/// do not let Flutter blur, so the tint alone has to keep text readable.
class GlassPanel extends StatelessWidget {
  const GlassPanel({super.key, required this.child, this.radius = 24, this.tint = 0.55, this.padding = EdgeInsets.zero});
  final Widget child;
  final double radius;
  final double tint;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 20, sigmaY: 20),
          child: CustomPaint(
            foregroundPainter: _RimPainter(radius),
            child: Container(
              padding: padding,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [const Color(0xFF3A3A3C).withValues(alpha: tint), const Color(0xFF1C1C1E).withValues(alpha: math.min(1, tint + 0.28))],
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
        ..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.white.withValues(alpha: 0.38), Colors.white.withValues(alpha: 0.10)]).createShader(rect),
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
                width: i == lit ? 52 : 44,
                height: kTouch,
                child: Center(
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    width: i == lit ? 42 : 30,
                    height: i == lit ? 42 : 30,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.black.withValues(alpha: i == lit ? 0.55 : 0.30)),
                    alignment: Alignment.center,
                    child: Text(
                      zoomLabel(i == lit ? zoom : stop, active: i == lit),
                      style: TextStyle(color: i == lit ? kActive : kInk, fontSize: i == lit ? 14 : 12.5, fontWeight: FontWeight.w600),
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

/// VIDEO and PHOTO in one pill, the chosen one raised and yellow.
class ModeSwitch extends StatelessWidget {
  const ModeSwitch({super.key, required this.video, required this.onChanged});
  final bool video;
  final ValueChanged<bool> onChanged;
  @override
  Widget build(BuildContext context) {
    Widget half(String text, bool value) {
      final on = video == value;
      return Expanded(
        child: Semantics(
          button: true,
          selected: on,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => onChanged(value),
            child: Center(
              child: Text(text, style: TextStyle(color: on ? kActive : kInk.withValues(alpha: 0.85), fontSize: 13.5, letterSpacing: 0.8, fontWeight: on ? FontWeight.w600 : FontWeight.w500)),
            ),
          ),
        ),
      );
    }

    return Container(
      width: 196,
      height: 52,
      decoration: BoxDecoration(color: kButton, borderRadius: BorderRadius.circular(26), border: Border.all(color: Colors.white.withValues(alpha: 0.10))),
      padding: const EdgeInsets.all(4),
      child: Stack(
        children: [
          AnimatedAlign(
            duration: MediaQuery.of(context).disableAnimations ? Duration.zero : const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: video ? Alignment.centerLeft : Alignment.centerRight,
            child: FractionallySizedBox(
              widthFactor: 0.5,
              heightFactor: 1,
              child: DecoratedBox(decoration: BoxDecoration(color: const Color(0xFF38383B), borderRadius: BorderRadius.circular(22), border: Border.all(color: Colors.white.withValues(alpha: 0.14)))),
            ),
          ),
          Row(children: [half('VIDEO', true), half('PHOTO', false)]),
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
