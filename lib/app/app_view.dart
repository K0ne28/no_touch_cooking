import 'package:flutter_riverpod/flutter_riverpod.dart';

enum AppView { test, developer }

final appViewProvider = NotifierProvider<AppViewNotifier, AppView>(AppViewNotifier.new);

class AppViewNotifier extends Notifier<AppView> {
  @override
  AppView build() => AppView.test;

  /// Wechselt zwischen Test- und Entwickler-Ansicht.
  void toggle() => state = state == AppView.test ? AppView.developer : AppView.test;
}
