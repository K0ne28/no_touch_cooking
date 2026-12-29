import '../../gesture_test/domain/test_run.dart';
import '../../speech/domain/speech_command.dart';
import '../../speech/domain/speech_settings.dart';

/// Bedingungen, die die Versuchsleitung vor dem Test angibt.
class TestConditions {
  const TestConditions({this.hoodOn = false, this.distanceCm});

  final bool hoodOn;
  final int? distanceCm;

  List<Object> get csv => [hoodOn ? 'an' : 'aus', distanceCm ?? ''];
}

/// Eine Äußerung im freien Modus mit den Bedingungen, unter denen sie fiel.
class LogEntry {
  const LogEntry(this.result, this.conditions, this.settings);

  final SpeechResult result;
  final TestConditions conditions;
  final SpeechSettings settings;
}

/// Alles, was während einer Aufgabe gehört wurde, je Aufgabennummer (1-basiert).
typedef HeardByTrial = Map<int, List<SpeechResult>>;

class CommandSummary {
  const CommandSummary({
    required this.trials,
    required this.correct,
    required this.firstAttempt,
    required this.skipped,
    required this.missed,
    required this.wrong,
    required this.rejectedGate,
    required this.rejectedFilter,
    required this.meanReactionTime,
  });

  final int trials;
  final int correct;
  final int firstAttempt;
  final int skipped;
  final int missed;
  final int wrong;
  final int rejectedGate;
  final int rejectedFilter;
  final Duration? meanReactionTime;
}

/// Verworfene Befehle (mit erkanntem Befehlswort) nach Gate und übrigen Filtern.
({int gate, int filter}) rejections(List<SpeechResult> heard) {
  final rejected = heard.where((r) => r.command != null && !r.accepted);
  final gate = rejected.where((r) => r.decision == SpeechDecision.notFacing).length;
  return (gate: gate, filter: rejected.length - gate);
}

CommandSummary summarizeSpeech(List<TrialResult<SpeechIntent>> trials, HeardByTrial heard) {
  final times = [for (final t in trials) ?t.reactionTime];
  final rejected = [for (final t in trials) rejections(heard[t.number] ?? const [])];
  return CommandSummary(
    trials: trials.length,
    correct: trials.where((t) => !t.skipped).length,
    firstAttempt: trials.where((t) => t.correctAtFirstAttempt).length,
    skipped: trials.where((t) => t.skipped).length,
    missed: trials.fold(0, (sum, t) => sum + t.missedAttempts),
    wrong: trials.fold(0, (sum, t) => sum + t.wrongAttempts.length),
    rejectedGate: rejected.fold(0, (sum, r) => sum + r.gate),
    rejectedFilter: rejected.fold(0, (sum, r) => sum + r.filter),
    meanReactionTime: times.isEmpty
        ? null
        : Duration(microseconds: times.fold(0, (sum, d) => sum + d.inMicroseconds) ~/ times.length),
  );
}

/// CSV mit einer Zeile pro Aufgabe, Trennzeichen Semikolon (für deutsches Excel).
String speechTestToCsv(
  List<TrialResult<SpeechIntent>> results,
  HeardByTrial heard,
  TestConditions conditions,
  SpeechSettings settings,
) {
  String name(SpeechIntent intent) => [intent.command.name, ?intent.minutes].join(':');

  final buffer = StringBuffer()
    ..writeln(
      'nr;befehl;wort;minuten;ergebnis;reaktionszeit_ms;beim_ersten_versuch;nicht_erkannt;falsche_befehle;'
      'verworfen_gate;verworfen_filter;gehoert;dunstabzug;abstand_cm;start;einstellungen',
    );
  for (final r in results) {
    final trialHeard = heard[r.number] ?? const <SpeechResult>[];
    final rejected = rejections(trialHeard);
    buffer.writeln(
      [
        r.number,
        r.target.command.name,
        settings.phrase(r.target),
        r.target.minutes ?? '',
        r.skipped ? 'uebersprungen' : 'richtig',
        r.reactionTime?.inMilliseconds ?? '',
        r.correctAtFirstAttempt ? 'ja' : 'nein',
        r.missedAttempts,
        r.wrongAttempts.map(name).join('|'),
        rejected.gate,
        rejected.filter,
        trialHeard.map((h) => h.details).join(' | '),
        ...conditions.csv,
        r.startedAt.toIso8601String(),
        settings.summary,
      ].join(';'),
    );
  }
  return buffer.toString();
}

/// CSV des freien Modus: eine Zeile pro Äußerung, Dezimalkomma für deutsches Excel.
String speechLogToCsv(List<LogEntry> log) {
  final buffer = StringBuffer()
    ..writeln('zeit;gehoert;befehl;minuten;konfidenz;pegel_db;entscheidung;dunstabzug;abstand_cm;einstellungen');
  for (final LogEntry(:result, :conditions, :settings) in log) {
    buffer.writeln(
      [
        result.spokenAt.toIso8601String(),
        result.text,
        result.command?.name ?? '',
        result.minutes ?? '',
        result.confidence.toStringAsFixed(2).replaceAll('.', ','),
        result.levelDb.round(),
        result.decision.label,
        ...conditions.csv,
        settings.summary,
      ].join(';'),
    );
  }
  return buffer.toString();
}
