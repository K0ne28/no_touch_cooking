import 'package:flutter/material.dart';

import '../../gesture/domain/landmarks.dart';
import '../../gesture/presentation/overlay_geometry.dart';
import '../domain/hand_mesh.dart';
import '../domain/hand_retarget.dart';
import '../domain/vec3.dart';
import 'hand_model_painter.dart';

/// Zeichnet für jede getrackte Hand das 3D-Handmodell an ihrer Stelle.
class TrackedHandOverlay extends StatefulWidget {
  const TrackedHandOverlay({
    super.key,
    required this.hand,
    required this.mirrored,
    this.details = true,
    this.style = const HandModelStyle(),
  });

  final HandResult? hand;

  /// Ob die Landmarks gespiegelt sind (Frontkamera).
  final bool mirrored;

  /// Nägel, Falten und Handlinien zeichnen.
  final bool details;
  final HandModelStyle style;

  @override
  State<TrackedHandOverlay> createState() => _TrackedHandOverlayState();
}

typedef _SmoothedHand = ({bool isRight, List<Vec3> tracked, List<Offset> image});

class _TrackedHandOverlayState extends State<TrackedHandOverlay> {
  final _smoother = HandSmoother();
  var _hands = const <_SmoothedHand>[];

  @override
  void initState() {
    super.initState();
    _update();
  }

  @override
  void didUpdateWidget(TrackedHandOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Nur bei neuen Kameraergebnissen glätten, nicht bei jedem Rebuild.
    if (oldWidget.hand != widget.hand || oldWidget.mirrored != widget.mirrored) _update();
  }

  void _update() {
    final result = widget.hand;
    if (result == null) {
      _smoother.retain(const []);
      _hands = const [];
      return;
    }
    final ids = <String>[];
    _hands = [
      for (final (i, hand) in result.hands.indexed)
        if (hand.landmarks.length == 21)
          () {
            final id = hand.handedness.isEmpty ? '$i' : hand.handedness;
            ids.add(id);
            final (tracked, image) = _smoother.smooth(
              id,
              result.timestampMs,
              HandRetarget.trackedPoints(hand, result.imageSize),
              HandRetarget.normalizedPoints(hand),
            );
            return (
              isRight: HandRetarget.isRightInView(hand, mirrored: widget.mirrored),
              tracked: tracked,
              image: image,
            );
          }(),
    ];
    _smoother.retain(ids);
  }

  @override
  Widget build(BuildContext context) {
    final result = widget.hand;
    if (result == null || _hands.isEmpty) return const SizedBox.expand();
    return LayoutBuilder(
      builder: (context, constraints) {
        final rect = fitCenter(result.imageSize, constraints.biggest);
        if (rect.isEmpty) return const SizedBox.expand();
        return Stack(
          fit: StackFit.expand,
          children: [
            for (final hand in _hands)
              () {
                final screen = [
                  for (final p in hand.image) rect.topLeft + Offset(p.dx * rect.width, p.dy * rect.height),
                ];
                final r = HandRetarget.retarget(hand.tracked, screen, isRight: hand.isRight);
                return CustomPaint(
                  painter: HandModelPainter(
                    mesh: HandMeshBuilder.build(r.joints, mirror: !r.isRight, details: widget.details),
                    placement: HandPlacement(origin: r.origin, pxPerCm: r.pxPerCm),
                    style: widget.style,
                  ),
                );
              }(),
          ],
        );
      },
    );
  }
}
