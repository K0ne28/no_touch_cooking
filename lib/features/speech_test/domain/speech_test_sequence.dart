import 'dart:math' as math;

import '../../gesture_test/domain/test_sequence.dart';
import '../../speech/domain/speech_command.dart';

/// Dauern für die Aufgaben mit eigenem Timer, darunter ähnlich klingende Paare.
const testTimerMinutes = [1, 2, 3, 5, 8, 10, 12, 13, 15, 20, 25, 30, 45, 50];

/// Jeder Befehl 4× in zufälliger Reihenfolge; jeder eigene Timer mit anderer Dauer.
List<SpeechIntent> buildSpeechSequence({math.Random? random}) {
  final rng = random ?? math.Random();
  final minutes = [...testTimerMinutes]..shuffle(rng);
  var next = 0;
  return [
    for (final command in buildTestSequence(SpeechCommand.values, random: rng))
      (command: command, minutes: command == SpeechCommand.timerCustom ? minutes[next++] : null),
  ];
}
