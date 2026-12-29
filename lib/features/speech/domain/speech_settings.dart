import '../../gesture/domain/attention_gate.dart';
import 'german_numbers.dart';
import 'speech_command.dart';

/// Häufige Wörter, die fremde Sprache abfangen können, statt sie auf Befehle abzubilden.
const defaultDecoys = [
  'der', 'die', 'das', 'und', 'ist', 'ja', 'nein', 'ich', 'du', 'mal', 'bitte', 'mit', 'den', 'hallo', 'danke', //
];

/// Kleinbuchstaben, nur Buchstaben und einzelne Leerzeichen, wie im Vosk-Vokabular.
String normalizePhrase(String text) => text.toLowerCase().replaceAll(RegExp(r'[^a-zäöüß]+'), ' ').trim();

class SpeechSettings {
  const SpeechSettings({
    this.words = const {},
    this.minConfidence = 0,
    this.pauseMs = 500,
    this.minLevelDb = levelOff,
    this.noiseSuppression = false,
    this.allowInSentence = false,
    this.decoysEnabled = false,
    this.decoys = defaultDecoys,
    this.gateMode = GateMode.face,
    this.faceMaxAngleDeg = 25,
    this.shoulderMaxAngleDeg = 35,
    this.gateGraceMs = 0,
  });

  /// Kein Mindestpegel.
  static const double levelOff = -70;

  /// Nur abweichende Befehlswörter, siehe [word].
  final Map<SpeechCommand, String> words;
  final double minConfidence;

  /// So lange Stille beendet eine Äußerung und löst den Befehl aus.
  final int pauseMs;
  final double minLevelDb;
  final bool noiseSuppression;

  /// Ob ein Befehlswort auch zählt, wenn davor oder danach etwas gesagt wird.
  final bool allowInSentence;
  final bool decoysEnabled;
  final List<String> decoys;
  final GateMode gateMode;
  final double faceMaxAngleDeg;
  final double shoulderMaxAngleDeg;
  final int gateGraceMs;

  String word(SpeechCommand command) => words[command] ?? command.defaultWord;

  /// Alle Wortlaute, die für einen Befehl zählen.
  List<String> forms(SpeechCommand command) {
    final spoken = word(command);
    final alias = command.alias;
    return [spoken, if (alias != null && spoken == command.defaultWord) alias];
  }

  /// Gesprochener Wortlaut eines Befehls.
  String phrase(SpeechIntent intent) => switch (intent.minutes) {
    final minutes? => '${minutesPhrase(minutes)} ${word(intent.command)}',
    null => word(intent.command),
  };

  /// Befehle zur Anzeige, der eigene Timer mit Platzhalter für die Dauer.
  List<String> get commandWords => [
    for (final c in SpeechCommand.values) c == SpeechCommand.timerCustom ? '… minuten ${word(c)}' : word(c),
  ];

  /// Alles, was Vosk verstehen soll, der eigene Timer mit jeder möglichen Dauer.
  List<String> get grammarPhrases => [
    for (final c in SpeechCommand.values)
      if (c != SpeechCommand.timerCustom)
        ...forms(c)
      else
        for (var m = 1; m <= maxTimerMinutes; m++) ...[
          phrase((command: c, minutes: m)),
          '${word(c)} ${minutesPhrase(m)}',
        ],
  ];

  List<String> get activeDecoys => decoysEnabled ? decoys : const [];

  /// Ändert sich nur, wenn die Aufnahme neu gestartet werden muss.
  String get recognitionKey => '${commandWords.join(',')}|${activeDecoys.join(',')}|$pauseMs|$noiseSuppression';

  /// Für die CSV, ohne Semikolons.
  String get summary =>
      'konfidenz=${minConfidence.toStringAsFixed(2)} pause=${pauseMs}ms '
      'pegel=${minLevelDb <= levelOff ? 'aus' : '${minLevelDb.round()}dB'} '
      'rauschunterdrueckung=${noiseSuppression ? 'an' : 'aus'} im_satz=${allowInSentence ? 'an' : 'aus'} '
      'ablenkwoerter=${decoysEnabled ? decoys.join('+') : 'aus'} gate=${gateMode.name} '
      'gesicht=${faceMaxAngleDeg.round()} schultern=${shoulderMaxAngleDeg.round()} nachlauf=${gateGraceMs}ms';

