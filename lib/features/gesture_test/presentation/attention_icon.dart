import 'package:flutter/material.dart';

import '../../gesture/domain/attention_gate.dart';

Color attentionColor(Attention attention) => switch (attention) {
  Attention.facing => Colors.greenAccent,
  Attention.partly => Colors.amber,
  Attention.away => Colors.redAccent,
  Attention.unknown => Colors.grey.shade700,
};

/// Zweigeteiltes Personensymbol: Kopf gefärbt nach Gesichts-, Oberkörper nach
/// Schulterausrichtung.
class AttentionIcon extends StatelessWidget {
  const AttentionIcon({required this.face, required this.shoulders, this.size = 64, super.key});

  final Attention face;
  final Attention shoulders;
  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Ausrichtung Gesicht ${face.name}, Schultern ${shoulders.name}',
    child: CustomPaint(
      size: Size(size, size * 1.25),
      painter: _AttentionPainter(attentionColor(face), attentionColor(shoulders)),
    ),
  );
}

class _AttentionPainter extends CustomPainter {
  _AttentionPainter(this.headColor, this.bodyColor);

  final Color headColor;
  final Color bodyColor;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    void draw(Path path, Color color) {
      canvas
        ..drawPath(path, Paint()..color = color.withValues(alpha: 0.85))
        ..drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..color = color,
        );
    }

    draw(Path()..addOval(Rect.fromCircle(center: Offset(w / 2, h * 0.2), radius: w * 0.2)), headColor);
    draw(
      Path()..addRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTRB(w * 0.08, h * 0.46, w * 0.92, h),
          topLeft: Radius.circular(w * 0.4),
          topRight: Radius.circular(w * 0.4),
          bottomLeft: Radius.circular(w * 0.06),
          bottomRight: Radius.circular(w * 0.06),
        ),
      ),
      bodyColor,
    );
  }

  @override
  bool shouldRepaint(_AttentionPainter oldDelegate) =>
      oldDelegate.headColor != headColor || oldDelegate.bodyColor != bodyColor;
}
