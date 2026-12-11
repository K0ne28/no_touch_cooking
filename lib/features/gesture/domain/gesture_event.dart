import 'dart:ui';

enum GestureType {
  swipeLeft('Wischen links', '←'),
  swipeRight('Wischen rechts', '→'),
  swipeUp('Wischen hoch', '↑'),
  swipeDown('Wischen runter', '↓'),
  fingerSwipeLeft('Zeigefinger links', '☝←'),
  fingerSwipeRight('Zeigefinger rechts', '☝→'),
  thumbsUp('Daumen hoch', '👍'),
  closeHand('Hand schließen', '✊');

  const GestureType(this.label, this.symbol);

  final String label;
  final String symbol;

  /// Bewegungsrichtung bei Wischgesten, sonst null.
  Offset? get direction => switch (this) {
    swipeLeft || fingerSwipeLeft => const Offset(-1, 0),
    swipeRight || fingerSwipeRight => const Offset(1, 0),
    swipeUp => const Offset(0, -1),
    swipeDown => const Offset(0, 1),
    thumbsUp || closeHand => null,
  };
}

class GestureEvent {
  const GestureEvent({
    required this.id,
    required this.type,
    required this.time,
    required this.source,
    required this.accepted,
  });

  /// Fortlaufende Nummer, damit die UI neue Ereignisse erkennt.
  final int id;
  final GestureType type;
  final DateTime time;

  /// Woraus die Geste erkannt wurde, z. B. "offene Hand · rechte Hand" oder "Handgelenk links".
  final String source;

  /// false, wenn die Kontextprüfung (Gate) die Geste verworfen hat.
  final bool accepted;
}
