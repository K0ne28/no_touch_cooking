import 'dart:typed_data';

import 'package:flutter/services.dart';

import '../domain/landmarks.dart';
import '../domain/vision_config.dart';

/// Schnittstelle zur nativen Kamera- und MediaPipe-Implementierung.
class VisionChannel {
  static const previewViewType = 'no_touch_cooking/camera_preview';

  static const _methods = MethodChannel('no_touch_cooking/vision');
  static const _events = EventChannel('no_touch_cooking/vision/results');

  late final Stream<VisionEvent> events = _events.receiveBroadcastStream().map(
    (event) => parseVisionEvent(event as Map<Object?, Object?>),
  );

  Future<void> configure(VisionConfig config) => _methods.invokeMethod<void>('configure', config.toMap());

  Future<bool> requestCameraPermission() async => await _methods.invokeMethod<bool>('requestCameraPermission') ?? false;

  Future<void> openAppSettings() => _methods.invokeMethod<void>('openAppSettings');

  /// Speichert [content] als Datei und öffnet das Android-Teilen-Menü.
  Future<String?> saveFile(String fileName, String content, String mimeType) =>
      _methods.invokeMethod<String>('saveFile', {'fileName': fileName, 'content': content, 'mimeType': mimeType});

  Future<void> shareFile(String fileName, String content, String mimeType) =>
      _methods.invokeMethod<void>('shareFile', {'fileName': fileName, 'content': content, 'mimeType': mimeType});

  Future<List<LensFacing>> availableCameras() async {
    final names = await _methods.invokeListMethod<String>('availableCameras');
    return [for (final name in names ?? const <String>[]) ...LensFacing.values.where((lens) => lens.name == name)];
  }
}

VisionEvent parseVisionEvent(Map<Object?, Object?> map) {
  Size imageSize() => Size((map['imageWidth']! as num).toDouble(), (map['imageHeight']! as num).toDouble());
  final inferenceMs = (map['inferenceMs'] as num?)?.toInt() ?? 0;
  final timestampMs = (map['timestampMs'] as num?)?.toInt() ?? 0;
  List<Map<Object?, Object?>> list(String key) => (map[key]! as List).cast<Map<Object?, Object?>>();

  switch (map['type']) {
    case 'hand':
      return HandResult(
        imageSize: imageSize(),
        inferenceMs: inferenceMs,
        timestampMs: timestampMs,
        hands: [
          for (final hand in list('hands'))
            HandDetection(
              handedness: hand['handedness']! as String,
              score: (hand['score']! as num).toDouble(),
              gesture: hand['gesture'] as String? ?? '',
              gestureScore: (hand['gestureScore'] as num?)?.toDouble() ?? 0,
              landmarks: _landmarks(hand['landmarks']! as Float64List, stride: 3),
              worldLandmarks: switch (hand['worldLandmarks']) {
                final Float64List flat => _landmarks(flat, stride: 3),
                _ => const [],
              },
            ),
        ],
      );
    case 'pose':
      return PoseResult(
        imageSize: imageSize(),
        inferenceMs: inferenceMs,
        timestampMs: timestampMs,
        poses: [
          for (final pose in list('poses'))
            PoseDetection(
              landmarks: _landmarks(pose['landmarks']! as Float64List, stride: 4),
              worldLandmarks: _landmarks(pose['worldLandmarks']! as Float64List, stride: 3),
            ),
        ],
      );
    case 'face':
      return FaceResult(
        imageSize: imageSize(),
        inferenceMs: inferenceMs,
        timestampMs: timestampMs,
        faces: [
          for (final face in list('faces'))
            FaceDetection(
              landmarks: _landmarks(face['landmarks']! as Float64List, stride: 3),
              transformationMatrix: (face['matrix'] as Float64List?)?.toList(),
            ),
        ],
      );
    case 'stats':
      return VisionStats(
        cameraFps: (map['cameraFps']! as num).toDouble(),
        processedFps: (map['processedFps']! as num).toDouble(),
        prepMs: (map['prepMs']! as num).toDouble(),
      );
    case 'error':
      return VisionError(map['message'] as String? ?? 'Unbekannter Fehler');
    default:
      return VisionError('Unbekannter Ereignistyp: ${map['type']}');
  }
}

List<Landmark> _landmarks(Float64List flat, {required int stride}) => [
  for (var i = 0; i + stride <= flat.length; i += stride)
    Landmark(flat[i], flat[i + 1], flat[i + 2], visibility: stride > 3 ? flat[i + 3] : null),
];
