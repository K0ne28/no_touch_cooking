import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/app_view.dart';
import '../../gesture/application/gesture_providers.dart';
import '../../gesture/application/vision_providers.dart';
import '../../gesture/domain/gesture_event.dart';
import '../domain/test_report.dart';
import '../domain/test_run.dart';
import '../domain/test_sequence.dart';

enum TestPhase { intro, running, finished, free }

class GestureFeedback {
  const GestureFeedback(this.event, this.kind);

  final GestureEvent event;
  final FeedbackKind kind;
}

class TestSessionState {
  const TestSessionState({this.phase = TestPhase.intro, this.run, this.feedback});

  final TestPhase phase;
  final TestRun<GestureType>? run;

  /// Zuletzt erkannte Geste mit Bewertung.
  final GestureFeedback? feedback;
}

final testSessionProvider = NotifierProvider<TestSessionNotifier, TestSessionState>(TestSessionNotifier.new);

class TestSessionNotifier extends Notifier<TestSessionState> {
  /// Pause nach einer richtigen Geste, damit das grüne Feedback sichtbar ist.
  static const _correctPause = Duration(milliseconds: 800);

  Timer? _nextTimer;

  @override
  TestSessionState build() {
    ref.onDispose(() => _nextTimer?.cancel());
    ref.listen(gestureProvider.select((s) => s.latest), (_, event) {
      if (event != null) _onGesture(event);
    });
    return const TestSessionState();
  }

  void start() {
    _nextTimer?.cancel();
    state = TestSessionState(
      phase: TestPhase.running,
      run: TestRun(sequence: buildTestSequence(testGestures), trialStartedAt: DateTime.now()),
    );
  }

  void skip() {
    final run = state.run;
    if (state.phase != TestPhase.running || run == null) return;
    _setRun(run.skip(DateTime.now()), feedback: null);
  }

  void enterFreeMode() {
    _nextTimer?.cancel();
    state = TestSessionState(phase: TestPhase.free, run: state.run);
  }

  void backToIntro() {
    _nextTimer?.cancel();
    state = const TestSessionState();
  }

  String _csvName() {
    final now = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    return 'gestentest_${now.year}${two(now.month)}${two(now.day)}_${two(now.hour)}${two(now.minute)}${two(now.second)}.csv';
  }

  Future<void> shareResults() async {
    final run = state.run;
    if (run == null) return;
    await ref.read(visionChannelProvider).shareFile(_csvName(), resultsToCsv(run.results), 'text/csv');
  }

  /// Speichert die CSV im Download-Ordner und liefert den Speicherort.
  Future<String?> downloadResults() async {
    final run = state.run;
    if (run == null) return null;
    return ref.read(visionChannelProvider).saveFile(_csvName(), resultsToCsv(run.results), 'text/csv');
  }

  void _onGesture(GestureEvent event) {
    if (ref.read(appViewProvider) != AppView.gestureTest) return;
    switch (state.phase) {
      case TestPhase.running:
        final run = state.run!;
        final (updated, kind) = run.onGesture(event);
        if (kind == null) return;
        _setRun(updated, feedback: GestureFeedback(event, kind));
        if (kind == FeedbackKind.correct) {
          _nextTimer?.cancel();
          _nextTimer = Timer(_correctPause, () {
            final current = state.run;
            if (state.phase == TestPhase.running && current != null && current.awaitingNext) {
              _setRun(current.next(DateTime.now()), feedback: null);
            }
          });
        }
      case TestPhase.free:
        state = TestSessionState(
          phase: TestPhase.free,
          run: state.run,
          feedback: GestureFeedback(event, event.accepted ? FeedbackKind.neutral : FeedbackKind.rejected),
        );
      case TestPhase.intro:
      case TestPhase.finished:
        break;
    }
  }

  void _setRun(TestRun<GestureType> run, {required GestureFeedback? feedback}) {
    state = TestSessionState(
      phase: run.finished ? TestPhase.finished : TestPhase.running,
      run: run,
      feedback: feedback,
    );
  }
}
