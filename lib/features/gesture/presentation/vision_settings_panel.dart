import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/gesture_providers.dart';
import '../application/vision_providers.dart';
import '../domain/attention_gate.dart';
import '../domain/swipe_detector.dart';
import '../domain/vision_config.dart';

class VisionSettingsPanel extends ConsumerWidget {
  const VisionSettingsPanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final config = ref.watch(visionConfigProvider);
    final configNotifier = ref.read(visionConfigProvider.notifier);
    final gestures = ref.watch(gestureSettingsProvider);
    final gestureNotifier = ref.read(gestureSettingsProvider.notifier);
    final overlay = ref.watch(overlaySettingsProvider);
    final overlayNotifier = ref.read(overlaySettingsProvider.notifier);
    final cameras = ref.watch(availableCamerasProvider).value ?? const <LensFacing>[];

    return Drawer(
      width: 380,
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          children: [
            const _Section('Leistung'),
            _Labeled(
              'Modus',
              SegmentedButton<PerformanceMode>(
                segments: [for (final m in PerformanceMode.values) ButtonSegment(value: m, label: Text(m.label))],
                selected: {config.mode},
                onSelectionChanged: (s) => configNotifier.change((c) => c.copyWith(mode: s.first)),
              ),
            ),
            Text(config.mode.description, style: Theme.of(context).textTheme.bodySmall),
            _Labeled(
              'Gesichtsausrichtung aus',
              SegmentedButton<FaceSource>(
                segments: [for (final f in FaceSource.values) ButtonSegment(value: f, label: Text(f.label))],
                selected: {config.faceSource},
                onSelectionChanged: (s) => configNotifier.change((c) => c.copyWith(faceSource: s.first)),
              ),
            ),
            _Labeled(
              'Analyse-Auflösung',
              SegmentedButton<CameraResolution>(
                segments: [
                  for (final r in CameraResolution.values) ButtonSegment(value: r, label: Text('${r.shortSide}p')),
                ],
                selected: {config.resolution},
                onSelectionChanged: (s) => configNotifier.change((c) => c.copyWith(resolution: s.first)),
              ),
            ),
            _Labeled(
              'Pose-Modell',
              SegmentedButton<PoseModel>(
                segments: [for (final m in PoseModel.values) ButtonSegment(value: m, label: Text(m.name))],
                selected: {config.poseModel},
                onSelectionChanged: (s) => configNotifier.change((c) => c.copyWith(poseModel: s.first)),
              ),
            ),
            _Labeled(
              'Ausführung',
              SegmentedButton<InferenceDelegate>(
                segments: const [
                  ButtonSegment(value: InferenceDelegate.cpu, label: Text('CPU')),
                  ButtonSegment(value: InferenceDelegate.gpu, label: Text('GPU')),
                ],
                selected: {config.delegate},
                onSelectionChanged: (s) => configNotifier.change((c) => c.copyWith(delegate: s.first)),
              ),
            ),
            _Slider(
              label: 'Max. Hände',
              value: config.numHands.toDouble(),
              min: 1,
              max: 2,
              divisions: 1,
              format: (v) => '${v.round()}',
              enabled: config.mode.usesHandModel,
              onChanged: (v, sync) => configNotifier.change((c) => c.copyWith(numHands: v.round()), sync: sync),
            ),

            const _Section('Kontextprüfung'),
            _Labeled(
              'Gesten nur zählen, wenn zum Tablet gerichtet',
              SegmentedButton<GateMode>(
                segments: [for (final m in GateMode.values) ButtonSegment(value: m, label: Text(m.label))],
                selected: {gestures.gateMode},
                onSelectionChanged: (s) => gestureNotifier.change((g) => g.copyWith(gateMode: s.first)),
              ),
            ),
            _Slider(
              label: 'Gesicht max.',
              value: gestures.faceMaxAngleDeg,
              min: 5,
              max: 60,
              divisions: 11,
              format: (v) => '${v.round()}°',
              onChanged: (v, _) => gestureNotifier.change((g) => g.copyWith(faceMaxAngleDeg: v)),
            ),
            _Slider(
              label: 'Schultern max.',
              value: gestures.shoulderMaxAngleDeg,
              min: 5,
              max: 60,
              divisions: 11,
              format: (v) => '${v.round()}°',
              onChanged: (v, _) => gestureNotifier.change((g) => g.copyWith(shoulderMaxAngleDeg: v)),
            ),
            _Slider(
              label: 'Nachlaufzeit',
              value: gestures.gateGraceMs.toDouble(),
              min: 0,
              max: 3000,
              divisions: 12,
              format: (v) => '${v.round()} ms',
              onChanged: (v, _) => gestureNotifier.change((g) => g.copyWith(gateGraceMs: v.round())),
            ),
            Text(
              'Nachlaufzeit: So lange zählen Gesten noch, nachdem die Ausrichtung zuletzt gepasst hat, '
              'z. B. wenn die Hand beim Wischen das Gesicht verdeckt.',
              style: Theme.of(context).textTheme.bodySmall,
            ),

            const _Section('Gesten'),
            _Slider(
              label: 'Pause nach Geste',
              value: gestures.minGapMs.toDouble(),
              min: 0,
              max: 1500,
              divisions: 15,
              format: (v) => '${v.round()} ms',
              onChanged: (v, _) => gestureNotifier.change((g) => g.copyWith(minGapMs: v.round())),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Wischen nur mit ausgestreckten Fingern'),
              value: gestures.swipe.requireOpenHand,
              onChanged: config.mode.usesHandModel
                  ? (v) => gestureNotifier.change((g) => g.copyWith(swipe: g.swipe.copyWith(requireOpenHand: v)))
                  : null,
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Zeigefinger-Wischen (nur links/rechts)'),
              value: gestures.swipe.pointingEnabled,
              onChanged: config.mode.usesHandModel
                  ? (v) => gestureNotifier.change((g) => g.copyWith(swipe: g.swipe.copyWith(pointingEnabled: v)))
                  : null,
            ),
            _Slider(
              label: 'Wischweg Finger',
              value: gestures.swipe.pointingMinDistance,
              min: 0.03,
              max: 0.3,
              divisions: 27,
              format: (v) => '${(v * 100).round()} %',
              enabled: config.mode.usesHandModel && gestures.swipe.pointingEnabled,
              onChanged: (v, _) =>
                  gestureNotifier.change((g) => g.copyWith(swipe: g.swipe.copyWith(pointingMinDistance: v))),
            ),
            _Slider(
              label: 'Gegenrichtung Finger',
              value: gestures.swipe.pointingReverseLockMs.toDouble(),
              min: 0,
              max: 3000,
              divisions: 30,
              format: (v) => '${v.round()} ms',
              enabled: config.mode.usesHandModel && gestures.swipe.pointingEnabled,
              onChanged: (v, _) =>
                  gestureNotifier.change((g) => g.copyWith(swipe: g.swipe.copyWith(pointingReverseLockMs: v.round()))),
            ),
            _Slider(
              label: 'Wischweg',
              value: gestures.swipe.minDistance,
              min: 0.1,
              max: 0.5,
              divisions: 8,
              format: (v) => '${(v * 100).round()} %',
              onChanged: (v, _) => gestureNotifier.change((g) => g.copyWith(swipe: g.swipe.copyWith(minDistance: v))),
            ),
            _Slider(
              label: 'Mindesttempo',
              value: gestures.swipe.minSpeed,
              min: 0.2,
              max: 2.5,
              divisions: 23,
              format: (v) => '${v.toStringAsFixed(1)}/s',
              onChanged: (v, _) => gestureNotifier.change((g) => g.copyWith(swipe: g.swipe.copyWith(minSpeed: v))),
            ),
            _Slider(
              label: 'Wischdauer max.',
              value: gestures.swipe.maxDurationMs.toDouble(),
              min: 300,
              max: 1500,
              divisions: 12,
              format: (v) => '${v.round()} ms',
              onChanged: (v, _) =>
                  gestureNotifier.change((g) => g.copyWith(swipe: g.swipe.copyWith(maxDurationMs: v.round()))),
            ),
            _Slider(
              label: 'Sperrzeit',
              value: gestures.swipe.cooldownMs.toDouble(),
              min: 200,
              max: 2000,
              divisions: 18,
              format: (v) => '${v.round()} ms',
              onChanged: (v, _) =>
                  gestureNotifier.change((g) => g.copyWith(swipe: g.swipe.copyWith(cooldownMs: v.round()))),
            ),
            _Slider(
              label: 'Gegenrichtung',
              value: gestures.swipe.reverseLockMs.toDouble(),
              min: 0,
              max: 3000,
              divisions: 12,
              format: (v) => '${v.round()} ms',
              onChanged: (v, _) =>
                  gestureNotifier.change((g) => g.copyWith(swipe: g.swipe.copyWith(reverseLockMs: v.round()))),
            ),
            _Labeled(
              'Handfläche beim Wischen',
              SegmentedButton<PalmRule>(
                segments: [for (final r in PalmRule.values) ButtonSegment(value: r, label: Text(r.label))],
                selected: {gestures.swipe.palmRule},
                onSelectionChanged: config.mode.usesHandModel
                    ? (s) => gestureNotifier.change((g) => g.copyWith(swipe: g.swipe.copyWith(palmRule: s.first)))
                    : null,
              ),
            ),
            _Slider(
              label: 'Handfläche max.',
              value: gestures.handPose.maxPalmAngleDeg,
              min: 10,
              max: 60,
              divisions: 10,
              format: (v) => '${v.round()}°',
              enabled: config.mode.usesHandModel,
              onChanged: (v, _) =>
                  gestureNotifier.change((g) => g.copyWith(handPose: g.handPose.copyWith(maxPalmAngleDeg: v))),
            ),
            _Slider(
              label: 'Handpose min.',
              value: gestures.handPose.minScore,
              min: 0.3,
              max: 0.95,
              divisions: 13,
              format: (v) => v.toStringAsFixed(2),
              enabled: config.mode.usesHandModel,
              onChanged: (v, _) =>
                  gestureNotifier.change((g) => g.copyWith(handPose: g.handPose.copyWith(minScore: v))),
            ),
            Text(
              'Wischweg: Anteil der kurzen Bildkante, Mindesttempo in Bildkanten pro Sekunde. Sperrzeit: Pause nach '
              'jeder Wischgeste. Gegenrichtung: so lange zählt die entgegengesetzte Richtung nicht (Rückholbewegung). '
              'Handfläche „In Bewegungsrichtung“: die Handfläche muss vorausschieben, bei der Rückbewegung führt '
              'meist der Handrücken. Hand schließen = offene Hand (4 Finger) mit Handfläche gerade zur Kamera (≤ „Handfläche max.“, mind. 2 Bilder) → Faust innerhalb 1 s.',
              style: Theme.of(context).textTheme.bodySmall,
            ),

            const _Section('Kamera & Overlay'),
            _Labeled(
              'Kamera',
              SegmentedButton<LensFacing>(
                segments: [
                  for (final lens in LensFacing.values)
                    ButtonSegment(
                      value: lens,
                      label: Text(lens == LensFacing.front ? 'Front' : 'Rück'),
                      enabled: cameras.isEmpty || cameras.contains(lens),
                    ),
                ],
                selected: {config.lensFacing},
                onSelectionChanged: (s) => configNotifier.change((c) => c.copyWith(lensFacing: s.first)),
              ),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Punkte'),
              value: overlay.showPoints,
              onChanged: (v) => overlayNotifier.change((o) => o.copyWith(showPoints: v)),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Verbindungslinien'),
              value: overlay.showConnections,
              onChanged: (v) => overlayNotifier.change((o) => o.copyWith(showConnections: v)),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Indizes'),
              value: overlay.showIndices,
              onChanged: (v) => overlayNotifier.change((o) => o.copyWith(showIndices: v)),
            ),

            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: const Text('Erweitert: Erkennungsschwellen'),
              children: [
                const Align(alignment: Alignment.centerLeft, child: Text('Hand')),
                ..._thresholdSliders(
                  config.handThresholds,
                  enabled: config.mode.usesHandModel,
                  onChanged: (t, sync) => configNotifier.change((c) => c.copyWith(handThresholds: t), sync: sync),
                ),
                const Align(alignment: Alignment.centerLeft, child: Text('Pose')),
                ..._thresholdSliders(
                  config.poseThresholds,
                  enabled: true,
                  onChanged: (t, sync) => configNotifier.change((c) => c.copyWith(poseThresholds: t), sync: sync),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _thresholdSliders(
    DetectorThresholds thresholds, {
    required bool enabled,
    required void Function(DetectorThresholds thresholds, bool sync) onChanged,
  }) {
    Widget slider(String label, double value, DetectorThresholds Function(double v) update) => _Slider(
      label: label,
      value: value,
      min: 0.05,
      max: 0.95,
      divisions: 18,
      format: (v) => v.toStringAsFixed(2),
      enabled: enabled,
      onChanged: (v, sync) => onChanged(update(v), sync),
    );

    return [
      slider('Erkennung', thresholds.detection, (v) => thresholds.copyWith(detection: v)),
      slider('Präsenz', thresholds.presence, (v) => thresholds.copyWith(presence: v)),
      slider('Tracking', thresholds.tracking, (v) => thresholds.copyWith(tracking: v)),
    ];
  }
}

class _Section extends StatelessWidget {
  const _Section(this.title);

  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 20, bottom: 4),
    child: Text(title, style: Theme.of(context).textTheme.titleMedium),
  );
}

class _Labeled extends StatelessWidget {
  const _Labeled(this.label, this.child);

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [Text(label), const SizedBox(height: 4), child],
    ),
  );
}

/// Ruft [onChanged] während des Ziehens mit sync = false und beim Loslassen mit sync = true auf.
class _Slider extends StatelessWidget {
  const _Slider({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.format,
    required this.onChanged,
    this.enabled = true,
  });

  final String label;
  final double value;
  final double min;
  final double max;
  final int divisions;
  final String Function(double value) format;
  final bool enabled;
  final void Function(double value, bool sync) onChanged;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      SizedBox(width: 110, child: Text(label)),
      Expanded(
        child: Slider(
          value: value.clamp(min, max),
          min: min,
          max: max,
          divisions: divisions,
          label: format(value),
          onChanged: enabled ? (v) => onChanged(v, false) : null,
          onChangeEnd: enabled ? (v) => onChanged(v, true) : null,
        ),
      ),
      SizedBox(width: 56, child: Text(format(value))),
    ],
  );
}
