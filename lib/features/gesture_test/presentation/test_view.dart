import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/app_view.dart';
import '../../gesture/application/gesture_providers.dart';
import '../../gesture/application/vision_providers.dart';
import '../../gesture/domain/attention_gate.dart';
import '../../gesture/domain/vision_config.dart';
import '../../hand_model/application/hand_model_providers.dart';
import '../../hand_model/presentation/tracked_hand_overlay.dart';
import '../application/test_session_provider.dart';
import '../domain/test_report.dart';
import '../domain/test_run.dart';
import '../domain/test_sequence.dart';
import 'attention_icon.dart';

/// Vereinfachte Ansicht für Testpersonen: schwarzer Hintergrund, Handskelett,
/// geführter Testablauf und danach freier Modus.
class TestView extends ConsumerWidget {
  const TestView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(testSessionProvider);
    final orientation = ref.watch(orientationProvider);
    final details = ref.watch(handDetailsProvider);

    return ColoredBox(
      color: Colors.black,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Auf dem Ergebnisbildschirm abgedunkelt, damit die Tabelle lesbar bleibt.
          IgnorePointer(
            child: Opacity(opacity: session.phase == TestPhase.finished ? 0.2 : 1, child: const _HandLayer()),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Stack(
                children: [
                  Align(
                    alignment: Alignment.topLeft,
                    child: AttentionIcon(face: orientation.faceAttention, shoulders: orientation.shoulderAttention),
                  ),
                  Align(
                    alignment: Alignment.topRight,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: details ? 'Handdetails ausblenden' : 'Handdetails einblenden',
                          color: details ? Colors.white54 : Colors.white24,
                          icon: Icon(details ? Icons.fingerprint : Icons.do_not_touch_outlined),
                          onPressed: ref.read(handDetailsProvider.notifier).toggle,
                        ),
                        IconButton(
                          tooltip: 'Entwickler-Ansicht',
                          color: Colors.white24,
                          icon: const Icon(Icons.developer_mode),
                          onPressed: ref.read(appViewProvider.notifier).toggle,
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 96),
                    child: switch (session.phase) {
                      TestPhase.intro => const _Intro(),
                      TestPhase.running => _Running(session),
                      TestPhase.finished => _Summary(session.run!),
                      TestPhase.free => _Free(session),
                    },
                  ),
                  if (session.phase == TestPhase.running)
                    Align(
                      alignment: Alignment.bottomRight,
                      child: TextButton(
                        style: TextButton.styleFrom(foregroundColor: Colors.white38),
                        onPressed: ref.read(testSessionProvider.notifier).skip,
                        child: const Text('Überspringen'),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

const _warmWhite = Color(0xFFFFF1DC);

/// Getrackte Hände als Handmodell; eigenes Widget, damit pro Kamerabild nur diese
/// Ebene neu gebaut wird.
///
/// Die Hand erscheint nur, wenn Kopf und Oberkörper zum Tablet gerichtet sind. Sonst
/// wird sie gar nicht verarbeitet. Wie beim Gesten-Gate gilt eine Nachlaufzeit, damit
/// die Hand nicht verschwindet, wenn sie beim Wischen kurz das Gesicht verdeckt.
class _HandLayer extends ConsumerStatefulWidget {
  const _HandLayer();

  @override
  ConsumerState<_HandLayer> createState() => _HandLayerState();
}

class _HandLayerState extends ConsumerState<_HandLayer> {
  final _hold = GateHold();
  final _clock = Stopwatch()..start();

  @override
  Widget build(BuildContext context) {
    final orientation = ref.watch(orientationProvider);
    final open = GateMode.both.passes(face: orientation.faceAttention, shoulders: orientation.shoulderAttention);
    final now = _clock.elapsedMilliseconds;
    _hold
      ..graceMs = ref.watch(gestureSettingsProvider.select((s) => s.gateGraceMs))
      ..record(now, open: open);

    final hand = ref.watch(visionResultsProvider.select((s) => s.hand));
    final mirrored = ref.watch(visionConfigProvider.select((c) => c.lensFacing == LensFacing.front));
    final details = ref.watch(handDetailsProvider);
    return RepaintBoundary(
      child: TrackedHandOverlay(
        hand: _hold.allows(now, open: open) ? hand : null,
        mirrored: mirrored,
        details: details,
      ),
    );
  }
}

class _Intro extends ConsumerWidget {
  const _Intro();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(testSessionProvider.notifier);
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'Gestentest',
            style: TextStyle(color: _warmWhite, fontSize: 44, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          Text(
            '${testGestures.length} Gesten, je 4× in zufälliger Reihenfolge',
            style: const TextStyle(color: Colors.white70, fontSize: 20),
          ),
          const SizedBox(height: 32),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 20),
              textStyle: const TextStyle(fontSize: 22),
            ),
            onPressed: notifier.start,
            icon: const Icon(Icons.play_arrow),
            label: const Text('Test starten'),
          ),
          const SizedBox(height: 12),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: Colors.white54),
            onPressed: notifier.enterFreeMode,
            child: const Text('Freier Modus'),
          ),
        ],
      ),
    );
  }
}

class _Running extends StatelessWidget {
  const _Running(this.session);

  final TestSessionState session;

