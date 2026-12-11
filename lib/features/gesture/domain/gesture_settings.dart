import 'attention_gate.dart';
import 'hand_pose_detector.dart';
import 'swipe_detector.dart';

class GestureSettings {
  const GestureSettings({
    this.gateMode = GateMode.face,
    this.faceMaxAngleDeg = 25,
    this.shoulderMaxAngleDeg = 35,
    this.gateGraceMs = 1000,
    this.minGapMs = 300,
    this.swipe = const SwipeSettings(),
    this.handPose = const HandPoseSettings(),
  });

  final GateMode gateMode;

  /// Nach einer erkannten Geste wird so lange keine weitere Geste erkannt.
  final int minGapMs;

  /// So lange zählen Gesten noch, nachdem die Ausrichtung zuletzt in Ordnung war.
  final int gateGraceMs;

  /// Grenzwinkel, bis zu dem das Gesicht als "zum Tablet gerichtet" gilt.
  final double faceMaxAngleDeg;

  /// Grenzwinkel für die Schulterausrichtung.
  final double shoulderMaxAngleDeg;

  final SwipeSettings swipe;
  final HandPoseSettings handPose;

  GestureSettings copyWith({
    GateMode? gateMode,
    double? faceMaxAngleDeg,
    double? shoulderMaxAngleDeg,
    int? gateGraceMs,
    int? minGapMs,
    SwipeSettings? swipe,
    HandPoseSettings? handPose,
  }) => GestureSettings(
    gateMode: gateMode ?? this.gateMode,
    faceMaxAngleDeg: faceMaxAngleDeg ?? this.faceMaxAngleDeg,
    shoulderMaxAngleDeg: shoulderMaxAngleDeg ?? this.shoulderMaxAngleDeg,
    gateGraceMs: gateGraceMs ?? this.gateGraceMs,
    minGapMs: minGapMs ?? this.minGapMs,
    swipe: swipe ?? this.swipe,
    handPose: handPose ?? this.handPose,
  );
}
