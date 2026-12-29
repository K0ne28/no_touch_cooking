import 'dart:collection';

/// Verlauf des Gates. Vosk meldet ein Wort erst nach der Sprechpause, bewertet wird
/// aber die Ausrichtung beim Sprechbeginn.
class GateTimeline {
  static const _keepMs = 20000;

  final _samples = Queue<(int, bool)>();

  void record(int nowMs, {required bool open}) {
    _samples.add((nowMs, open));
    while (_samples.first.$1 < nowMs - _keepMs) {
      _samples.removeFirst();
    }
  }

  /// true, wenn das Gate zum Zeitpunkt [atMs] offen war oder höchstens [graceMs] davor.
  bool allowedAt(int atMs, {required int graceMs}) {
    var openThen = false;
    for (final (ms, open) in _samples) {
      if (ms > atMs) break;
      if (open && atMs - ms <= graceMs) return true;
      openThen = open;
    }
    return openThen;
  }
}