  @override
  Widget build(BuildContext context) {
    final run = session.run!;
    final target = run.target!;
    return Column(
      children: [
        Text(
          'Aufgabe ${run.index + 1} / ${run.sequence.length}',
          style: const TextStyle(color: Colors.white54, fontSize: 18),
        ),
        const SizedBox(height: 8),
        Text(
          instructionFor(target),
          textAlign: TextAlign.center,
          style: const TextStyle(color: _warmWhite, fontSize: 40, fontWeight: FontWeight.bold),
        ),
        Text(target.symbol, style: const TextStyle(color: _warmWhite, fontSize: 48)),
        const SizedBox(height: 12),
        _FeedbackLine(session.feedback),
      ],
    );
  }
}

class _Free extends ConsumerWidget {
  const _Free(this.session);

  final TestSessionState session;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(testSessionProvider.notifier);
    return Column(
      children: [
        const Text('Freier Modus', style: TextStyle(color: Colors.white54, fontSize: 18)),
        const SizedBox(height: 16),
        _FeedbackLine(session.feedback, large: true),
        const Spacer(),
        Align(
          alignment: Alignment.bottomLeft,
          child: TextButton(
            style: TextButton.styleFrom(foregroundColor: Colors.white38),
            onPressed: notifier.backToIntro,
            child: const Text('Neuer Test'),
          ),
        ),
      ],
    );
  }
}

/// Erkannte Geste mit Bewertung: grün = richtig, rot = falsch, grau = vom Gate verworfen.
class _FeedbackLine extends StatelessWidget {
  const _FeedbackLine(this.feedback, {this.large = false});

  final GestureFeedback? feedback;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final feedback = this.feedback;
    if (feedback == null) {
      return const Text('Warte auf Geste …', style: TextStyle(color: Colors.white38, fontSize: 22));
    }
    final event = feedback.event;
    final (color, prefix, hint) = switch (feedback.kind) {
      FeedbackKind.correct => (Colors.greenAccent, '✓ ', null),
      FeedbackKind.wrong => (Colors.redAccent, '✗ ', null),
      FeedbackKind.rejected => (Colors.grey, '', 'verworfen – nicht zum Tablet gerichtet'),
      FeedbackKind.neutral => (_warmWhite, '', null),
    };
    return Column(
      children: [
        Text(
          '$prefix${event.type.symbol}  ${event.type.label}',
          textAlign: TextAlign.center,
          style: TextStyle(color: color, fontSize: large ? 48 : 32, fontWeight: FontWeight.bold),
        ),
        Text(
          event.source,
          style: TextStyle(color: color.withValues(alpha: 0.8), fontSize: large ? 24 : 20),
        ),
        if (hint != null) Text(hint, style: TextStyle(color: color, fontSize: 18)),
      ],
    );
  }
}

class _Summary extends ConsumerWidget {
  const _Summary(this.run);

  final TestRun run;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(testSessionProvider.notifier);
    final rows = summarize(run.results, testGestures);
    final total = summarizeAll(run.results);

    String ms(Duration? d) => d == null ? '–' : '${(d.inMilliseconds / 1000).toStringAsFixed(2)} s';
    TableRow row(List<String> cells, {bool bold = false}) => TableRow(
      children: [
        for (final (i, c) in cells.indexed)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 12),
            child: Text(
              c,
              textAlign: i == 0 ? TextAlign.left : TextAlign.right,
              style: TextStyle(color: _warmWhite, fontSize: 17, fontWeight: bold ? FontWeight.bold : FontWeight.normal),
            ),
          ),
      ],
    );
    List<String> cells(String name, GestureSummary s) => [
      name,
      '${s.correct} / ${s.trials}',
      '${s.skipped}',
      '${s.wrongAttempts}',
      '${s.rejectedAttempts}',
      ms(s.meanReactionTime),
    ];

    return Center(
      child: SingleChildScrollView(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Test abgeschlossen',
                style: TextStyle(color: _warmWhite, fontSize: 36, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 16),
              Table(
                columnWidths: const {0: FlexColumnWidth()},
                defaultColumnWidth: const IntrinsicColumnWidth(),
                border: TableBorder(horizontalInside: BorderSide(color: Colors.white.withValues(alpha: 0.12))),
                children: [
                  row(['Geste', 'Richtig', 'Übersprungen', 'Fehlversuche', 'Verworfen', 'Ø Reaktion'], bold: true),
                  for (final s in rows) row(cells('${s.type!.symbol}  ${s.type!.label}', s)),
                  row(cells('Gesamt', total), bold: true),
                ],
              ),
              const SizedBox(height: 24),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                alignment: WrapAlignment.center,
                children: [
                  FilledButton.icon(
                    onPressed: () async {
                      final messenger = ScaffoldMessenger.of(context);
                      try {
                        final path = await notifier.downloadResults();
                        messenger.showSnackBar(SnackBar(content: Text('Gespeichert: $path')));
                      } catch (e) {
                        messenger.showSnackBar(SnackBar(content: Text('Download fehlgeschlagen: $e')));
                      }
                    },
                    icon: const Icon(Icons.download),
                    label: const Text('CSV herunterladen'),
                  ),
                  OutlinedButton(onPressed: notifier.enterFreeMode, child: const Text('Freier Modus')),
                  OutlinedButton(onPressed: notifier.start, child: const Text('Neuer Test')),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
