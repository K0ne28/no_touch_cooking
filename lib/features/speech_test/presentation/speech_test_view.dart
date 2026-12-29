import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/app_menu.dart';
import '../../gesture_test/domain/test_run.dart';
import '../../gesture_test/presentation/attention_icon.dart';
import '../../speech/application/speech_providers.dart';
import '../../speech/domain/speech_command.dart';
import '../../speech/presentation/mic_widgets.dart';
import '../application/speech_test_provider.dart';
import '../domain/speech_test_report.dart';

const _warmWhite = Color(0xFFFFF1DC);

/// Ansicht für Testpersonen: schwarzer Hintergrund, abgefragte Sprachbefehle und
/// ein freier Modus mit Protokoll.
class SpeechTestView extends ConsumerWidget {
  const SpeechTestView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(speechTestProvider);
    final orientation = ref.watch(speechOrientationProvider);
    final notifier = ref.read(speechTestProvider.notifier);

    // Schmale Hochformate: Inhalt unter die Symbole statt zwischen sie.
    final narrow = MediaQuery.sizeOf(context).width < 600;

    return ColoredBox(
      color: Colors.black,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Stack(
            children: [
              Align(
                alignment: Alignment.topLeft,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AttentionIcon(
                      face: orientation.faceAttention,
                      shoulders: orientation.shoulderAttention,
                      size: narrow ? 44 : 64,
                    ),
                    const SizedBox(height: 12),
                    MicIndicator(width: narrow ? 44 : 64),
                  ],
                ),
              ),
              const Align(
                alignment: Alignment.topRight,
                child: AppMenu(color: Colors.white38),
              ),
              Padding(
                padding: narrow
                    ? const EdgeInsets.only(top: 120, bottom: 56)
                    : const EdgeInsets.symmetric(horizontal: 80),
                child: Column(
                  children: [
                    const MicProblem(),
                    Expanded(
                      child: switch (session.phase) {
                        SpeechTestPhase.intro => const _Intro(),
                        SpeechTestPhase.running => _Running(session),
                        SpeechTestPhase.finished => _Summary(session),
                        SpeechTestPhase.free => _Free(session),
                      },
                    ),
                  ],
                ),
              ),
              if (session.phase == SpeechTestPhase.running)
                Align(
                  alignment: Alignment.bottomRight,
                  child: Wrap(
                    spacing: 12,
                    children: [
                      FilledButton.tonalIcon(
                        onPressed: notifier.miss,
                        icon: const Icon(Icons.hearing_disabled),
                        label: const Text('Nicht erkannt'),
                      ),
                      TextButton(
                        style: TextButton.styleFrom(foregroundColor: Colors.white38),
                        onPressed: notifier.skip,
                        child: const Text('Überspringen'),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Intro extends ConsumerStatefulWidget {
  const _Intro();

  @override
  ConsumerState<_Intro> createState() => _IntroState();
}

class _IntroState extends ConsumerState<_Intro> {
  late final _distance = TextEditingController(
    text: ref.read(speechTestProvider).conditions.distanceCm?.toString() ?? '',
  );

  @override
  void dispose() {
    _distance.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final notifier = ref.read(speechTestProvider.notifier);
    final conditions = ref.watch(speechTestProvider.select((s) => s.conditions));
    final settings = ref.watch(speechSettingsProvider);
    final status = ref.watch(speechProvider.select((s) => s.status));
    final unknown = ref.watch(speechProvider.select((s) => s.unknownWords));
    final ready = status == MicStatus.listening;

    return Center(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Sprachtest',
              style: TextStyle(color: _warmWhite, fontSize: 44, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            Text(
              '${SpeechCommand.values.length} Befehle, je 4× in zufälliger Reihenfolge',
              style: const TextStyle(color: Colors.white70, fontSize: 20),
            ),
            const SizedBox(height: 4),
            Text(
              settings.commandWords.map((w) => '»$w«').join('  '),
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white54, fontSize: 18),
            ),
            if (unknown.isNotEmpty)
              Text(
                'Das Sprachmodell kennt nicht: ${unknown.join(', ')}',
                style: const TextStyle(color: Colors.amber, fontSize: 16),
              ),
            const SizedBox(height: 24),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 320),
              child: Column(
                children: [
                  SwitchListTile(
                    title: const Text('Dunstabzug an', style: TextStyle(color: Colors.white)),
                    value: conditions.hoodOn,
                    onChanged: (on) =>
                        notifier.setConditions(TestConditions(hoodOn: on, distanceCm: conditions.distanceCm)),
                  ),
                  TextField(
                    controller: _distance,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    style: const TextStyle(color: Colors.white),
                    decoration: const InputDecoration(labelText: 'Abstand zum Tablet (cm)'),
                    onChanged: (text) => notifier.setConditions(
                      TestConditions(hoodOn: conditions.hoodOn, distanceCm: int.tryParse(text)),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 20),
                textStyle: const TextStyle(fontSize: 22),
              ),
              onPressed: ready ? notifier.start : null,
              icon: const Icon(Icons.play_arrow),
              label: Text(status == MicStatus.loading ? 'Sprachmodell wird geladen …' : 'Test starten'),
            ),
            const SizedBox(height: 12),
            TextButton(
              style: TextButton.styleFrom(foregroundColor: Colors.white54),
              onPressed: notifier.enterFreeMode,
              child: const Text('Freier Modus'),
            ),
          ],
        ),
      ),
    );
  }
}

class _Running extends StatelessWidget {
  const _Running(this.session);

  final SpeechTestState session;

  @override
  Widget build(BuildContext context) {
    final run = session.run!;
    final target = run.target!;
    final phrase = session.settings.phrase(target);
    final minutes = target.minutes;
    return SingleChildScrollView(
      child: Column(
        children: [
          Text(
            'Aufgabe ${run.index + 1} / ${run.sequence.length}',
            style: const TextStyle(color: Colors.white54, fontSize: 18),
          ),
          const SizedBox(height: 16),
          const Text('Sage:', style: TextStyle(color: Colors.white70, fontSize: 24)),
          Text(
            '»$phrase«',
            textAlign: TextAlign.center,
            style: TextStyle(color: _warmWhite, fontSize: phrase.length > 14 ? 48 : 72, fontWeight: FontWeight.bold),
          ),
          Text(
            minutes == null ? target.command.label : '${target.command.label} · $minutes min',
            style: const TextStyle(color: Colors.white54, fontSize: 18),
          ),
          const SizedBox(height: 24),
          _FeedbackLine(session.feedback, session.feedbackKind),
          if (run.missedAttempts > 0)
            Text('Nicht erkannt: ${run.missedAttempts}×', style: const TextStyle(color: Colors.white38, fontSize: 16)),
        ],
      ),
    );
  }
}

/// Gehörtes mit Bewertung: grün = richtig, rot = falscher Befehl, grau = verworfen.
class _FeedbackLine extends StatelessWidget {
  const _FeedbackLine(this.result, this.kind);

  final SpeechResult? result;
  final FeedbackKind? kind;

  @override
  Widget build(BuildContext context) {
    final result = this.result;
    if (result == null) {
      return const Text('Warte auf Befehl …', style: TextStyle(color: Colors.white38, fontSize: 22));
    }
    final (color, prefix) = switch (kind) {
      FeedbackKind.correct => (Colors.greenAccent, '✓ '),
      FeedbackKind.wrong => (Colors.redAccent, '✗ '),
      FeedbackKind.rejected => (Colors.grey, ''),
      FeedbackKind.neutral || null => (_warmWhite, ''),
    };
    return Column(
      children: [
        Text(
          '$prefix${result.text}',
          textAlign: TextAlign.center,
          style: TextStyle(color: color, fontSize: 32, fontWeight: FontWeight.bold),
        ),
        if (!result.accepted)
          Text('verworfen – ${result.decision.label}', style: TextStyle(color: color, fontSize: 18)),
      ],
    );
  }
}

class _Free extends ConsumerWidget {
  const _Free(this.session);

  final SpeechTestState session;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(speechTestProvider.notifier);
    final log = session.log;
    return Column(
      children: [
        Text(
          'Freier Modus · ${log.length} Äußerungen, ${log.where((e) => e.result.accepted).length} ausgelöst',
          style: const TextStyle(color: Colors.white54, fontSize: 18),
        ),
        const SizedBox(height: 12),
        _FeedbackLine(session.feedback, session.feedbackKind),
        const SizedBox(height: 12),
        Expanded(
          child: ListView.builder(
            itemCount: log.length,
            itemBuilder: (context, i) {
              final result = log[log.length - 1 - i].result;
              return Text(
                result.details,
                textAlign: TextAlign.center,
                style: TextStyle(color: result.accepted ? _warmWhite : Colors.grey, fontSize: 16),
              );
            },
          ),
        ),
        Wrap(
          spacing: 12,
          alignment: WrapAlignment.center,
          children: [
            TextButton(onPressed: notifier.backToIntro, child: const Text('Zurück')),
            TextButton(onPressed: log.isEmpty ? null : notifier.clearLog, child: const Text('Protokoll leeren')),
            _DownloadButton(log.isEmpty ? null : notifier.downloadLog),
          ],
        ),
      ],
    );
  }
}

class _DownloadButton extends StatelessWidget {
  const _DownloadButton(this.download);

  final Future<String?> Function()? download;

  @override
  Widget build(BuildContext context) => FilledButton.icon(
    onPressed: download == null
        ? null
        : () async {
            final messenger = ScaffoldMessenger.of(context);
            try {
              final path = await download!();
              messenger.showSnackBar(SnackBar(content: Text('Gespeichert: $path')));
            } catch (e) {
              messenger.showSnackBar(SnackBar(content: Text('Download fehlgeschlagen: $e')));
            }
          },
    icon: const Icon(Icons.download),
    label: const Text('CSV herunterladen'),
  );
}

class _Summary extends ConsumerWidget {
  const _Summary(this.session);

  final SpeechTestState session;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(speechTestProvider.notifier);
    final results = session.run!.results;

    TableRow row(List<String> cells, {bool bold = false}) => TableRow(
      children: [
        for (final (i, c) in cells.indexed)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
            child: Text(
              c,
              textAlign: i == 0 ? TextAlign.left : TextAlign.right,
              style: TextStyle(color: _warmWhite, fontSize: 15, fontWeight: bold ? FontWeight.bold : FontWeight.normal),
            ),
          ),
      ],
    );
    TableRow summaryRow(String name, Iterable<TrialResult<SpeechIntent>> trials, {bool bold = false}) {
      final s = summarizeSpeech(trials.toList(), session.heard);
      final time = s.meanReactionTime;
      return row([
        name,
        '${s.correct} / ${s.trials}',
        '${s.firstAttempt}',
        '${s.skipped}',
        '${s.missed}',
        '${s.wrong}',
        '${s.rejectedGate}',
        '${s.rejectedFilter}',
        time == null ? '–' : '${(time.inMilliseconds / 1000).toStringAsFixed(2)} s',
      ], bold: bold);
    }

    return Center(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Test abgeschlossen',
              style: TextStyle(color: _warmWhite, fontSize: 36, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Table(
                defaultColumnWidth: const IntrinsicColumnWidth(),
                border: TableBorder(horizontalInside: BorderSide(color: Colors.white.withValues(alpha: 0.12))),
                children: [
                  row([
                    'Befehl',
                    'Richtig',
                    '1. Versuch',
                    'Übersprungen',
                    'Nicht erkannt',
                    'Falsch',
                    'Gate',
                    'Filter',
                    'Ø Reaktion',
                  ], bold: true),
                  for (final command in SpeechCommand.values)
                    if (results.any((r) => r.target.command == command))
                      summaryRow(
                        command == SpeechCommand.timerCustom ? command.label : session.settings.word(command),
                        results.where((r) => r.target.command == command),
                      ),
                  summaryRow('Gesamt', results, bold: true),
                ],
              ),
            ),
            const SizedBox(height: 24),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              alignment: WrapAlignment.center,
              children: [
                _DownloadButton(notifier.downloadResults),
                OutlinedButton(onPressed: notifier.enterFreeMode, child: const Text('Freier Modus')),
                OutlinedButton(onPressed: notifier.backToIntro, child: const Text('Neuer Test')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
