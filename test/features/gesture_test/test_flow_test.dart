import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:no_touch_cooking/features/gesture/domain/gesture_event.dart';
import 'package:no_touch_cooking/features/gesture_test/domain/test_report.dart';
import 'package:no_touch_cooking/features/gesture_test/domain/test_run.dart';
import 'package:no_touch_cooking/features/gesture_test/domain/test_sequence.dart';

GestureEvent _event(GestureType type, DateTime time, {bool accepted = true}) =>
    GestureEvent(id: 0, type: type, time: time, source: 'Test', accepted: accepted);

void main() {
  test('Reihenfolge: jede Geste 4×, nie 3× hintereinander', () {
    for (var seed = 0; seed < 200; seed++) {
      final sequence = buildTestSequence(testGestures, random: math.Random(seed));
      expect(sequence, hasLength(testGestures.length * 4));
      for (final g in testGestures) {
        expect(sequence.where((s) => s == g), hasLength(4));
      }
      for (var i = 2; i < sequence.length; i++) {
        expect(sequence[i] == sequence[i - 1] && sequence[i] == sequence[i - 2], isFalse, reason: 'Seed $seed');
      }
    }
  });

  test('Reihenfolge ist zufällig', () {
    final a = buildTestSequence(testGestures, random: math.Random(1));
    final b = buildTestSequence(testGestures, random: math.Random(2));
    expect(a, isNot(equals(b)));
  });

  group('TestRun', () {
    final start = DateTime(2026, 12, 11, 10);
    TestRun<GestureType> run() =>
        TestRun(sequence: const [GestureType.swipeLeft, GestureType.thumbsUp], trialStartedAt: start);

    test('falsche Geste bleibt stehen, richtige wertet mit Reaktionszeit', () {
      var r = run();
      final (afterWrong, wrong) = r.onGesture(_event(GestureType.swipeRight, start.add(const Duration(seconds: 1))));
      expect(wrong, FeedbackKind.wrong);
      expect(afterWrong.index, 0);

      final (afterRejected, rejected) = afterWrong.onGesture(
        _event(GestureType.swipeLeft, start.add(const Duration(seconds: 2)), accepted: false),
      );
      expect(rejected, FeedbackKind.rejected);

      final (afterCorrect, correct) = afterRejected.onGesture(
        _event(GestureType.swipeLeft, start.add(const Duration(milliseconds: 2500))),
      );
      expect(correct, FeedbackKind.correct);
      expect(afterCorrect.awaitingNext, isTrue);
      // Während der Pause nach einer richtigen Geste wird nichts gewertet.
      expect(afterCorrect.onGesture(_event(GestureType.thumbsUp, start)).$2, isNull);

      final result = afterCorrect.results.single;
      expect(result.wrongAttempts, [GestureType.swipeRight]);
      expect(result.rejectedAttempts, 1);
      expect(result.reactionTime, const Duration(milliseconds: 2500));

      r = afterCorrect.next(start.add(const Duration(seconds: 3)));
      expect(r.target, GestureType.thumbsUp);
      expect(r.wrongAttempts, isEmpty);
    });

    test('Überspringen führt zur nächsten Aufgabe und am Ende zum Abschluss', () {
      var r = run().skip(start);
      expect(r.results.single.skipped, isTrue);
      expect(r.target, GestureType.thumbsUp);
      r = r.skip(start);
      expect(r.finished, isTrue);
    });
  });

  test('Zusammenfassung und CSV', () {
    final start = DateTime(2026, 12, 11, 10);
    final results = <TrialResult<GestureType>>[
      TrialResult(
        number: 1,
        target: GestureType.swipeLeft,
        skipped: false,
        wrongAttempts: const [GestureType.swipeRight],
        rejectedAttempts: 0,
        startedAt: start,
        reactionTime: const Duration(milliseconds: 1000),
      ),
      TrialResult(
        number: 2,
        target: GestureType.swipeLeft,
        skipped: false,
        wrongAttempts: const [],
        rejectedAttempts: 2,
        startedAt: start,
        reactionTime: const Duration(milliseconds: 2000),
      ),
      TrialResult(
        number: 3,
        target: GestureType.thumbsUp,
        skipped: true,
        wrongAttempts: const [],
        rejectedAttempts: 0,
        startedAt: start,
      ),
    ];

    final summary = summarize(results, testGestures);
    expect(summary.map((s) => s.type), [GestureType.swipeLeft, GestureType.thumbsUp]);
    expect(summary.first.correct, 2);
    expect(summary.first.wrongAttempts, 1);
    expect(summary.first.rejectedAttempts, 2);
    expect(summary.first.meanReactionTime, const Duration(milliseconds: 1500));
    expect(summary.last.skipped, 1);
    expect(summary.last.meanReactionTime, isNull);

    final lines = resultsToCsv(results).trim().split('\n');
    expect(lines.first, 'nr;geste;ergebnis;reaktionszeit_ms;fehlversuche;falsche_gesten;verworfen_gate;start');
    expect(lines[1], startsWith('1;swipeLeft;richtig;1000;1;swipeRight;0;'));
    expect(lines[3], startsWith('3;thumbsUp;uebersprungen;;0;;0;'));
  });
}
