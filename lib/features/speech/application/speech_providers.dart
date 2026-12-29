import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../app/app_view.dart';
import '../../gesture/application/gesture_providers.dart';
import '../../gesture/domain/attention_gate.dart';
import '../data/speech_channel.dart';
import '../domain/command_matcher.dart';
import '../domain/gate_timeline.dart';
import '../domain/speech_command.dart';
import '../domain/speech_settings.dart';
import 'kitchen_timer_provider.dart';

final speechChannelProvider = Provider<SpeechChannel>((ref) => SpeechChannel());

/// Wird in main() gesetzt. Ohne Speicher gelten Einstellungen nur bis zum Beenden.
final sharedPreferencesProvider = Provider<SharedPreferences?>((ref) => null);

final speechSettingsProvider = NotifierProvider<SpeechSettingsNotifier, SpeechSettings>(SpeechSettingsNotifier.new);

class SpeechSettingsNotifier extends Notifier<SpeechSettings> {
  static const _key = 'speech_settings';

  @override
  SpeechSettings build() {
    final stored = ref.watch(sharedPreferencesProvider)?.getString(_key);
    if (stored == null) return const SpeechSettings();
    try {
      return SpeechSettings.fromJson(jsonDecode(stored) as Map<String, Object?>);
    } catch (_) {
      return const SpeechSettings();
    }
  }

  void change(SpeechSettings Function(SpeechSettings settings) update) {
    state = update(state);
    unawaited(ref.read(sharedPreferencesProvider)?.setString(_key, jsonEncode(state.toJson())));
  }

  void reset() {
    state = const SpeechSettings();
    unawaited(ref.read(sharedPreferencesProvider)?.remove(_key));
  }
}

/// Ausrichtung mit den Grenzwinkeln der Sprachsteuerung.
final speechOrientationProvider = Provider<OrientationState>((ref) {
  final orientation = ref.watch(orientationProvider);
  final settings = ref.watch(speechSettingsProvider);
  final face = classifyAttention(orientation.head?.deviationDeg, settings.faceMaxAngleDeg);
  final shoulders = classifyAttention(orientation.shoulders?.angleDeg, settings.shoulderMaxAngleDeg);
  return OrientationState(
    head: orientation.head,
    shoulders: orientation.shoulders,
    faceAttention: face,
    shoulderAttention: shoulders,
    gateMode: settings.gateMode,
    gateOpen: settings.gateMode.passes(face: face, shoulders: shoulders),
  );
});

/// Aktueller Mikrofonpegel in dBFS, getrennt, weil er zehnmal pro Sekunde kommt.
final micLevelProvider = NotifierProvider<MicLevelNotifier, double>(MicLevelNotifier.new);

class MicLevelNotifier extends Notifier<double> {
  @override
  double build() => -90;

  void set(double db) => state = db;
}

enum MicPermission { unknown, granted, denied }

enum MicStatus { off, loading, listening }

class SpeechState {
  const SpeechState({
    this.permission = MicPermission.unknown,
    this.status = MicStatus.off,
    this.partial = '',
    this.noiseSuppressorAvailable,
    this.unknownWords = const [],
    this.error,
    this.history = const [],
  });

  final MicPermission permission;
  final MicStatus status;
  final String partial;
  final bool? noiseSuppressorAvailable;
  final List<String> unknownWords;
  final String? error;

  /// Neueste zuerst.
  final List<SpeechResult> history;

  SpeechResult? get latest => history.firstOrNull;

  SpeechState copyWith({
    MicPermission? permission,
    MicStatus? status,
    String? partial,
    bool? noiseSuppressorAvailable,
    List<String>? unknownWords,
    String? Function()? error,
    List<SpeechResult>? history,
  }) => SpeechState(
    permission: permission ?? this.permission,
    status: status ?? this.status,
    partial: partial ?? this.partial,
    noiseSuppressorAvailable: noiseSuppressorAvailable ?? this.noiseSuppressorAvailable,
    unknownWords: unknownWords ?? this.unknownWords,
    error: error == null ? this.error : error(),
    history: history ?? this.history,
  );
}

final speechProvider = NotifierProvider<SpeechNotifier, SpeechState>(SpeechNotifier.new);

