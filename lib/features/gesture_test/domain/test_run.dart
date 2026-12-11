import '../../gesture/domain/gesture_event.dart';

class TrialResult {
  const TrialResult({
    required this.number,
    required this.target,
    required this.skipped,
    required this.wrongAttempts,
    required this.rejectedAttempts,
    required this.startedAt,
    this.reactionTime,
  });

  /// 1-basiert.
  final int number;
  final GestureType target;
  final bool skipped;

  /// Falsch erkannte Gesten, bevor die richtige kam.
  final List<GestureType> wrongAttempts;

  /// Gesten, die die Kontextprüfung (Gate) verworfen hat.
  final int rejectedAttempts;
  final DateTime startedAt;

  /// Zeit von der Anzeige der Aufgabe bis zur richtigen Geste (null bei Überspringen).
  final Duration? reactionTime;
}

enum FeedbackKind { correct, wrong, rejected, neutral }

/// Ein Testdurchlauf. Unveränderlich; jede Aktion liefert einen neuen Zustand.
class TestRun {
  const TestRun({
    required this.sequence,
    required this.trialStartedAt,
    this.index = 0,
    this.results = const [],
    this.wrongAttempts = const [],
    this.rejectedAttempts = 0,
    this.awaitingNext = false,
  });

  final List<GestureType> sequence;
  final int index;
  final List<TrialResult> results;
  final DateTime trialStartedAt;
  final List<GestureType> wrongAttempts;
  final int rejectedAttempts;

  /// Die aktuelle Aufgabe ist gelöst, die nächste folgt gleich.
  final bool awaitingNext;

  bool get finished => index >= sequence.length;
  GestureType? get target => finished ? null : sequence[index];

  /// Wertet eine erkannte Geste aus. Gibt null als Feedback zurück, wenn die Geste
  /// ignoriert wurde (z. B. während der Pause nach einer richtigen Geste).
  (TestRun, FeedbackKind?) onGesture(GestureEvent event) {
    final target = this.target;
    if (target == null || awaitingNext) return (this, null);
    if (!event.accepted) return (_copy(rejectedAttempts: rejectedAttempts + 1), FeedbackKind.rejected);
    if (event.type != target) return (_copy(wrongAttempts: [...wrongAttempts, event.type]), FeedbackKind.wrong);

    final result = TrialResult(
      number: index + 1,
      target: target,
      skipped: false,
      wrongAttempts: wrongAttempts,
      rejectedAttempts: rejectedAttempts,
      startedAt: trialStartedAt,
      reactionTime: event.time.difference(trialStartedAt),
    );
    return (_copy(results: [...results, result], awaitingNext: true), FeedbackKind.correct);
  }

  /// Versuchsleiter überspringt die aktuelle Aufgabe.
  TestRun skip(DateTime now) {
    final target = this.target;
    if (target == null || awaitingNext) return this;
    final result = TrialResult(
      number: index + 1,
      target: target,
      skipped: true,
      wrongAttempts: wrongAttempts,
      rejectedAttempts: rejectedAttempts,
      startedAt: trialStartedAt,
    );
    return _copy(results: [...results, result], awaitingNext: true).next(now);
  }

  /// Wechselt zur nächsten Aufgabe.
  TestRun next(DateTime now) => TestRun(sequence: sequence, index: index + 1, results: results, trialStartedAt: now);

  TestRun _copy({
    List<TrialResult>? results,
    List<GestureType>? wrongAttempts,
    int? rejectedAttempts,
    bool? awaitingNext,
  }) => TestRun(
    sequence: sequence,
    index: index,
    results: results ?? this.results,
    trialStartedAt: trialStartedAt,
    wrongAttempts: wrongAttempts ?? this.wrongAttempts,
    rejectedAttempts: rejectedAttempts ?? this.rejectedAttempts,
    awaitingNext: awaitingNext ?? this.awaitingNext,
  );
}
