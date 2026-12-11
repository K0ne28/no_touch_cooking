import 'package:flutter/material.dart';

import '../domain/landmarks.dart';
import '../domain/vision_config.dart';
import 'overlay_geometry.dart';

class LandmarkOverlayPainter extends CustomPainter {
  LandmarkOverlayPainter({required this.hand, required this.pose, required this.face, required this.settings});

  final HandResult? hand;
  final PoseResult? pose;
  final FaceResult? face;
  final OverlaySettings settings;

  static const _poseColor = Colors.cyanAccent;
  static const _faceColor = Colors.amberAccent;
  static const _leftHandColor = Colors.lightGreenAccent;
  static const _rightHandColor = Colors.pinkAccent;
  static const _minVisibility = 0.5;

  @override
  void paint(Canvas canvas, Size size) {
    final face = this.face;
    if (face != null && settings.showPoints) {
      final rect = fitCenter(face.imageSize, size);
      final paint = Paint()..color = _faceColor.withValues(alpha: 0.7);
      for (final detection in face.faces) {
        for (final lm in detection.landmarks) {
          canvas.drawCircle(_toCanvas(rect, lm), 1.2, paint);
        }
      }
    }

    final pose = this.pose;
    if (pose != null) {
      final rect = fitCenter(pose.imageSize, size);
      for (final detection in pose.poses) {
        _drawSkeleton(canvas, rect, detection.landmarks, PoseLandmarkIndex.connections, _poseColor);
      }
    }

    final hand = this.hand;
    if (hand != null) {
      final rect = fitCenter(hand.imageSize, size);
      for (final detection in hand.hands) {
        _drawSkeleton(
          canvas,
          rect,
          detection.landmarks,
          HandLandmarkIndex.connections,
          detection.handedness == 'Left' ? _leftHandColor : _rightHandColor,
        );
      }
    }
  }

  static Offset _toCanvas(Rect rect, Landmark lm) =>
      Offset(rect.left + lm.x * rect.width, rect.top + lm.y * rect.height);

  void _drawSkeleton(Canvas canvas, Rect rect, List<Landmark> landmarks, List<(int, int)> connections, Color color) {
    Color colorFor(Landmark lm) => (lm.visibility ?? 1) < _minVisibility ? color.withValues(alpha: 0.3) : color;

    if (settings.showConnections) {
      final paint = Paint()
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round;
      for (final (a, b) in connections) {
        if (a >= landmarks.length || b >= landmarks.length) continue;
        final start = landmarks[a];
        final end = landmarks[b];
        final faded = (start.visibility ?? 1) < _minVisibility || (end.visibility ?? 1) < _minVisibility;
        paint.color = faded ? color.withValues(alpha: 0.3) : color.withValues(alpha: 0.8);
        canvas.drawLine(_toCanvas(rect, start), _toCanvas(rect, end), paint);
      }
    }

    if (settings.showPoints) {
      final fill = Paint();
      final outline = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = Colors.black54;
      for (final lm in landmarks) {
        final point = _toCanvas(rect, lm);
        fill.color = colorFor(lm);
        canvas.drawCircle(point, 5, fill);
        canvas.drawCircle(point, 5, outline);
      }
    }

    if (settings.showIndices) {
      for (var i = 0; i < landmarks.length; i++) {
        final painter = TextPainter(
          text: TextSpan(
            text: '$i',
            style: TextStyle(
              color: colorFor(landmarks[i]),
              fontSize: 11,
              fontWeight: FontWeight.bold,
              shadows: const [Shadow(blurRadius: 2)],
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        painter.paint(canvas, _toCanvas(rect, landmarks[i]) + const Offset(6, -14));
      }
    }
  }

  @override
  bool shouldRepaint(LandmarkOverlayPainter oldDelegate) =>
      oldDelegate.hand != hand ||
      oldDelegate.pose != pose ||
      oldDelegate.face != face ||
      oldDelegate.settings != settings;
}
