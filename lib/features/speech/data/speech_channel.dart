import 'package:flutter/services.dart';

import '../domain/speech_command.dart';
import '../domain/speech_settings.dart';

sealed class SpeechEvent {
  const SpeechEvent();
}

/// [state] ist "loading", "listening" oder "stopped".
class SpeechStatus extends SpeechEvent {
  const SpeechStatus(this.state, {this.noiseSuppressorAvailable});

  final String state;
  final bool? noiseSuppressorAvailable;
}

/// Befehlswörter, die das Modell nicht kennt.
class SpeechVocabulary extends SpeechEvent {
  const SpeechVocabulary(this.unknownWords);

  final List<String> unknownWords;
}

class SpeechPartial extends SpeechEvent {
  const SpeechPartial(this.text);

  final String text;
}

class SpeechUtterance extends SpeechEvent {
  const SpeechUtterance(this.text, this.words);

  final String text;
  final List<HeardWord> words;
}

class SpeechLevel extends SpeechEvent {
  const SpeechLevel(this.db);

  final double db;
}

class SpeechError extends SpeechEvent {
  const SpeechError(this.message);

  final String message;
}

/// Schnittstelle zur nativen Vosk-Implementierung.
class SpeechChannel {
  static const _methods = MethodChannel('no_touch_cooking/speech');
  static const _events = EventChannel('no_touch_cooking/speech/events');

  late final Stream<SpeechEvent> events = _events.receiveBroadcastStream().map(
    (event) => parseSpeechEvent(event as Map<Object?, Object?>),
  );

  Future<bool> requestMicrophonePermission() async =>
      await _methods.invokeMethod<bool>('requestMicrophonePermission') ?? false;

  /// Startet die Aufnahme bzw. startet sie mit geänderten Einstellungen neu.
  Future<void> start(SpeechSettings settings) => _methods.invokeMethod<void>('start', {
    'words': settings.grammarPhrases,
    'decoys': settings.activeDecoys,
    'pauseMs': settings.pauseMs,
    'noiseSuppression': settings.noiseSuppression,
  });

  Future<void> stop() => _methods.invokeMethod<void>('stop');
}

SpeechEvent parseSpeechEvent(Map<Object?, Object?> map) {
  List<Object?> list(String key) => map[key] as List<Object?>? ?? const [];
  return switch (map['type']) {
    'status' => SpeechStatus(
      map['state']! as String,
      noiseSuppressorAvailable: map['noiseSuppressorAvailable'] as bool?,
    ),
    'vocabulary' => SpeechVocabulary(list('unknownWords').cast<String>()),
    'partial' => SpeechPartial(map['text']! as String),
    'result' => SpeechUtterance(map['text']! as String, [
      for (final word in list('words').cast<Map<Object?, Object?>>())
        HeardWord(
          word: word['word']! as String,
          confidence: (word['confidence']! as num).toDouble(),
          startAgoMs: (word['startAgoMs']! as num).toInt(),
          levelDb: (word['levelDb']! as num).toDouble(),
        ),
    ]),
    'level' => SpeechLevel((map['db']! as num).toDouble()),
    'error' => SpeechError(map['message'] as String? ?? 'Unbekannter Fehler'),
    _ => SpeechError('Unbekannter Ereignistyp: ${map['type']}'),
  };
}
