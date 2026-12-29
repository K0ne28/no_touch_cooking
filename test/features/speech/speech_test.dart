import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:no_touch_cooking/features/gesture_test/domain/test_run.dart';
import 'package:no_touch_cooking/features/speech/domain/command_matcher.dart';
import 'package:no_touch_cooking/features/speech/domain/speech_command.dart';
import 'package:no_touch_cooking/features/speech/domain/speech_settings.dart';
import 'package:no_touch_cooking/features/speech_test/domain/speech_test_report.dart';
import 'package:no_touch_cooking/features/speech_test/domain/speech_test_sequence.dart';

List<HeardWord> _words(String text, {double confidence = 1, double levelDb = -20}) => [
  for (final word in text.split(' ')) HeardWord(word: word, confidence: confidence, levelDb: levelDb),
];

void main() {
  group('matchCommand', () {
    SpeechDecision decide(String text, [SpeechSettings settings = const SpeechSettings()]) =>
        matchCommand(_words(text), settings).decision;

    test('allein gesprochen, auch wiederholt, wird angenommen', () {
      expect(matchCommand(_words('zurück'), const SpeechSettings()).command, SpeechCommand.back);
      expect(decide('weiter weiter'), SpeechDecision.accepted);
      expect(decide('[unk]'), SpeechDecision.unknown);
    });

    test('im Satz nur, wenn erlaubt; dann zählt der letzte Befehl', () {
      expect(decide('[unk] weiter'), SpeechDecision.inSentence);
      expect(decide('zurück weiter'), SpeechDecision.inSentence);
      final match = matchCommand(_words('zurück [unk] weiter'), const SpeechSettings(allowInSentence: true));
      expect(match.decision, SpeechDecision.accepted);
      expect(match.command, SpeechCommand.next);
    });

    test('geänderte Befehlswörter mit mehreren Wörtern', () {
      const settings = SpeechSettings(words: {SpeechCommand.next: 'nächster schritt'});
      expect(matchCommand(_words('nächster schritt'), settings).command, SpeechCommand.next);
      expect(decide('weiter', settings), SpeechDecision.unknown);
    });

    test('Mindestkonfidenz und Mindestpegel', () {
      const settings = SpeechSettings(minConfidence: 0.8, minLevelDb: -30);
      expect(matchCommand(_words('weiter', confidence: 0.5), settings).decision, SpeechDecision.lowConfidence);
      expect(matchCommand(_words('weiter', levelDb: -45), settings).decision, SpeechDecision.tooQuiet);
      expect(decide('weiter', settings), SpeechDecision.accepted);
    });

    test('Timer starten, stoppen und mit eigener Dauer', () {
      SpeechIntent? heard(String text) {
        final match = matchCommand(_words(text), const SpeechSettings());
        final command = match.command;
        return command == null ? null : (command: command, minutes: match.minutes);
      }

      expect(heard('timer start'), (command: SpeechCommand.timerStart, minutes: null));
      expect(heard('timer starten'), (command: SpeechCommand.timerStart, minutes: null));
      expect(heard('timer stopp'), (command: SpeechCommand.timerStop, minutes: null));
      expect(heard('timer stoppen'), (command: SpeechCommand.timerStop, minutes: null));
      expect(heard('fünf minuten timer'), (command: SpeechCommand.timerCustom, minutes: 5));
      expect(heard('eine minute timer'), (command: SpeechCommand.timerCustom, minutes: 1));
      expect(heard('timer fünfundzwanzig minuten'), (command: SpeechCommand.timerCustom, minutes: 25));
      expect(heard('timer acht'), (command: SpeechCommand.timerCustom, minutes: 8));
      expect(heard('timer'), isNull);
      expect(heard('fünf minuten'), isNull);
      expect(heard('ein timer'), isNull);
      expect(decide('fünf minuten timer'), SpeechDecision.accepted);
      expect(decide('fünf minuten timer starten'), SpeechDecision.accepted);
    });
  });

  test('Alles, was der Test verlangt, steht in der Grammatik', () {
    const settings = SpeechSettings();
    final phrases = settings.grammarPhrases.toSet();
    final sequence = buildSpeechSequence(random: math.Random(3));
    expect(sequence, hasLength(28));
    expect(sequence.map(settings.phrase).where((p) => !phrases.contains(p)), isEmpty);
    final durations = [for (final intent in sequence) ?intent.minutes];
    expect(durations.toSet(), hasLength(4));
  });

  test('Eigener Timer mit falscher Dauer zählt als falsch', () {
    final run = TestRun<SpeechIntent>(
      sequence: const [(command: SpeechCommand.timerCustom, minutes: 15)],
      trialStartedAt: DateTime(2026),
    );
    final (_, kind) = run.onInput(
      (command: SpeechCommand.timerCustom, minutes: 50),
      accepted: true,
      time: DateTime(2026),
    );
    expect(kind, FeedbackKind.wrong);
  });

  test('Einstellungen überstehen Speichern und Laden', () {
    const settings = SpeechSettings(words: {SpeechCommand.timerStop: 'halt'}, pauseMs: 800, decoysEnabled: true);
    final loaded = SpeechSettings.fromJson(settings.toJson());
    expect(loaded.summary, settings.summary);
    expect(loaded.commandWords, settings.commandWords);
    // Die früher gespeicherte Nachlaufzeit von 1000 ms gilt nicht mehr.
    expect(SpeechSettings.fromJson({'gateGraceMs': 1000}).gateGraceMs, 0);
  });

  test('CSV: eine Zeile pro Aufgabe mit getrennten Verwerfungen und ohne Semikolon in Feldern', () {
    final start = DateTime(2026, 12, 23, 12);
    const SpeechIntent target = (command: SpeechCommand.timerCustom, minutes: 5);
    SpeechResult heard(SpeechDecision decision) => SpeechResult(
      id: 0,
      text: 'fünf minuten timer',
      command: SpeechCommand.timerCustom,
      minutes: 5,
      decision: decision,
      time: start,
      spokenAt: start,
    );
    final csv = speechTestToCsv(
      [
        TrialResult<SpeechIntent>(
          number: 1,
          target: target,
          skipped: false,
          wrongAttempts: const [(command: SpeechCommand.timerCustom, minutes: 50)],
          rejectedAttempts: 3,
          missedAttempts: 2,
          startedAt: start,
          reactionTime: const Duration(milliseconds: 1500),
        ),
      ],
      {
        1: [
          heard(SpeechDecision.notFacing),
          heard(SpeechDecision.inSentence),
          heard(SpeechDecision.tooQuiet),
          heard(SpeechDecision.accepted),
        ],
      },
      const TestConditions(hoodOn: true, distanceCm: 80),
      const SpeechSettings(),
    ).trim().split('\n');

    final header = csv.first.split(';');
    final row = csv[1].split(';');
    expect(row, hasLength(header.length));
    String column(String name) => row[header.indexOf(name)];
    expect(column('wort'), 'fünf minuten timer');
    expect(column('minuten'), '5');
    expect(column('falsche_befehle'), 'timerCustom:50');
    expect(column('reaktionszeit_ms'), '1500');
    expect(column('beim_ersten_versuch'), 'nein');
    expect(column('nicht_erkannt'), '2');
    expect(column('verworfen_gate'), '1');
    expect(column('verworfen_filter'), '2');
    expect(column('dunstabzug'), 'an');
    expect(column('abstand_cm'), '80');
  });
}
