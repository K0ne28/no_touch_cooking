import '../../gesture/domain/gesture_event.dart';
import 'test_run.dart';

class GestureSummary {
  const GestureSummary({
    required this.type,
    required this.trials,
    required this.correct,
    required this.skipped,
    required this.wrongAttempts,
    required this.rejectedAttempts,
    required this.meanReactionTime,
  });

  /// null bei der Gesamtzusammenfassung.
  final GestureType? type;
  final int trials;
  final int correct;
  final int skipped;
  final int wrongAttempts;
  final int rejectedAttempts;

  /// Mittel über die richtig gelösten Aufgaben (null, wenn keine).
  final Duration? meanReactionTime;
}

/// Zusammenfassung pro Geste in der Reihenfolge von [order].
List<GestureSummary> summarize(List<TrialResult<GestureType>> results, List<GestureType> order) => [
  for (final type in order)
    if (results.any((r) => r.target == type)) _summary(type, results.where((r) => r.target == type).toList()),
];

/// Zusammenfassung über alle Aufgaben.
GestureSummary summarizeAll(List<TrialResult<GestureType>> results) => _summary(null, results);

GestureSummary _summary(GestureType? type, List<TrialResult<GestureType>> trials) {
  final times = [for (final t in trials) ?t.reactionTime];
  return GestureSummary(
    type: type,
    trials: trials.length,
    correct: trials.where((t) => !t.skipped).length,
    skipped: trials.where((t) => t.skipped).length,
    wrongAttempts: trials.fold(0, (sum, t) => sum + t.wrongAttempts.length),
    rejectedAttempts: trials.fold(0, (sum, t) => sum + t.rejectedAttempts),
    meanReactionTime: times.isEmpty
        ? null
        : Duration(microseconds: times.fold(0, (sum, d) => sum + d.inMicroseconds) ~/ times.length),
  );
}

/// CSV mit einer Zeile pro Aufgabe, Trennzeichen Semikolon (für deutsches Excel).
String resultsToCsv(List<TrialResult<GestureType>> results) {
  final buffer = StringBuffer()
    ..writeln('nr;geste;ergebnis;reaktionszeit_ms;fehlversuche;falsche_gesten;verworfen_gate;start');
  for (final r in results) {
    buffer.writeln(
      [
        r.number,
        r.target.name,
        r.skipped ? 'uebersprungen' : 'richtig',
        r.reactionTime?.inMilliseconds ?? '',
        r.wrongAttempts.length,
        r.wrongAttempts.map((g) => g.name).join('|'),
        r.rejectedAttempts,
        r.startedAt.toIso8601String(),
      ].join(';'),
    );
  }
  return buffer.toString();
}
