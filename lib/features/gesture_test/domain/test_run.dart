import '../../gesture/domain/gesture_event.dart';

class TrialResult<T> {
  const TrialResult({
    required this.number,
    required this.target,
    required this.skipped,
    required this.wrongAttempts,
    required this.rejectedAttempts,
    required this.startedAt,
    this.reactionTime,
    this.missedAttempts = 0,
  });

  /// 1-basiert.
  final int number;
  final T target;
  final bool skipped;

  /// Falsch erkannte Eingaben, bevor die richtige kam.
  final List<T> wrongAttempts;

  /// Eingaben, die die Kontextprüfung (Gate) bzw. ein Filter verworfen hat.
  final int rejectedAttempts;

  /// Versuche, bei denen gar nichts erkannt wurde (von der Versuchsleitung gemeldet).
  final int missedAttempts;
  final DateTime startedAt;

  /// Zeit von der Anzeige der Aufgabe bis zur richtigen Eingabe (null bei Überspringen).
  final Duration? reactionTime;

  bool get correctAtFirstAttempt => !skipped && wrongAttempts.isEmpty && rejectedAttempts == 0 && missedAttempts == 0;
}

enum FeedbackKind { correct, wrong, rejected, neutral }

/// Ein Testdurchlauf über Eingaben vom Typ [T] (Gesten oder Sprachbefehle).
/// Unveränderlich; jede Aktion liefert einen neuen Zustand.
class TestRun<T> {
  const TestRun({
    required this.sequence,
    required this.trialStartedAt,
    this.index = 0,
    this.results = const [],
    this.wrongAttempts = const [],
    this.rejectedAttempts = 0,
    this.missedAttempts = 0,
    this.awaitingNext = false,
  });

  final List<T> sequence;
  final int index;
  final List<TrialResult<T>> results;
  final DateTime trialStartedAt;
  final List<T> wrongAttempts;
  final int rejectedAttempts;
  final int missedAttempts;

  /// Die aktuelle Aufgabe ist gelöst, die nächste folgt gleich.
  final bool awaitingNext;

  bool get finished => index >= sequence.length;
  T? get target => finished ? null : sequence[index];

  /// Wertet eine erkannte Eingabe aus. Gibt null als Feedback zurück, wenn sie
  /// ignoriert wurde (z. B. während der Pause nach einer richtigen Eingabe).
  (TestRun<T>, FeedbackKind?) onInput(T input, {required bool accepted, required DateTime time}) {
    final target = this.target;
    if (target == null || awaitingNext) return (this, null);
    if (!accepted) return (_copy(rejectedAttempts: rejectedAttempts + 1), FeedbackKind.rejected);
    if (input != target) return (_copy(wrongAttempts: [...wrongAttempts, input]), FeedbackKind.wrong);

    final result = _result(target, skipped: false, reactionTime: time.difference(trialStartedAt));
    return (_copy(results: [...results, result], awaitingNext: true), FeedbackKind.correct);
  }

  /// Versuchsleiter meldet: etwas wurde gesagt oder gezeigt, aber nicht erkannt.
  TestRun<T> miss() => finished || awaitingNext ? this : _copy(missedAttempts: missedAttempts + 1);

  /// Versuchsleiter überspringt die aktuelle Aufgabe.
  TestRun<T> skip(DateTime now) {
    final target = this.target;
    if (target == null || awaitingNext) return this;
    return _copy(results: [...results, _result(target, skipped: true)], awaitingNext: true).next(now);
  }

  /// Wechselt zur nächsten Aufgabe.
  TestRun<T> next(DateTime now) =>
      TestRun<T>(sequence: sequence, index: index + 1, results: results, trialStartedAt: now);

  TrialResult<T> _result(T target, {required bool skipped, Duration? reactionTime}) => TrialResult<T>(
    number: index + 1,
    target: target,
    skipped: skipped,
    wrongAttempts: wrongAttempts,
    rejectedAttempts: rejectedAttempts,
    missedAttempts: missedAttempts,
    startedAt: trialStartedAt,
    reactionTime: reactionTime,
  );

  TestRun<T> _copy({
    List<TrialResult<T>>? results,
    List<T>? wrongAttempts,
    int? rejectedAttempts,
    int? missedAttempts,
    bool? awaitingNext,
  }) => TestRun<T>(
    sequence: sequence,
    index: index,
    results: results ?? this.results,
    trialStartedAt: trialStartedAt,
    wrongAttempts: wrongAttempts ?? this.wrongAttempts,
    rejectedAttempts: rejectedAttempts ?? this.rejectedAttempts,
    missedAttempts: missedAttempts ?? this.missedAttempts,
    awaitingNext: awaitingNext ?? this.awaitingNext,
  );
}

extension GestureTestRun on TestRun<GestureType> {
  (TestRun<GestureType>, FeedbackKind?) onGesture(GestureEvent event) =>
      onInput(event.type, accepted: event.accepted, time: event.time);
}
