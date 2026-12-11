import 'dart:math' as math;

/// SafeFall: a possible fall is a hard jolt (often after a moment of free
/// fall) followed by the phone lying still. A phone dropped on the ground
/// looks the same, so a detection only starts a countdown that the person
/// can cancel; it never calls for help by itself at once.

const gravity = 9.81;

/// One reading: acceleration with gravity (m/s²) and rotation speed (rad/s).
class MotionSample {
  const MotionSample(this.t, this.ax, this.ay, this.az, [this.gyro = 0]);

  /// Milliseconds since any fixed moment.
  final int t;
  final double ax, ay, az;
  final double gyro;

  double get g => math.sqrt(ax * ax + ay * ay + az * az) / gravity;
}

class FallDetectorConfig {
  const FallDetectorConfig({
    this.freeFallG = 0.45,
    this.impactG = 2.5,
    this.strongImpactG = 3.5,
    this.freeFallBeforeImpactMs = 1000,
    this.settleMs = 1500,
    this.stillMs = 3000,
    this.giveUpMs = 12000,
    this.movingG = 0.25,
    this.movingGyro = 0.8,
  });

  final double freeFallG;

  /// A jolt this hard counts as an impact after a free fall...
  final double impactG;

  /// ...and this hard even without one.
  final double strongImpactG;
  final int freeFallBeforeImpactMs;

  /// Bounces right after the impact are ignored.
  final int settleMs;

  /// How long the phone must lie still.
  final int stillMs;

  /// If the person keeps moving this long after the impact, all is well.
  final int giveUpMs;
  final double movingG;
  final double movingGyro;
}

enum FallPhase { watching, afterImpact }

class FallDetector {
  FallDetector([this.config = const FallDetectorConfig()]);
  final FallDetectorConfig config;

  FallPhase phase = FallPhase.watching;
  int? _freeFallAt;
  int? _impactAt;
  int? _quietFrom;
  double peakG = 0;

  void reset() {
    phase = FallPhase.watching;
    _freeFallAt = null;
    _impactAt = null;
    _quietFrom = null;
    peakG = 0;
  }

  /// True once, when a possible fall is recognised.
  bool add(MotionSample s) {
    final c = config;
    final g = s.g;
    switch (phase) {
      case FallPhase.watching:
        if (g < c.freeFallG) _freeFallAt = s.t;
        final afterFreeFall = _freeFallAt != null &&
            s.t - _freeFallAt! <= c.freeFallBeforeImpactMs;
        if ((g >= c.impactG && afterFreeFall) || g >= c.strongImpactG) {
          phase = FallPhase.afterImpact;
          _impactAt = s.t;
          _quietFrom = null;
          peakG = g;
        }
        return false;
      case FallPhase.afterImpact:
        final since = s.t - _impactAt!;
        peakG = math.max(peakG, g);
        if (since < c.settleMs) return false;
        if (since > c.giveUpMs) {
          reset();
          return false;
        }
        final moving =
            (g - 1).abs() > c.movingG || s.gyro > c.movingGyro;
        if (moving || _quietFrom == null) {
          _quietFrom = s.t;
          return false;
        }
        if (s.t - _quietFrom! >= c.stillMs) {
          reset();
          return true;
        }
        return false;
    }
  }
}
