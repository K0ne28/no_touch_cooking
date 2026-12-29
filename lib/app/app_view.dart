import 'package:flutter_riverpod/flutter_riverpod.dart';

enum AppView {
  speechTest('Sprachtest'),
  gestureTest('Gestentest'),
  gestureDeveloper('Entwickler Gesten'),
  speechDeveloper('Entwickler Sprache'),
  handModel('Handmodell-Vorschau');

  const AppView(this.label);

  final String label;

  /// Auf diesen Seiten läuft das Mikrofon und nur das Pose-Modell.
  bool get usesSpeech => this == speechTest || this == speechDeveloper;
}

final appViewProvider = NotifierProvider<AppViewNotifier, AppView>(AppViewNotifier.new);

class AppViewNotifier extends Notifier<AppView> {
  @override
  AppView build() => AppView.speechTest;

  void show(AppView view) => state = view;
}

/// false, solange die App im Hintergrund ist.
final appForegroundProvider = NotifierProvider<AppForegroundNotifier, bool>(AppForegroundNotifier.new);

class AppForegroundNotifier extends Notifier<bool> {
  @override
  bool build() => true;

  void set(bool foreground) => state = foreground;
}
