import 'dart:math' as math;
import 'dart:ui';

/// Rechteck, in dem ein Bild der Größe [image] bei FIT_CENTER-Skalierung
/// innerhalb von [box] dargestellt wird (entspricht PreviewView.ScaleType.FIT_CENTER).
Rect fitCenter(Size image, Size box) {
  if (image.isEmpty || box.isEmpty) return Rect.zero;
  final scale = math.min(box.width / image.width, box.height / image.height);
  final width = image.width * scale;
  final height = image.height * scale;
  return Rect.fromLTWH((box.width - width) / 2, (box.height - height) / 2, width, height);
}
