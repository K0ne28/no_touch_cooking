import 'dart:ui';

/// Ein von MediaPipe erkannter Punkt. [x]/[y] sind auf die Bildgröße normiert (0..1).
class Landmark {
  const Landmark(this.x, this.y, this.z, {this.visibility});

  final double x;
  final double y;
  final double z;

  /// Nur bei Pose-Landmarks gesetzt (0..1).
  final double? visibility;
}

class HandDetection {
  const HandDetection({
    required this.handedness,
    required this.score,
    required this.landmarks,
    this.worldLandmarks = const [],
    this.gesture = '',
    this.gestureScore = 0,
  });

  /// "Left" oder "Right" aus Sicht von MediaPipe.
  final String handedness;
  final double score;

  /// Fertige Geste des Gesture Recognizers, z. B. "Thumb_Up", "Closed_Fist",
  /// "Open_Palm" oder "None".
  final String gesture;
  final double gestureScore;

  /// 21 Punkte, siehe [HandLandmarkIndex].
  final List<Landmark> landmarks;

  /// Dieselben 21 Punkte in Metern, Ursprung in der Handmitte, Achsen wie im Bild
  /// (x rechts, y unten). Leer, wenn nicht verfügbar.
  final List<Landmark> worldLandmarks;
}

class PoseDetection {
  const PoseDetection({required this.landmarks, required this.worldLandmarks});

  /// 33 Punkte, siehe [PoseLandmarkIndex].
  final List<Landmark> landmarks;

  /// Dieselben 33 Punkte in Metern, Ursprung zwischen den Hüften.
  final List<Landmark> worldLandmarks;
}

class FaceDetection {
  const FaceDetection({required this.landmarks, this.transformationMatrix});

  /// 478 Punkte inklusive Iris.
  final List<Landmark> landmarks;

  /// 4×4-Matrix der Kopfpose (16 Werte).
  final List<double>? transformationMatrix;
}

sealed class VisionEvent {
  const VisionEvent();
}

sealed class VisionResult extends VisionEvent {
  const VisionResult({required this.imageSize, required this.inferenceMs, required this.timestampMs});

  /// Größe des analysierten (gedrehten) Kamerabilds in Pixeln.
  final Size imageSize;

  /// Zeit vom Bildeingang bis zum Ergebnis.
  final int inferenceMs;

  /// Aufnahmezeitpunkt des Bildes (monotone Gerätezeit in ms).
  final int timestampMs;
}

class HandResult extends VisionResult {
  const HandResult({
    required super.imageSize,
    required super.inferenceMs,
    required super.timestampMs,
    required this.hands,
  });

  final List<HandDetection> hands;
}

class PoseResult extends VisionResult {
  const PoseResult({
    required super.imageSize,
    required super.inferenceMs,
    required super.timestampMs,
    required this.poses,
  });

  final List<PoseDetection> poses;
}

class FaceResult extends VisionResult {
  const FaceResult({
    required super.imageSize,
    required super.inferenceMs,
    required super.timestampMs,
    required this.faces,
  });

  final List<FaceDetection> faces;
}

/// Wird von der nativen Seite einmal pro Sekunde gesendet.
class VisionStats extends VisionEvent {
  const VisionStats({required this.cameraFps, required this.processedFps, required this.prepMs});

  /// Bilder, die die Kamera liefert.
  final double cameraFps;

  /// Bilder, die tatsächlich an MediaPipe gingen.
  final double processedFps;

  /// Durchschnittliche Zeit für Drehen/Spiegeln eines Bildes.
  final double prepMs;
}

class VisionError extends VisionEvent {
  const VisionError(this.message);

  final String message;
}

abstract final class HandLandmarkIndex {
  static const wrist = 0;
  static const indexMcp = 5;
  static const middleMcp = 9;
  static const indexTip = 8;
  static const pinkyMcp = 17;

  static const connections = <(int, int)>[
    (0, 1), (1, 2), (2, 3), (3, 4), //
    (0, 5), (5, 6), (6, 7), (7, 8),
    (5, 9), (9, 10), (10, 11), (11, 12),
    (9, 13), (13, 14), (14, 15), (15, 16),
    (13, 17), (0, 17), (17, 18), (18, 19), (19, 20),
  ];
}

abstract final class PoseLandmarkIndex {
  static const nose = 0;
  static const leftEar = 7;
  static const rightEar = 8;
  static const leftShoulder = 11;
  static const rightShoulder = 12;
  static const leftWrist = 15;
  static const rightWrist = 16;

  static const connections = <(int, int)>[
    (0, 1), (1, 2), (2, 3), (3, 7), (0, 4), (4, 5), (5, 6), (6, 8), //
    (9, 10),
    (11, 12), (11, 13), (13, 15), (15, 17), (15, 19), (15, 21), (17, 19),
    (12, 14), (14, 16), (16, 18), (16, 20), (16, 22), (18, 20),
    (11, 23), (12, 24), (23, 24),
    (23, 25), (24, 26), (25, 27), (26, 28),
    (27, 29), (28, 30), (29, 31), (30, 32), (27, 31), (28, 32),
  ];
}
