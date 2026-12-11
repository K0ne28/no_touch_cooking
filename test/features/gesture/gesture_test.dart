import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:no_touch_cooking/features/gesture/domain/attention_gate.dart';
import 'package:no_touch_cooking/features/gesture/domain/gesture_event.dart';
import 'package:no_touch_cooking/features/gesture/domain/hand_geometry.dart';
import 'package:no_touch_cooking/features/gesture/domain/hand_pose_detector.dart';
import 'package:no_touch_cooking/features/gesture/domain/head_orientation.dart';
import 'package:no_touch_cooking/features/gesture/domain/landmarks.dart';
import 'package:no_touch_cooking/features/gesture/domain/swipe_detector.dart';

/// Fährt eine Bewegung von [from] nach [to] mit [fps] ab und gibt das erste Ergebnis zurück.
SwipeMatch? _move(
  SwipeDetector detector,
  Offset from,
  Offset to, {
  required int startMs,
  required int durationMs,
  required double fps,
  Vector3? palm,
  HandShape? shape,
}) {
  final frameMs = 1000 / fps;
  final frames = (durationMs / frameMs).round();
  for (var i = 0; i <= frames; i++) {
    final p = Offset.lerp(from, to, i / frames)!;
    final match = detector.update(startMs + (i * frameMs).round(), {
      'hand': TrackPoint(p, palmNormal: palm, shape: shape),
    });
    if (match != null) return match;
  }
  return null;
}

