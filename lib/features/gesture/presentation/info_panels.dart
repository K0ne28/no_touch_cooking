import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/gesture_providers.dart';
import '../application/vision_providers.dart';
import '../domain/attention_gate.dart';
import '../domain/hand_geometry.dart';
import '../domain/vision_config.dart';

/// Halbtransparente Box für Infos über dem Kamerabild.
class InfoBox extends StatelessWidget {
  const InfoBox({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.55), borderRadius: BorderRadius.circular(8)),
    child: Padding(
      padding: const EdgeInsets.all(8),
      child: DefaultTextStyle.merge(
        style: const TextStyle(color: Colors.white, fontSize: 13, fontFeatures: [FontFeature.tabularFigures()]),
        child: child,
      ),
    ),
  );
}

class VisionStatsPanel extends ConsumerWidget {
  const VisionStatsPanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final config = ref.watch(visionConfigProvider);
    final results = ref.watch(visionResultsProvider);
    final stats = results.stats;
    final hand = results.hand;
    final imageSize = results.pose?.imageSize ?? hand?.imageSize;

    String model(String name, double fps, int? ms) => '$name  ${fps.toStringAsFixed(1)} FPS · ${ms ?? '-'} ms';

    final lines = <String>[
      'Modus ${config.mode.label} · ${config.delegate.name.toUpperCase()}',
      if (stats != null)
        'Kamera ${stats.cameraFps.toStringAsFixed(0)} FPS · verarbeitet ${stats.processedFps.toStringAsFixed(1)} FPS · '
            'Vorbereitung ${stats.prepMs.toStringAsFixed(1)} ms',
      if (config.mode.usesHandModel) ...[
        model('Hand', results.handFps, hand?.inferenceMs),
        if (hand == null || hand.hands.isEmpty)
          '  keine Hand'
        else
          for (final h in hand.hands)
            '  ${h.handedness}: ${h.gesture} ${h.gestureScore.toStringAsFixed(2)} · Handfläche '
                '${switch (palmNormal(h, hand.imageSize, mirrored: config.lensFacing == LensFacing.front)) {
                  final n? => '${describePalm(n)} ${palmAngleToCameraDeg(n).round()}°',
                  null => '-',
                }} · ${extendedFingerCount(h, hand.imageSize)}/4 Finger (${handShape(h, hand.imageSize).label})',
      ],
      model('Pose', results.poseFps, results.pose?.inferenceMs),
      if (config.faceSource == FaceSource.faceLandmarker) model('Gesicht', results.faceFps, results.face?.inferenceMs),
      if (imageSize != null) 'Analysebild ${imageSize.width.toInt()}×${imageSize.height.toInt()}',
    ];

    return InfoBox(child: Text(lines.join('\n')));
  }
}

class OrientationPanel extends ConsumerWidget {
  const OrientationPanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final orientation = ref.watch(orientationProvider);
    final allowed = ref.read(gestureProvider.notifier).gateAllowsNow();
    final settings = ref.watch(gestureSettingsProvider);
    final faceSource = ref.watch(visionConfigProvider.select((c) => c.faceSource));
    final head = orientation.head;
    final shoulders = orientation.shoulders;

    String deg(double value) => '${value.round()}°';
    final faceText = head == null
        ? 'nicht erkannt'
        : '${deg(head.deviationDeg)}  (Drehung ${deg(head.yawDeg)}'
              '${head.pitchDeg == null ? '' : ', Neigung ${deg(head.pitchDeg!)}'})';

    return InfoBox(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          _AttentionRow(
            attention: orientation.faceAttention,
            label: 'Gesicht',
            value: faceText,
            hint: '${faceSource.label}, grün ≤ ${deg(settings.faceMaxAngleDeg)}',
          ),
          const SizedBox(height: 6),
          _AttentionRow(
            attention: orientation.shoulderAttention,
            label: 'Schultern',
            value: shoulders == null ? 'nicht erkannt' : deg(shoulders.angleDeg),
            hint: 'grün ≤ ${deg(settings.shoulderMaxAngleDeg)}',
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                allowed ? Icons.lock_open : Icons.lock,
                size: 18,
                color: orientation.gateOpen
                    ? Colors.greenAccent
                    : allowed
                    ? Colors.amber
                    : Colors.redAccent,
              ),
              const SizedBox(width: 6),
              Text(
                orientation.gateMode == GateMode.off
                    ? 'Gate aus: alle Gesten zählen'
                    : 'Gate (${orientation.gateMode.label}): ${orientation.gateOpen
                          ? 'Gesten zählen'
                          : allowed
                          ? 'Nachlauf, Gesten zählen noch'
                          : 'Gesten werden verworfen'}',
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AttentionRow extends StatelessWidget {
  const _AttentionRow({required this.attention, required this.label, required this.value, required this.hint});

  final Attention attention;
  final String label;
  final String value;
  final String hint;

  @override
  Widget build(BuildContext context) {
    final color = switch (attention) {
      Attention.facing => Colors.greenAccent,
      Attention.partly => Colors.amber,
      Attention.away => Colors.redAccent,
      Attention.unknown => Colors.grey,
    };
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 18,
          height: 18,
          margin: const EdgeInsets.only(top: 2, right: 8),
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('$label: $value', style: const TextStyle(fontWeight: FontWeight.bold)),
            Text(hint, style: const TextStyle(fontSize: 11, color: Colors.white70)),
          ],
        ),
      ],
    );
  }
}
