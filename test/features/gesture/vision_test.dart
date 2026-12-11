import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:no_touch_cooking/features/gesture/data/vision_channel.dart';
import 'package:no_touch_cooking/features/gesture/domain/fps_counter.dart';
import 'package:no_touch_cooking/features/gesture/domain/landmarks.dart';
import 'package:no_touch_cooking/features/gesture/domain/shoulder_orientation.dart';
import 'package:no_touch_cooking/features/gesture/presentation/overlay_geometry.dart';

PoseDetection _poseWithShoulders(Landmark left, Landmark right) {
  final world = List.filled(33, const Landmark(0, 0, 0));
  world[PoseLandmarkIndex.leftShoulder] = left;
  world[PoseLandmarkIndex.rightShoulder] = right;
  final image = List.filled(33, const Landmark(0.5, 0.5, 0, visibility: 0.9));
  return PoseDetection(landmarks: image, worldLandmarks: world);
}

void main() {
  group('shoulderOrientation', () {
    test('frontal ist 0°', () {
      final pose = _poseWithShoulders(const Landmark(0.2, 0, 0), const Landmark(-0.2, 0, 0));
      expect(shoulderOrientation(pose)!.angleDeg, closeTo(0, 1e-9));
    });

    test('45° gedreht, unabhängig von Spiegelung', () {
      final turned = _poseWithShoulders(const Landmark(0.2, 0, -0.2), const Landmark(-0.2, 0, 0.2));
      final mirrored = _poseWithShoulders(const Landmark(-0.2, 0, -0.2), const Landmark(0.2, 0, 0.2));
      expect(shoulderOrientation(turned)!.angleDeg, closeTo(45, 1e-9));
      expect(shoulderOrientation(mirrored)!.angleDeg, closeTo(45, 1e-9));
    });

    test('seitlich ist 90° und liefert Sichtbarkeit', () {
      final result = shoulderOrientation(_poseWithShoulders(const Landmark(0, 0, -0.2), const Landmark(0, 0, 0.2)))!;
      expect(result.angleDeg, closeTo(90, 1e-9));
      expect(result.visibility, 0.9);
    });

    test('ohne Weltkoordinaten kein Ergebnis', () {
      expect(shoulderOrientation(const PoseDetection(landmarks: [], worldLandmarks: [])), isNull);
    });
  });

  test('fitCenter zentriert ein Hochformat-Bild im Querformat', () {
    final rect = fitCenter(const Size(720, 1280), const Size(1600, 900));
    expect(rect.height, 900);
    expect(rect.width, closeTo(506.25, 1e-9));
    expect(rect.left, closeTo((1600 - 506.25) / 2, 1e-9));
    expect(rect.top, 0);
  });

  test('FpsCounter berechnet die Rate im Zeitfenster', () {
    final counter = FpsCounter();
    double fps = 0;
    for (var i = 0; i <= 30; i++) {
      fps = counter.tick(Duration(milliseconds: i * 33));
    }
    expect(fps, closeTo(30.3, 0.1));
  });

  test('parseVisionEvent liest Pose-Ergebnisse mit Sichtbarkeit', () {
    final event = parseVisionEvent({
      'type': 'pose',
      'imageWidth': 720,
      'imageHeight': 1280,
      'inferenceMs': 12,
      'poses': [
        {
          'landmarks': Float64List.fromList([0.1, 0.2, 0.3, 0.9, 0.4, 0.5, 0.6, 0.1]),
          'worldLandmarks': Float64List.fromList([1, 2, 3, 4, 5, 6]),
        },
      ],
    });
    expect(event, isA<PoseResult>());
    final pose = (event as PoseResult).poses.single;
    expect(event.imageSize, const Size(720, 1280));
    expect(pose.landmarks, hasLength(2));
    expect(pose.landmarks[1].visibility, 0.1);
    expect(pose.worldLandmarks[1].z, 6);
  });
}
