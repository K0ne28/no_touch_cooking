import 'dart:math' as math;

import '../../gesture/domain/gesture_event.dart';

/// Gesten, die im Testablauf abgefragt werden.
const testGestures = [
  GestureType.swipeLeft,
  GestureType.swipeRight,
  GestureType.swipeUp,
  GestureType.swipeDown,
  GestureType.fingerSwipeLeft,
  GestureType.fingerSwipeRight,
  GestureType.thumbsUp,
  GestureType.closeHand,
];

/// Zufällige Reihenfolge, in der jede Geste [repetitions]-mal vorkommt und dieselbe
/// Geste höchstens [maxRun]-mal direkt hintereinander steht.
List<GestureType> buildTestSequence(
  List<GestureType> gestures, {
  int repetitions = 4,
  int maxRun = 2,
  math.Random? random,
}) {
  final rng = random ?? math.Random();
  final remaining = {for (final g in gestures) g: repetitions};
  final sequence = <GestureType>[];
  final total = gestures.length * repetitions;

  // Zufällige Auswahl, gewichtet nach verbleibender Anzahl. Gesten, die die Regel
  // verletzen würden, sind gesperrt; wird eine Geste so häufig, dass sie sonst nicht
  // mehr unterzubringen wäre, wird sie bevorzugt.
  while (sequence.length < total) {
    bool blocked(GestureType g) =>
        sequence.length >= maxRun && sequence.sublist(sequence.length - maxRun).every((s) => s == g);

    final candidates = remaining.entries.where((e) => e.value > 0 && !blocked(e.key)).toList();
    if (candidates.isEmpty) {
      // Sackgasse (nur noch eine Geste übrig): neu beginnen.
      return buildTestSequence(gestures, repetitions: repetitions, maxRun: maxRun, random: rng);
    }
    final weight = candidates.fold(0, (sum, e) => sum + e.value);
    var pick = rng.nextInt(weight);
    final chosen = candidates.firstWhere((e) {
      pick -= e.value;
      return pick < 0;
    }).key;
    sequence.add(chosen);
    remaining[chosen] = remaining[chosen]! - 1;
  }
  return sequence;
}

/// Anweisung, die der Testperson angezeigt wird.
String instructionFor(GestureType type) => switch (type) {
  GestureType.swipeLeft => 'Wische mit offener Hand nach links',
  GestureType.swipeRight => 'Wische mit offener Hand nach rechts',
  GestureType.swipeUp => 'Wische mit offener Hand nach oben',
  GestureType.swipeDown => 'Wische mit offener Hand nach unten',
  GestureType.fingerSwipeLeft => 'Wische mit erhobenem Zeigefinger nach links',
  GestureType.fingerSwipeRight => 'Wische mit erhobenem Zeigefinger nach rechts',
  GestureType.thumbsUp => 'Zeige einen Daumen hoch',
  GestureType.closeHand => 'Zeige die offene Handfläche und schließe sie zur Faust',
};
