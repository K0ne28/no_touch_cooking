import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/attention_gate.dart';
import '../domain/gesture_event.dart';
import '../domain/gesture_settings.dart';
import '../domain/hand_geometry.dart';
import '../domain/hand_pose_detector.dart';
import '../domain/head_orientation.dart';
import '../domain/landmarks.dart';
import '../domain/shoulder_orientation.dart';
import '../domain/swipe_detector.dart';
import '../domain/vision_config.dart';
import 'vision_providers.dart';

final gestureSettingsProvider = NotifierProvider<GestureSettingsNotifier, GestureSettings>(GestureSettingsNotifier.new);

final orientationProvider = Provider<OrientationState>((ref) {
  final results = ref.watch(visionResultsProvider);
  final config = ref.watch(visionConfigProvider);
  final settings = ref.watch(gestureSettingsProvider);

  final poseResult = results.pose;
  final pose = poseResult?.poses.firstOrNull;

  HeadOrientation? head;
  if (config.faceSource == FaceSource.faceLandmarker) {
    final matrix = results.face?.faces.firstOrNull?.transformationMatrix;
    head = matrix == null ? null : headOrientationFromMatrix(matrix);
  } else if (pose != null) {
    head = headOrientationFromPose(pose, poseResult!.imageSize);
  }

  final shoulders = pose == null ? null : shoulderOrientation(pose);
  final reliableShoulders = shoulders != null && shoulders.visibility >= 0.5 ? shoulders : null;

  final faceAttention = classifyAttention(head?.deviationDeg, settings.faceMaxAngleDeg);
  final shoulderAttention = classifyAttention(reliableShoulders?.angleDeg, settings.shoulderMaxAngleDeg);
  return OrientationState(
    head: head,
    shoulders: reliableShoulders,
    faceAttention: faceAttention,
    shoulderAttention: shoulderAttention,
    gateMode: settings.gateMode,
    gateOpen: settings.gateMode.passes(face: faceAttention, shoulders: shoulderAttention),
  );
});

final gestureProvider = NotifierProvider<GestureNotifier, GestureState>(GestureNotifier.new);

class GestureSettingsNotifier extends Notifier<GestureSettings> {
  @override
  GestureSettings build() => const GestureSettings();

  void change(GestureSettings Function(GestureSettings settings) update) {
    state = update(state);
  }
}

class OrientationState {
  const OrientationState({
    required this.head,
    required this.shoulders,
    required this.faceAttention,
    required this.shoulderAttention,
    required this.gateMode,
    required this.gateOpen,
  });

  final HeadOrientation? head;
  final ShoulderOrientation? shoulders;
  final Attention faceAttention;
  final Attention shoulderAttention;
  final GateMode gateMode;
  final bool gateOpen;
}

class GestureState {
  const GestureState({this.latest, this.history = const []});

  final GestureEvent? latest;

  /// Neueste zuerst.
  final List<GestureEvent> history;
}

class GestureNotifier extends Notifier<GestureState> {
  static const _historyLength = 20;

  final _swipe = SwipeDetector();
  final _handPose = HandPoseDetector();
  final _gateHold = GateHold();
  final _clock = Stopwatch()..start();
  var _nextId = 0;
  var _lastEmitMs = -1 << 30;

  @override
  GestureState build() {
    _applySettings(ref.read(gestureSettingsProvider));
    ref.listen(gestureSettingsProvider, (_, settings) => _applySettings(settings));
    ref.listen(
      orientationProvider,
      (_, orientation) => _gateHold.record(_clock.elapsedMilliseconds, open: orientation.gateOpen),
      fireImmediately: true,
    );
    ref.listen(visionConfigProvider, (previous, next) {
      if (previous?.mode != next.mode) {
        _swipe.reset();
        _handPose.reset();
      }
    });
    ref.listen(visionResultsProvider.select((s) => s.hand), (_, hand) {
      if (hand != null) _onHand(hand);
    });
    ref.listen(visionResultsProvider.select((s) => s.pose), (_, pose) {
      if (pose != null) _onPose(pose);
    });
    return const GestureState();
  }

  void clearHistory() => state = const GestureState();

  void _applySettings(GestureSettings settings) {
    _swipe.settings = settings.swipe;
    _handPose.settings = settings.handPose;
    _gateHold.graceMs = settings.gateGraceMs;
  }

