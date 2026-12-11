/// Zählt Ereignisse im gleitenden Zeitfenster und liefert daraus die Rate pro Sekunde.
class FpsCounter {
  FpsCounter({this.window = const Duration(seconds: 1)});

  final Duration window;
  final _timestamps = <Duration>[];

  double tick(Duration now) {
    _timestamps.add(now);
    while (_timestamps.isNotEmpty && now - _timestamps.first > window) {
      _timestamps.removeAt(0);
    }
    if (_timestamps.length < 2) return 0;
    final span = now - _timestamps.first;
    if (span == Duration.zero) return 0;
    return (_timestamps.length - 1) * Duration.microsecondsPerSecond / span.inMicroseconds;
  }

  void reset() => _timestamps.clear();
}
