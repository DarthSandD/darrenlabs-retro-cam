import 'package:flutter_test/flutter_test.dart';
import 'package:retrocam/spring.dart';

void main() {
  test('rubberBand is zero at zero, symmetric, and capped at screen height', () {
    expect(rubberBand(0, 800), 0);
    expect(rubberBand(100, 800), greaterThan(0));
    expect(rubberBand(-100, 800), lessThan(0));
    expect(rubberBand(100, 800), closeTo(-rubberBand(-100, 800), 0.001));
    expect(rubberBand(100000, 800), lessThan(800));
    expect(rubberBand(100000, 800), greaterThan(700));
    expect(rubberBand(200, 800), greaterThan(rubberBand(100, 800)));
  });

  test('springFromResponse gives positive stiffness and damping, lower damping means less damping', () {
    final a = springFromResponse(response: 0.4, dampingFraction: 0.8);
    final b = springFromResponse(response: 0.4, dampingFraction: 0.6);
    expect(a.stiffness, greaterThan(0));
    expect(a.damping, greaterThan(0));
    expect(b.damping, lessThan(a.damping));
  });

  test('springStep converges to target and overshoots with low damping', () {
    var x = 0.0;
    var v = 0.0;
    for (var i = 0; i < 200; i++) {
      final step = springStep(x, v, 1.0, 100, 5, 0.016);
      x = step.$1;
      v = step.$2;
    }
    expect(x, closeTo(1.0, 0.05));
    // Low damping should overshoot at some point.
    x = 0.0;
    v = 0.0;
    var maxX = 0.0;
    for (var i = 0; i < 100; i++) {
      final step = springStep(x, v, 1.0, 100, 5, 0.016);
      x = step.$1;
      v = step.$2;
      if (x > maxX) maxX = x;
    }
    expect(maxX, greaterThan(1.0));
  });

  test('SpringCurve starts at 0, ends at 1, and overshoots with low damping', () {
    const curve = SpringCurve(response: 0.3, dampingFraction: 0.6, durationSeconds: 0.3);
    expect(curve.transform(0), 0);
    expect(curve.transform(1), 1);
    var maxValue = 0.0;
    for (var i = 0; i <= 20; i++) {
      final v = curve.transform(i / 20);
      if (v > maxValue) maxValue = v;
    }
    expect(maxValue, greaterThan(1.0));
    const sheet = SpringCurve(response: 0.5, dampingFraction: 0.9, durationSeconds: 0.4);
    expect(sheet.transform(0.5), greaterThan(0));
    expect(sheet.transform(0.5), lessThan(1.2));
  });
}