/// Hält das Mikrofon offen, solange eine Sprachansicht im Vordergrund ist, und wertet
/// die erkannten Wörter aus.
class SpeechNotifier extends Notifier<SpeechState> {
  static const _historyLength = 30;

  final _gate = GateTimeline();
  final _clock = Stopwatch()..start();
  var _running = false;
  var _requesting = false;
  var _nextId = 0;

  @override
  SpeechState build() {
    final subscription = ref.read(speechChannelProvider).events.listen(_onEvent);
    ref.onDispose(subscription.cancel);
    ref.listen(appViewProvider, (_, _) => _sync());
    ref.listen(appForegroundProvider, (_, foreground) {
      // Nach einem Besuch in den App-Einstellungen erneut fragen.
      if (foreground && state.permission == MicPermission.denied) {
        state = state.copyWith(permission: MicPermission.unknown);
      }
      _sync();
    });
    ref.listen(speechSettingsProvider.select((s) => s.recognitionKey), (_, _) => _sync(restart: true));
    ref.listen(
      speechOrientationProvider,
      (_, orientation) => _gate.record(_clock.elapsedMilliseconds, open: orientation.gateOpen),
      fireImmediately: true,
    );
    Future.microtask(_sync);
    return const SpeechState();
  }

  bool get _wanted => ref.read(appViewProvider).usesSpeech && ref.read(appForegroundProvider);

  /// Nach einem Fehler oder einer abgelehnten Berechtigung.
  void retry() {
    state = state.copyWith(permission: MicPermission.unknown, error: () => null);
    _sync(restart: true);
  }

  Future<void> _sync({bool restart = false}) async {
    final channel = ref.read(speechChannelProvider);
    if (!_wanted) {
      if (!_running) return;
      _running = false;
      state = state.copyWith(status: MicStatus.off, partial: '');
      await channel.stop();
      return;
    }
    if (state.permission == MicPermission.unknown) {
      if (_requesting) return;
      _requesting = true;
      final granted = await channel.requestMicrophonePermission();
      _requesting = false;
      state = state.copyWith(permission: granted ? MicPermission.granted : MicPermission.denied);
      return _sync(restart: restart);
    }
    if (state.permission == MicPermission.denied || (_running && !restart)) return;
    _running = true;
    await channel.start(ref.read(speechSettingsProvider));
  }

  void _onEvent(SpeechEvent event) {
    switch (event) {
      case SpeechStatus():
        state = state.copyWith(
          status: switch (event.state) {
            'loading' => MicStatus.loading,
            'listening' => MicStatus.listening,
            _ => MicStatus.off,
          },
          noiseSuppressorAvailable: event.noiseSuppressorAvailable,
          error: () => null,
        );
      case SpeechVocabulary():
        state = state.copyWith(unknownWords: event.unknownWords);
      case SpeechPartial():
        state = state.copyWith(partial: event.text);
      case SpeechLevel():
        ref.read(micLevelProvider.notifier).set(event.db);
      case SpeechError():
        _running = false;
        state = state.copyWith(status: MicStatus.off, error: () => event.message);
      case SpeechUtterance():
        _onUtterance(event);
    }
  }

  void _onUtterance(SpeechUtterance utterance) {
    if (!_wanted || utterance.words.isEmpty) return;
    final settings = ref.read(speechSettingsProvider);
    final match = matchCommand(utterance.words, settings);
    var decision = match.decision;
    if (decision == SpeechDecision.accepted &&
        settings.gateMode != GateMode.off &&
        !_gate.allowedAt(_clock.elapsedMilliseconds - match.startAgoMs, graceMs: settings.gateGraceMs)) {
      decision = SpeechDecision.notFacing;
    }
    final now = DateTime.now();
    final result = SpeechResult(
      id: _nextId++,
      text: utterance.text,
      command: match.command,
      minutes: match.minutes,
      confidence: match.confidence,
      levelDb: match.levelDb,
      decision: decision,
      time: now,
      spokenAt: now.subtract(Duration(milliseconds: match.startAgoMs)),
    );
    state = state.copyWith(partial: '', history: [result, ...state.history.take(_historyLength - 1)]);
    // Nur in der Entwickler-Ansicht läuft ein Timer; der Test prüft allein die Erkennung.
    if (result.accepted && ref.read(appViewProvider) == AppView.speechDeveloper) {
      ref.read(kitchenTimerProvider.notifier).apply(result);
    }
  }
}