  /// true, wenn Gesten gerade zählen – auch während der Nachlaufzeit des Gates.
  bool gateAllowsNow() => _gateHold.allows(_clock.elapsedMilliseconds, open: ref.read(orientationProvider).gateOpen);

  void _onHand(HandResult result) {
    if (!ref.read(visionConfigProvider).mode.usesHandModel) return;

    final mirrored = ref.read(visionConfigProvider).lensFacing == LensFacing.front;
    final points = <String, TrackPoint>{};
    final poses = <String, RecognizedPose>{};
    final labels = <String, String>{};
    for (final (i, hand) in result.hands.indexed) {
      final id = hand.handedness.isEmpty ? 'Hand ${i + 1}' : 'Hand ${_side(hand.handedness)}';
      final handLabel = switch (hand.handedness) {
        'Left' => 'linke Hand',
        'Right' => 'rechte Hand',
        _ => 'Hand ${i + 1}',
      };
      final normal = palmNormal(hand, result.imageSize, mirrored: mirrored);
      final fingers = extendedFingerCount(hand, result.imageSize);
      final shape = handShape(hand, result.imageSize);
      // Zeigefinger: Fingerspitze verfolgen (kleine Bewegungen), eigene Spur, damit der
      // Wechsel des verfolgten Punktes keinen Sprung erzeugt.
      final pointing = shape == HandShape.pointing;
      final trackId = pointing ? '$id (Zeigefinger)' : id;
      points[trackId] = TrackPoint(
        _toShortSideUnits(
          hand.landmarks[pointing ? HandLandmarkIndex.indexTip : HandLandmarkIndex.middleMcp],
          result.imageSize,
        ),
        palmNormal: normal,
        shape: shape,
      );
      labels[trackId] = '${pointing ? 'Zeigefinger' : 'offene Hand'} · $handLabel';
      labels[id] = handLabel;
      poses[id] = (
        gesture: hand.gesture,
        score: hand.gestureScore,
        palmAngleDeg: normal == null ? null : palmAngleToCameraDeg(normal),
        extendedFingers: fingers,
      );
    }

    final swipe = _swipe.update(result.timestampMs, points);
    if (swipe != null) {
      _handPose.forgetOpenPalms();
      _emit(swipe.type, labels[swipe.trackId] ?? swipe.trackId);
    }
    final pose = _handPose.update(result.timestampMs, poses);
    if (pose != null) _emit(pose.type, labels[pose.handId] ?? pose.handId);
  }

  /// Im Eco-Modus läuft kein Hand-Modell, dann werden die Handgelenke des Pose-Modells verfolgt.
  void _onPose(PoseResult result) {
    if (ref.read(visionConfigProvider).mode.usesHandModel) return;
    final pose = result.poses.firstOrNull;
    final points = <String, TrackPoint>{};
    if (pose != null) {
      for (final (index, name) in [
        (PoseLandmarkIndex.leftWrist, 'Handgelenk links'),
        (PoseLandmarkIndex.rightWrist, 'Handgelenk rechts'),
      ]) {
        final wrist = pose.landmarks[index];
        if ((wrist.visibility ?? 0) >= 0.5) points[name] = TrackPoint(_toShortSideUnits(wrist, result.imageSize));
      }
    }
    final swipe = _swipe.update(result.timestampMs, points);
    if (swipe != null) _emit(swipe.type, swipe.trackId);
  }

  void _emit(GestureType type, String source) {
    // Mindestpause zwischen zwei Gesten, auch über verschiedene Gestenarten hinweg.
    final now = _clock.elapsedMilliseconds;
    if (now - _lastEmitMs < ref.read(gestureSettingsProvider).minGapMs) return;
    _lastEmitMs = now;

    final event = GestureEvent(
      id: _nextId++,
      type: type,
      time: DateTime.now(),
      source: source,
      accepted: gateAllowsNow(),
    );
    state = GestureState(latest: event, history: [event, ...state.history.take(_historyLength - 1)]);
  }

  static String _side(String handedness) => handedness == 'Left' ? 'links' : 'rechts';

  /// Normierte Bildkoordinaten → Einheiten der kurzen Bildkante, damit Wege in x und y vergleichbar sind.
  static Offset _toShortSideUnits(Landmark lm, Size imageSize) {
    final shortSide = math.min(imageSize.width, imageSize.height);
    return Offset(lm.x * imageSize.width / shortSide, lm.y * imageSize.height / shortSide);
  }
}
