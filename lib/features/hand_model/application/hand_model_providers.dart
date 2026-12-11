import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Ob Nägel, Falten und Handlinien auf das Handmodell gezeichnet werden.
final handDetailsProvider = NotifierProvider<HandDetailsNotifier, bool>(HandDetailsNotifier.new);

class HandDetailsNotifier extends Notifier<bool> {
  @override
  bool build() => true;

  void toggle() => state = !state;
}