  SpeechSettings copyWith({
    Map<SpeechCommand, String>? words,
    double? minConfidence,
    int? pauseMs,
    double? minLevelDb,
    bool? noiseSuppression,
    bool? allowInSentence,
    bool? decoysEnabled,
    List<String>? decoys,
    GateMode? gateMode,
    double? faceMaxAngleDeg,
    double? shoulderMaxAngleDeg,
    int? gateGraceMs,
  }) => SpeechSettings(
    words: words ?? this.words,
    minConfidence: minConfidence ?? this.minConfidence,
    pauseMs: pauseMs ?? this.pauseMs,
    minLevelDb: minLevelDb ?? this.minLevelDb,
    noiseSuppression: noiseSuppression ?? this.noiseSuppression,
    allowInSentence: allowInSentence ?? this.allowInSentence,
    decoysEnabled: decoysEnabled ?? this.decoysEnabled,
    decoys: decoys ?? this.decoys,
    gateMode: gateMode ?? this.gateMode,
    faceMaxAngleDeg: faceMaxAngleDeg ?? this.faceMaxAngleDeg,
    shoulderMaxAngleDeg: shoulderMaxAngleDeg ?? this.shoulderMaxAngleDeg,
    gateGraceMs: gateGraceMs ?? this.gateGraceMs,
  );

  Map<String, Object> toJson() => {
    'words': {for (final e in words.entries) e.key.name: e.value},
    'minConfidence': minConfidence,
    'pauseMs': pauseMs,
    'minLevelDb': minLevelDb,
    'noiseSuppression': noiseSuppression,
    'allowInSentence': allowInSentence,
    'decoysEnabled': decoysEnabled,
    'decoys': decoys,
    'gateMode': gateMode.name,
    'faceMaxAngleDeg': faceMaxAngleDeg,
    'shoulderMaxAngleDeg': shoulderMaxAngleDeg,
    'graceMs': gateGraceMs,
  };

  /// Fehlende Werte behalten den Standard.
  factory SpeechSettings.fromJson(Map<String, Object?> json) {
    const defaults = SpeechSettings();
    final words = json['words'] as Map<String, Object?>? ?? const {};
    return SpeechSettings(
      words: {
        for (final c in SpeechCommand.values)
          if (words[c.name] case final String word) c: word,
      },
      minConfidence: (json['minConfidence'] as num?)?.toDouble() ?? defaults.minConfidence,
      pauseMs: (json['pauseMs'] as num?)?.toInt() ?? defaults.pauseMs,
      minLevelDb: (json['minLevelDb'] as num?)?.toDouble() ?? defaults.minLevelDb,
      noiseSuppression: json['noiseSuppression'] as bool? ?? defaults.noiseSuppression,
      allowInSentence: json['allowInSentence'] as bool? ?? defaults.allowInSentence,
      decoysEnabled: json['decoysEnabled'] as bool? ?? defaults.decoysEnabled,
      decoys: (json['decoys'] as List<Object?>?)?.cast<String>() ?? defaults.decoys,
      gateMode: GateMode.values.asNameMap()[json['gateMode']] ?? defaults.gateMode,
      faceMaxAngleDeg: (json['faceMaxAngleDeg'] as num?)?.toDouble() ?? defaults.faceMaxAngleDeg,
      shoulderMaxAngleDeg: (json['shoulderMaxAngleDeg'] as num?)?.toDouble() ?? defaults.shoulderMaxAngleDeg,
      // Früher "gateGraceMs" mit Standard 1000 ms; gespeicherte Altwerte zählen nicht.
      gateGraceMs: (json['graceMs'] as num?)?.toInt() ?? defaults.gateGraceMs,
    );
  }
}
