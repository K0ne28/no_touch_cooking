import 'dart:math' as math;

import 'landmarks.dart';

class ShoulderOrientation {
  const ShoulderOrientation({required this.angleDeg, required this.visibility});

  /// 0° = Schultern parallel zur Kamera (frontal), 90° = seitlich.
  final double angleDeg;

  /// Minimum der Sichtbarkeit beider Schulterpunkte (0..1).
  final double visibility;
}

/// Berechnet die Schulterdrehung zur Kamera aus den 3D-Weltkoordinaten
/// (x horizontal, z Tiefe). Vorzeichen werden ignoriert, damit das Ergebnis
/// unabhängig von Spiegelung und Blickrichtung ist.
ShoulderOrientation? shoulderOrientation(PoseDetection pose) {
  final world = pose.worldLandmarks;
  if (world.length <= PoseLandmarkIndex.rightShoulder) return null;
  final left = world[PoseLandmarkIndex.leftShoulder];
  final right = world[PoseLandmarkIndex.rightShoulder];
  final dx = (right.x - left.x).abs();
  final dz = (right.z - left.z).abs();
  if (dx == 0 && dz == 0) return null;

  final image = pose.landmarks;
  final visibility = image.length > PoseLandmarkIndex.rightShoulder
      ? math.min(
          image[PoseLandmarkIndex.leftShoulder].visibility ?? 0,
          image[PoseLandmarkIndex.rightShoulder].visibility ?? 0,
        )
      : 0.0;

  return ShoulderOrientation(angleDeg: math.atan2(dz, dx) * 180 / math.pi, visibility: visibility);
}
