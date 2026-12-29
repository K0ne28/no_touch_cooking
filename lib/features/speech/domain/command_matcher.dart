import 'dart:math' as math;

import 'german_numbers.dart';
import 'speech_command.dart';
import 'speech_settings.dart';

/// Ergebnis der Wortprüfung, noch ohne Gate.
class CommandMatch {
  const CommandMatch({
    required this.decision,
    required this.confidence,
    required this.levelDb,
    required this.startAgoMs,
    this.command,
    this.minutes,
  });

  final SpeechCommand? command;
  final int? minutes;
  final SpeechDecision decision;
  final double confidence;
  final double levelDb;
  final int startAgoMs;
}

/// Sucht den letzten Befehl in einer Äußerung. Ein Befehl steht "allein", wenn außer
/// ihm (auch mehrfach, z. B. "weiter weiter") nichts gesagt wurde.
CommandMatch matchCommand(List<HeardWord> words, SpeechSettings settings) {
  SpeechIntent? intent;
  var start = 0;
  var length = words.length;
  var others = 0;

  for (var i = 0; i < words.length;) {
    final found = _commandAt(words, i, settings);
    if (found == null) {
      others++;
      i++;
      continue;
    }
    if (intent != null && intent != found.intent) others++;
    intent = found.intent;
    start = i;
    length = found.length;
    i += length;
  }

  final matched = words.sublist(start, start + length);
  final confidence = matched.map((w) => w.confidence).fold(1.0, math.min);
  final level = matched.map((w) => w.levelDb).fold(-90.0, math.max);
  final decision = switch (intent) {
    null => SpeechDecision.unknown,
    _ when others > 0 && !settings.allowInSentence => SpeechDecision.inSentence,
    _ when confidence < settings.minConfidence => SpeechDecision.lowConfidence,
    _ when settings.minLevelDb > SpeechSettings.levelOff && level < settings.minLevelDb => SpeechDecision.tooQuiet,
    _ => SpeechDecision.accepted,
  };
  return CommandMatch(
    command: intent?.command,
    minutes: intent?.minutes,
    decision: decision,
    confidence: confidence,
    levelDb: level,
    startAgoMs: matched.firstOrNull?.startAgoMs ?? 0,
  );
}

/// Befehl, der bei [index] beginnt, mit der Zahl seiner Wörter.
({SpeechIntent intent, int length})? _commandAt(List<HeardWord> words, int index, SpeechSettings settings) {
  // Der eigene Timer zuerst: Er passt nur zusammen mit einer Zahl.
  final minutes = _timerAt(words, index, settings.word(SpeechCommand.timerCustom));
  if (minutes != null) {
    return (intent: (command: SpeechCommand.timerCustom, minutes: minutes.$1), length: minutes.$2);
  }
  for (final command in SpeechCommand.values) {
    if (command == SpeechCommand.timerCustom) continue;
    for (final form in settings.forms(command)) {
      if (_phraseAt(words, index, form)) {
        return (intent: (command: command, minutes: null), length: form.split(' ').length);
      }
    }
  }
  return null;
}

/// Dauer und Wortzahl eines eigenen Timers: "fünf minuten timer" (auch mit "start"
/// bzw. "starten" danach) oder "timer fünf minuten".
(int, int)? _timerAt(List<HeardWord> words, int index, String timer) {
  String? at(int i) => words.elementAtOrNull(i)?.word;
  bool isUnit(int i) => at(i) == 'minute' || at(i) == 'minuten';
  final timerLength = timer.split(' ').length;

  final before = numberWords[at(index)];
  // Ohne "minuten" wäre "ein timer" mitten im Gespräch schon ein Befehl.
  if (before != null && isUnit(index + 1) && _phraseAt(words, index + 2, timer)) {
    var length = 2 + timerLength;
    if (at(index + length) == 'start' || at(index + length) == 'starten') length++;
    return (before, length);
  }

  if (!_phraseAt(words, index, timer)) return null;
  final after = numberWords[at(index + timerLength)];
  if (after == null) return null;
  return (after, timerLength + (isUnit(index + timerLength + 1) ? 2 : 1));
}

bool _phraseAt(List<HeardWord> words, int index, String phrase) {
  final parts = phrase.split(' ');
  if (index + parts.length > words.length) return false;
  return Iterable<int>.generate(parts.length).every((i) => words[index + i].word == parts[i]);
}