void main() {
  group('SwipeDetector', () {
    test('erkennt alle vier Richtungen auch bei 6 FPS', () {
      const center = Offset(0.6, 0.5);
      final cases = {
        GestureType.swipeRight: const Offset(0.95, 0.5),
        GestureType.swipeLeft: const Offset(0.25, 0.5),
        GestureType.swipeUp: const Offset(0.6, 0.15),
        GestureType.swipeDown: const Offset(0.6, 0.85),
      };
      for (final MapEntry(key: expected, value: target) in cases.entries) {
        final match = _move(SwipeDetector(), center, target, startMs: 0, durationMs: 400, fps: 6);
        expect(match?.type, expected, reason: '$expected');
      }
    });

    test('langsame oder kurze Bewegungen lösen nicht aus', () {
      expect(
        _move(SwipeDetector(), const Offset(0.2, 0.5), const Offset(0.8, 0.5), startMs: 0, durationMs: 4000, fps: 15),
        isNull,
      );
      expect(
        _move(SwipeDetector(), const Offset(0.5, 0.5), const Offset(0.6, 0.5), startMs: 0, durationMs: 200, fps: 15),
        isNull,
      );
    });

    test('diagonale Bewegung zählt nicht', () {
      expect(
        _move(SwipeDetector(), const Offset(0.2, 0.2), const Offset(0.6, 0.6), startMs: 0, durationMs: 300, fps: 15),
        isNull,
      );
    });

    test('Rückholbewegung innerhalb der Sperrzeit zählt nicht', () {
      final detector = SwipeDetector();
      final first = _move(
        detector,
        const Offset(0.3, 0.5),
        const Offset(0.8, 0.5),
        startMs: 0,
        durationMs: 300,
        fps: 15,
      );
      expect(first?.type, GestureType.swipeRight);
      final back = _move(
        detector,
        const Offset(0.8, 0.5),
        const Offset(0.3, 0.5),
        startMs: 400,
        durationMs: 300,
        fps: 15,
      );
      expect(back, isNull);
    });

    test('Erkennungslücke beginnt neue Bewegung', () {
      final detector = SwipeDetector();
      expect(detector.update(0, {'hand': const TrackPoint(Offset(0.2, 0.5))}), isNull);
      // Hand war 500 ms weg und taucht woanders wieder auf.
      expect(detector.update(500, {'hand': const TrackPoint(Offset(0.7, 0.5))}), isNull);
    });

    test('langsame Rückholbewegung nach der Sperrzeit zählt nicht', () {
      final detector = SwipeDetector(const SwipeSettings(reverseLockMs: 0));
      expect(
        _move(detector, const Offset(0.3, 0.5), const Offset(0.8, 0.5), startMs: 0, durationMs: 300, fps: 15)?.type,
        GestureType.swipeRight,
      );
      // 0,5 Bildkanten pro Sekunde liegt unter dem Mindesttempo.
      expect(
        _move(detector, const Offset(0.8, 0.5), const Offset(0.3, 0.5), startMs: 1000, durationMs: 1000, fps: 15),
        isNull,
      );
    });

    test('Gegenrichtung ist gesperrt, gleiche Richtung nicht', () {
      final detector = SwipeDetector();
      _move(detector, const Offset(0.3, 0.5), const Offset(0.8, 0.5), startMs: 0, durationMs: 300, fps: 15);
      expect(
        _move(detector, const Offset(0.8, 0.5), const Offset(0.3, 0.5), startMs: 800, durationMs: 300, fps: 15),
        isNull,
      );
      expect(
        _move(detector, const Offset(0.3, 0.5), const Offset(0.8, 0.5), startMs: 1200, durationMs: 300, fps: 15)?.type,
        GestureType.swipeRight,
      );
      expect(
        _move(detector, const Offset(0.8, 0.5), const Offset(0.3, 0.5), startMs: 3200, durationMs: 300, fps: 15)?.type,
        GestureType.swipeLeft,
      );
    });

    test('Zeigefinger: kleine Bewegung nach links/rechts zählt, hoch/runter nicht', () {
      expect(
        _move(
          SwipeDetector(),
          const Offset(0.5, 0.4),
          const Offset(0.62, 0.4),
          startMs: 0,
          durationMs: 250,
          fps: 10,
          shape: HandShape.pointing,
        )?.type,
        GestureType.fingerSwipeRight,
      );
      expect(
        _move(
          SwipeDetector(),
          const Offset(0.5, 0.4),
          const Offset(0.5, 0.2),
          startMs: 0,
          durationMs: 250,
          fps: 10,
          shape: HandShape.pointing,
        ),
        isNull,
      );
      // Dieselbe kleine Bewegung mit offener Hand reicht nicht.
      expect(
        _move(
          SwipeDetector(),
          const Offset(0.5, 0.4),
          const Offset(0.62, 0.4),
          startMs: 0,
          durationMs: 250,
          fps: 10,
          shape: HandShape.open,
        ),
        isNull,
      );
    });

    test('Zeigefinger: abwechselnd links/rechts im Sekundentakt wird erkannt', () {
      final detector = SwipeDetector();
      final types = <GestureType?>[];
      for (var i = 0; i < 4; i++) {
        final right = i.isEven;
        types.add(
          _move(
            detector,
            Offset(right ? 0.45 : 0.6, 0.4),
            Offset(right ? 0.6 : 0.45, 0.4),
            startMs: i * 1000,
            durationMs: 250,
            fps: 10,
            shape: HandShape.pointing,
          )?.type,
        );
      }
      expect(types, [
        GestureType.fingerSwipeRight,
        GestureType.fingerSwipeLeft,
        GestureType.fingerSwipeRight,
        GestureType.fingerSwipeLeft,
      ]);
    });

    test('Wischen mit Faust zählt nicht, mit offener Hand schon', () {
      expect(
        _move(
          SwipeDetector(),
          const Offset(0.3, 0.5),
          const Offset(0.8, 0.5),
          startMs: 0,
          durationMs: 300,
          fps: 15,
          shape: HandShape.other,
        ),
        isNull,
      );
      expect(
        _move(
          SwipeDetector(),
          const Offset(0.3, 0.5),
          const Offset(0.8, 0.5),
          startMs: 0,
          durationMs: 300,
          fps: 15,
          shape: HandShape.open,
        )?.type,
        GestureType.swipeRight,
      );
    });

    test('Handfläche in Bewegungsrichtung: Rückseite voran zählt nicht', () {
      const settings = SwipeSettings(palmRule: PalmRule.leading);
      const palmRight = (x: 1.0, y: 0.0, z: 0.0);
      expect(
        _move(
          SwipeDetector(settings),
          const Offset(0.3, 0.5),
          const Offset(0.8, 0.5),
          startMs: 0,
          durationMs: 300,
          fps: 15,
          palm: palmRight,
        )?.type,
        GestureType.swipeRight,
      );
      expect(
        _move(
          SwipeDetector(settings),
          const Offset(0.8, 0.5),
          const Offset(0.3, 0.5),
          startMs: 0,
          durationMs: 300,
          fps: 15,
          palm: palmRight,
        ),
        isNull,
      );
    });
  });

  test('Handflächen-Normale zeigt bei rechter Hand frontal zur Kamera', () {
    // Rechte Hand, Handfläche zur Kamera, ungespiegelt: Daumenseite rechts im Bild.
    final lm = List.filled(21, const Landmark(0.5, 0.5, 0));
    lm[HandLandmarkIndex.wrist] = const Landmark(0.5, 0.8, 0);
    lm[HandLandmarkIndex.indexMcp] = const Landmark(0.55, 0.6, 0);
    lm[HandLandmarkIndex.pinkyMcp] = const Landmark(0.45, 0.6, 0);
    final hand = HandDetection(handedness: 'Right', score: 1, landmarks: lm);
    const size = Size(640, 480);
    expect(palmNormal(hand, size, mirrored: false)!.z, closeTo(-1, 1e-9));

    // Gespiegelte Koordinaten der gleichen Hand ergeben dieselbe Richtung.
    final mirrored = HandDetection(
      handedness: 'Right',
      score: 1,
      landmarks: [for (final l in lm) Landmark(1 - l.x, l.y, l.z)],
    );
    expect(palmNormal(mirrored, size, mirrored: true)!.z, closeTo(-1, 1e-9));
  });

  group('HandPoseDetector', () {
    RecognizedPose pose(String gesture, {double score = 0.9, double palmAngle = 5}) => (
      gesture: gesture,
      score: score,
      palmAngleDeg: palmAngle,
      extendedFingers: gesture == CannedGesture.openPalm ? 4 : 0,
    );

    test('Daumen hoch muss gehalten werden und feuert nur einmal', () {
      final detector = HandPoseDetector();
      expect(detector.update(0, {'h': pose(CannedGesture.thumbUp)}), isNull);
      expect(detector.update(100, {'h': pose(CannedGesture.thumbUp)}), isNull);
      expect(detector.update(200, {'h': pose(CannedGesture.thumbUp)})?.type, GestureType.thumbsUp);
      expect(detector.update(1500, {'h': pose(CannedGesture.thumbUp)}), isNull);
    });

    test('unsichere Erkennung zählt nicht', () {
      final detector = HandPoseDetector();
      for (var t = 0; t <= 600; t += 100) {
        expect(detector.update(t, {'h': pose(CannedGesture.thumbUp, score: 0.4)}), isNull);
      }
    });

    test('Hand schließen braucht vorher eine stabile offene Handfläche', () {
      final detector = HandPoseDetector();
      expect(detector.update(0, {'h': pose(CannedGesture.closedFist)}), isNull);
      expect(detector.update(100, {'h': pose(CannedGesture.closedFist)}), isNull);

      // Nur ein Bild offene Hand reicht nicht.
      expect(detector.update(200, {'h': pose(CannedGesture.openPalm)}), isNull);
      expect(detector.update(300, {'h': pose(CannedGesture.closedFist)}), isNull);

      expect(detector.update(400, {'h': pose(CannedGesture.openPalm)}), isNull);
      expect(detector.update(500, {'h': pose(CannedGesture.openPalm)}), isNull);
      expect(detector.update(700, {'h': pose(CannedGesture.closedFist)})?.type, GestureType.closeHand);
    });

    test('schräg gehaltene Handfläche zählt nicht als offene Hand', () {
      final detector = HandPoseDetector();
      detector.update(0, {'h': pose(CannedGesture.openPalm, palmAngle: 40)});
      detector.update(100, {'h': pose(CannedGesture.openPalm, palmAngle: 40)});
      expect(detector.update(300, {'h': pose(CannedGesture.closedFist)}), isNull);
    });

    test('nach forgetOpenPalms (z. B. nach Wischen) löst die Faust nichts aus', () {
      final detector = HandPoseDetector();
      detector.update(0, {'h': pose(CannedGesture.openPalm)});
      detector.update(100, {'h': pose(CannedGesture.openPalm)});
      detector.forgetOpenPalms();
      expect(detector.update(300, {'h': pose(CannedGesture.closedFist)}), isNull);
    });

    test('zu langsames Schließen zählt nicht', () {
      final detector = HandPoseDetector();
      detector.update(0, {'h': pose(CannedGesture.openPalm)});
      detector.update(100, {'h': pose(CannedGesture.openPalm)});
      expect(detector.update(1500, {'h': pose(CannedGesture.closedFist)}), isNull);
    });
  });

  test('Handform: offen, Faust und Zeigefinger', () {
    const size = Size(640, 480);
    HandDetection hand(Set<int> extendedTips) {
      final lm = List.filled(21, const Landmark(0.5, 0.8, 0));
      for (final (tip, pip) in [(8, 6), (12, 10), (16, 14), (20, 18)]) {
        final x = 0.4 + tip / 100;
        lm[pip] = Landmark(x, 0.6, 0);
        // Gestreckt: Spitze weit über dem Mittelgelenk, eingerollt: Spitze zurück Richtung Handgelenk.
        lm[tip] = Landmark(x, extendedTips.contains(tip) ? 0.45 : 0.68, 0);
      }
      return HandDetection(handedness: 'Right', score: 1, landmarks: lm);
    }

    expect(extendedFingerCount(hand({8, 12, 16, 20}), size), 4);
    expect(extendedFingerCount(hand({}), size), 0);
    expect(handShape(hand({8, 12, 16, 20}), size), HandShape.open);
    expect(handShape(hand({8}), size), HandShape.pointing);
    expect(handShape(hand({}), size), HandShape.other);
    expect(handShape(hand({8, 12}), size), HandShape.other);
  });

  group('Kopfausrichtung', () {
    PoseDetection face({required double noseX, double leftEarX = 0.6, double rightEarX = 0.4}) {
      final lm = List.filled(33, const Landmark(0.5, 0.5, 0, visibility: 0.9));
      lm[PoseLandmarkIndex.nose] = Landmark(noseX, 0.4, 0, visibility: 0.9);
      lm[PoseLandmarkIndex.leftEar] = Landmark(leftEarX, 0.38, 0, visibility: 0.9);
      lm[PoseLandmarkIndex.rightEar] = Landmark(rightEarX, 0.38, 0, visibility: 0.9);
      return PoseDetection(landmarks: lm, worldLandmarks: const []);
    }

    const size = Size(640, 480);

    test('Pose: frontal ist 0°, Nase auf halbem Ohrabstand versetzt ist 45°', () {
      expect(headOrientationFromPose(face(noseX: 0.5), size)!.deviationDeg, closeTo(0, 1e-9));
      expect(headOrientationFromPose(face(noseX: 0.6), size)!.deviationDeg, closeTo(45, 1e-9));
    });

    test('Matrix: Drehung um die Hochachse', () {
      const angle = 30 * math.pi / 180;
      // Spaltenweise abgelegte Rotation um y.
      final m = <double>[
        math.cos(angle), 0, -math.sin(angle), 0, //
        0, 1, 0, 0,
        math.sin(angle), 0, math.cos(angle), 0,
        0, 0, -50, 1,
      ];
      final head = headOrientationFromMatrix(m)!;
      expect(head.deviationDeg, closeTo(30, 1e-6));
      expect(head.yawDeg.abs(), closeTo(30, 1e-6));
      expect(head.pitchDeg, closeTo(0, 1e-6));
    });
  });

  test('Gate und Ampel', () {
    expect(classifyAttention(null, 25), Attention.unknown);
    expect(classifyAttention(20, 25), Attention.facing);
    expect(classifyAttention(30, 25), Attention.partly);
    expect(classifyAttention(40, 25), Attention.away);

    expect(GateMode.off.passes(face: Attention.away, shoulders: Attention.unknown), isTrue);
    expect(GateMode.face.passes(face: Attention.facing, shoulders: Attention.away), isTrue);
    expect(GateMode.both.passes(face: Attention.facing, shoulders: Attention.partly), isFalse);
  });

  test('GateHold lässt Gesten kurz nach offenem Gate noch zu', () {
    final hold = GateHold(graceMs: 1000);
    expect(hold.allows(0, open: false), isFalse);
    hold.record(100, open: true);
    hold.record(300, open: false);
    expect(hold.allows(900, open: false), isTrue);
    expect(hold.allows(1200, open: false), isFalse);
  });
}
