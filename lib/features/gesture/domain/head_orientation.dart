import 'dart:math' as math;
import 'dart:ui';

import 'landmarks.dart';

class HeadOrientation {
  const HeadOrientation({required this.deviationDeg, required this.yawDeg, this.pitchDeg});

  /// Gesamtabweichung der Blickrichtung von der Kameraachse (0° = schaut direkt zum Gerät).
  final double deviationDeg;

  /// Drehung links/rechts.
  final double yawDeg;

  /// Neigung hoch/runter. Bei der groben Pose-Schätzung nicht verfügbar.
  final double? pitchDeg;
}

const _toDeg = 180 / math.pi;

/// Kopfpose aus der 4×4-Transformationsmatrix des Face Landmarkers.
///
/// Verwendet die dritte Spalte der Rotation (Blickrichtung des Gesichts). Die
/// Gesamtabweichung hängt nur vom Element [10] ab und ist daher unabhängig davon,
/// ob die Matrix zeilen- oder spaltenweise abgelegt ist.
HeadOrientation? headOrientationFromMatrix(List<double> m) {
  if (m.length != 16) return null;
  final fx = m[8];
  final fy = m[9];
  final fz = m[10];
  final norm = math.sqrt(fx * fx + fy * fy + fz * fz);
  if (norm == 0) return null;
  final forward = fz.abs();
  return HeadOrientation(
    deviationDeg: math.acos((forward / norm).clamp(0.0, 1.0)) * _toDeg,
    yawDeg: math.atan2(fx, forward) * _toDeg,
    pitchDeg: math.atan2(-fy, forward) * _toDeg,
  );
}

/// Grobe Kopfdrehung aus Nase und Ohren des Pose-Modells.
///
/// Die Nase liegt vor der Ohrachse. Dreht sich der Kopf um den Winkel θ, verschiebt
/// sich die Nase relativ zur Ohrmitte um ≈ r·sin θ, während der Ohrabstand auf
/// ≈ 2r·cos θ schrumpft. Daraus folgt θ ≈ atan(Versatz / halber Ohrabstand).
HeadOrientation? headOrientationFromPose(PoseDetection pose, Size imageSize) {
  final lm = pose.landmarks;
  if (lm.length <= PoseLandmarkIndex.rightEar) return null;
  final nose = lm[PoseLandmarkIndex.nose];
  final leftEar = lm[PoseLandmarkIndex.leftEar];
  final rightEar = lm[PoseLandmarkIndex.rightEar];
  if ((nose.visibility ?? 0) < 0.5) return null;

  final earMid = (leftEar.x + rightEar.x) / 2 * imageSize.width;
  final earHalf = (leftEar.x - rightEar.x).abs() / 2 * imageSize.width;
  final offset = nose.x * imageSize.width - earMid;
  final yaw = math.atan2(offset, earHalf) * _toDeg;
  return HeadOrientation(deviationDeg: yaw.abs(), yawDeg: yaw);
}
