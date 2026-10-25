import 'dart:math' as math;

import 'package:flutter/animation.dart';
import 'package:flutter/physics.dart';

/// Spring animation system, implemented in Flutter, not iOS.
/// The four pieces from the lesson, in one place:
///
/// 1. Spring physics, not easing curves. The core equation is damped
/// harmonic motion: mass * acceleration = -stiffness * (x - target)
/// - damping * velocity. Flutter's SpringSimulation solves that equation
/// per frame, so widgets use animateWithSpring below, not a Curve.
/// 2. Rubber-band scrolling. See rubberBand, the UIKit form
/// f(x, d, c) = (x * d * c) / (d + c * x), with c around 0.55. It has a
/// ceiling of one screen height d: pulling further barely moves it.
/// Flutter's BouncingScrollPhysics does the same for scroll views, and
/// the strip, Darkroom, Picker, and Album lists all use it.
/// 3. Interruptibility. animateWithSpring always starts from the live
/// on-screen value (controller.value) and carries the current velocity
/// (controller.velocity) into the new spring, never cutting it to zero.
/// 4. Momentum on release. Scroll views use BouncingScrollPhysics, which
/// keeps ballistic momentum on flick and then settles with a spring.
/// Reduce Motion is respected by callers: when
/// MediaQuery.disableAnimations is true, they jump to the target
/// instead of springing, which is the crossfade / no-motion fallback.

/// SpringDescription from iOS-style response (seconds to settle) and
/// dampingFraction (1 = no overshoot, lower = more overshoot).
/// stiffness = (2 * pi / response)^2 * mass, damping =
/// 2 * dampingFraction * sqrt(stiffness * mass).
SpringDescription springFromResponse({double response = 0.4, double dampingFraction = 0.8, double mass = 1.0}) {
  final omega = 2 * math.pi / response;
  final stiffness = omega * omega * mass;
  final damping = 2 * dampingFraction * math.sqrt(stiffness * mass);
  return SpringDescription(mass: mass, stiffness: stiffness, damping: damping);
}

/// Button press: response 0.2, damping 0.7.
SpringDescription get buttonSpring => springFromResponse(response: 0.2, dampingFraction: 0.7);

/// Sheet / menu: response 0.5, damping 0.9.
SpringDescription get sheetSpring => springFromResponse(response: 0.5, dampingFraction: 0.9);

/// Playful pop: response 0.3, damping 0.6.
SpringDescription get popSpring => springFromResponse(response: 0.3, dampingFraction: 0.6);

/// Default spring from the lesson example: response 0.4, damping 0.8.
SpringDescription get defaultSpring => springFromResponse(response: 0.4, dampingFraction: 0.8);

/// Animate a controller to target with a real spring, starting from its
/// live value and velocity. This is what makes the animation grabbable
/// mid-flight: a new toggle does not restart from the old target.
Future<void> animateWithSpring(AnimationController controller, double target, SpringDescription spring) {
  return controller.animateWith(SpringSimulation(spring, controller.value, target, controller.velocity));
}

/// Pure Dart spring integrator, the same loop as the lesson's JS version,
/// with dt clamped so a long frame cannot explode the spring.
/// Returns (newX, newVelocity).
(double, double) springStep(double x, double velocity, double target, double stiffness, double damping, double dt) {
  final clampedDt = dt.clamp(0.0, 0.05);
  final newVelocity = velocity + (-stiffness * (x - target) - damping * velocity) * clampedDt;
  final newX = x + newVelocity * clampedDt;
  return (newX, newVelocity);
}

/// Rubber-band offset for pulling past the end. x is pull distance,
/// d is screen height (the ceiling), c is around 0.55. Pulling further
/// gives less and less extra offset, and it never passes d.
double rubberBand(double x, double d, [double c = 0.55]) {
  if (x == 0 || d <= 0) return 0;
  final sign = x < 0 ? -1.0 : 1.0;
  final ax = x.abs();
  return sign * (ax * d * c) / (d + c * ax);
}

/// A Curve that follows the same damped harmonic motion equation, for
/// the AnimatedSwitcher / AnimatedSize panels that take a Curve rather
/// than a SpringSimulation. It is not an easing curve: position is the
/// closed-form spring solution, with overshoot when dampingFraction < 1.
/// durationSeconds is the animation duration the Curve is used with,
/// so time = t * durationSeconds. For X/Y motion, use one SpringCurve
/// per axis, because X and Y can have different velocities and targets.
class SpringCurve extends Curve {
  const SpringCurve({this.response = 0.4, this.dampingFraction = 0.8, this.durationSeconds = 0.4});
  final double response;
  final double dampingFraction;
  final double durationSeconds;

  @override
  double transform(double t) {
    if (t <= 0) return 0;
    if (t >= 1) return 1;
    final omega = 2 * math.pi / response;
    final time = t * durationSeconds;
    final zeta = dampingFraction;
    if (zeta >= 1) {
      return 1 - math.exp(-omega * time) * (1 + omega * time);
    }
    final omegaD = omega * math.sqrt(1 - zeta * zeta);
    final expTerm = math.exp(-zeta * omega * time);
    return 1 - expTerm * (math.cos(omegaD * time) + (zeta / math.sqrt(1 - zeta * zeta)) * math.sin(omegaD * time));
  }
}

/// Sheet spring as a Curve, for panels.
const sheetCurve = SpringCurve(response: 0.5, dampingFraction: 0.9, durationSeconds: 0.4);

/// Playful pop spring as a Curve, for small icons.
const popCurve = SpringCurve(response: 0.3, dampingFraction: 0.6, durationSeconds: 0.3);
