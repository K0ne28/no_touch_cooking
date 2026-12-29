import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/app_view.dart';
import '../../gesture/application/vision_providers.dart';
import '../../gesture_test/domain/test_run.dart';
import '../../speech/application/speech_providers.dart';
import '../../speech/domain/speech_command.dart';
import '../../speech/domain/speech_settings.dart';
import '../domain/speech_test_report.dart';
import '../domain/speech_test_sequence.dart';

enum SpeechTestPhase { intro, running, finished, free }

class SpeechTestState {
  const SpeechTestState({
    this.phase = SpeechTestPhase.intro,
    this.conditions = const TestConditions(),
    this.settings = const SpeechSettings(),
    this.run,
    this.heard = const {},
    this.log = const [],
    this.feedback,
    this.feedbackKind,
  });

  final SpeechTestPhase phase;
  final TestConditions conditions;

  /// Einstellungen beim Start des Durchlaufs.
  final SpeechSettings settings;
  final TestRun<SpeechIntent>? run;
  final HeardByTrial heard;

  /// Protokoll des freien Modus, älteste zuerst.
  final List<LogEntry> log;

  /// Zuletzt Gehörtes mit Bewertung.
  final SpeechResult? feedback;
  final FeedbackKind? feedbackKind;

  SpeechTestState copyWith({
    SpeechTestPhase? phase,
    TestConditions? conditions,
    SpeechSettings? settings,
    TestRun<SpeechIntent>? run,
    HeardByTrial? heard,
    List<LogEntry>? log,
    SpeechResult? Function()? feedback,
    FeedbackKind? Function()? feedbackKind,
  }) => SpeechTestState(
    phase: phase ?? this.phase,
    conditions: conditions ?? this.conditions,
    settings: settings ?? this.settings,
    run: run ?? this.run,
    heard: heard ?? this.heard,
    log: log ?? this.log,
    feedback: feedback == null ? this.feedback : feedback(),
    feedbackKind: feedbackKind == null ? this.feedbackKind : feedbackKind(),
  );
}

final speechTestProvider = NotifierProvider<SpeechTestNotifier, SpeechTestState>(SpeechTestNotifier.new);

class SpeechTestNotifier extends Notifier<SpeechTestState> {
  /// Pause nach einem richtigen Befehl, damit das grüne Feedback sichtbar ist.
  static const _correctPause = Duration(milliseconds: 800);

  Timer? _nextTimer;

  @override
  SpeechTestState build() {
    ref.onDispose(() => _nextTimer?.cancel());
    ref.listen(speechProvider.select((s) => s.latest), (_, result) {
      if (result != null) _onResult(result);
    });
    return const SpeechTestState();
  }

  void setConditions(TestConditions conditions) => state = state.copyWith(conditions: conditions);

  void start() {
    _nextTimer?.cancel();
    state = state.copyWith(
      phase: SpeechTestPhase.running,
      settings: ref.read(speechSettingsProvider),
      run: TestRun(sequence: buildSpeechSequence(), trialStartedAt: DateTime.now()),
      heard: const {},
      feedback: () => null,
      feedbackKind: () => null,
    );
  }

  /// Etwas wurde gesagt, aber nichts erkannt. Die Aufgabe bleibt.
  void miss() {
    final run = state.run;
    if (state.phase != SpeechTestPhase.running || run == null) return;
    state = state.copyWith(run: run.miss(), feedback: () => null, feedbackKind: () => null);
  }

  void skip() {
    final run = state.run;
    if (state.phase != SpeechTestPhase.running || run == null) return;
    _setRun(run.skip(DateTime.now()));
  }

  void enterFreeMode() {
    _nextTimer?.cancel();
    state = state.copyWith(phase: SpeechTestPhase.free, feedback: () => null, feedbackKind: () => null);
  }

  void backToIntro() {
    _nextTimer?.cancel();
    state = state.copyWith(phase: SpeechTestPhase.intro, feedback: () => null, feedbackKind: () => null);
  }

  void clearLog() => state = state.copyWith(log: const [], feedback: () => null);

  /// Speichert die Testergebnisse im Download-Ordner und liefert den Speicherort.
  Future<String?> downloadResults() async {
    final run = state.run;
    if (run == null) return null;
    final csv = speechTestToCsv(run.results, state.heard, state.conditions, state.settings);
    return _save('sprachtest', csv);
  }

  Future<String?> downloadLog() => _save('sprachprotokoll', speechLogToCsv(state.log));

  Future<String?> _save(String prefix, String csv) {
    final now = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    final name =
        '${prefix}_${now.year}${two(now.month)}${two(now.day)}_${two(now.hour)}${two(now.minute)}${two(now.second)}.csv';
    return ref.read(visionChannelProvider).saveFile(name, csv, 'text/csv');
  }

  void _onResult(SpeechResult result) {
    if (ref.read(appViewProvider) != AppView.speechTest) return;
    switch (state.phase) {
      case SpeechTestPhase.running:
        final run = state.run!;
        // Nachzügler, die noch vor dieser Aufgabe gesprochen wurden, zählen nicht.
        if (run.awaitingNext || result.spokenAt.isBefore(run.trialStartedAt)) return;
        final number = run.index + 1;
        final heard = {
          ...state.heard,
          number: [...?state.heard[number], result],
        };
        final intent = result.intent;
        final (updated, kind) = intent == null
            ? (run, FeedbackKind.rejected)
            : run.onInput(intent, accepted: result.accepted, time: result.time);
        state = state.copyWith(run: updated, heard: heard, feedback: () => result, feedbackKind: () => kind);
        if (kind == FeedbackKind.correct) {
          _nextTimer?.cancel();
          _nextTimer = Timer(_correctPause, () {
            final current = state.run;
            if (state.phase == SpeechTestPhase.running && current != null && current.awaitingNext) {
              _setRun(current.next(DateTime.now()));
            }
          });
        }
      case SpeechTestPhase.free:
        state = state.copyWith(
          log: [...state.log, LogEntry(result, state.conditions, ref.read(speechSettingsProvider))],
          feedback: () => result,
          feedbackKind: () => result.accepted ? FeedbackKind.neutral : FeedbackKind.rejected,
        );
      case SpeechTestPhase.intro:
      case SpeechTestPhase.finished:
        break;
    }
  }

  void _setRun(TestRun<SpeechIntent> run) {
    state = state.copyWith(
      phase: run.finished ? SpeechTestPhase.finished : SpeechTestPhase.running,
      run: run,
      feedback: () => null,
      feedbackKind: () => null,
    );
  }
}
