import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/speech_command.dart';

/// Per Sprache gestellter Küchentimer.
class KitchenTimer {
  const KitchenTimer(this.remaining, {required this.running});

  final Duration remaining;
  final bool running;

  bool get done => remaining == Duration.zero;
}

/// null, solange noch kein Timer gestellt wurde.
final kitchenTimerProvider = NotifierProvider<KitchenTimerNotifier, KitchenTimer?>(KitchenTimerNotifier.new);

class KitchenTimerNotifier extends Notifier<KitchenTimer?> {
  static const _second = Duration(seconds: 1);

  Timer? _tick;

  @override
  KitchenTimer? build() {
    ref.onDispose(() => _tick?.cancel());
    return null;
  }

  /// Führt einen angenommenen Befehl aus: stellen, fortsetzen oder anhalten.
  void apply(SpeechResult result) {
    final timer = state;
    switch (result.command) {
      case SpeechCommand.timerCustom:
        _run(Duration(minutes: result.minutes!));
      case SpeechCommand.timerStart when timer != null && !timer.running && !timer.done:
        _run(timer.remaining);
      case SpeechCommand.timerStop when timer != null:
        _tick?.cancel();
        state = KitchenTimer(timer.remaining, running: false);
      default:
        break;
    }
  }

  void _run(Duration duration) {
    _tick?.cancel();
    state = KitchenTimer(duration, running: true);
    _tick = Timer.periodic(_second, (tick) {
      final remaining = state!.remaining - _second;
      if (remaining <= Duration.zero) tick.cancel();
      state = remaining <= Duration.zero
          ? const KitchenTimer(Duration.zero, running: false)
          : KitchenTimer(remaining, running: true);
    });
  }
}
