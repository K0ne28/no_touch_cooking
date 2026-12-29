/// Befehle der Sprachsteuerung mit dem Wort, das standardmäßig dafür gesprochen wird.
enum SpeechCommand {
  next('weiter', 'Nächster Schritt'),
  back('zurück', 'Schritt zurück'),
  repeat('nochmal', 'Wiederholen'),
  ingredients('zutaten', 'Zutaten zeigen'),
  timerStart('timer start', 'Timer starten', alias: 'timer starten'),
  timerStop('timer stopp', 'Timer stoppen', alias: 'timer stoppen'),

  /// Wort neben einer Dauer, z. B. "fünf minuten timer" oder "timer fünf minuten".
  timerCustom('timer', 'Eigener Timer');

  const SpeechCommand(this.defaultWord, this.label, {this.alias});

  final String defaultWord;
  final String label;

  /// Zweite Form, die zählt, solange das Standardwort nicht geändert wurde.
  final String? alias;
}

/// Was gesagt werden soll bzw. verstanden wurde; [minutes] nur beim eigenen Timer.
typedef SpeechIntent = ({SpeechCommand command, int? minutes});

enum SpeechDecision {
  accepted('angenommen'),
  inSentence('im Satz'),
  lowConfidence('unsicher'),
  tooQuiet('zu leise'),
  notFacing('nicht zum Tablet gerichtet'),
  unknown('kein Befehl');

  const SpeechDecision(this.label);

  final String label;
}

/// Ein von Vosk erkanntes Wort.
class HeardWord {
  const HeardWord({required this.word, this.confidence = 1, this.startAgoMs = 0, this.levelDb = 0});

  final String word;
  final double confidence;

  /// Wie lange vor der Meldung das Wort begonnen hat.
  final int startAgoMs;

  /// Lautester Pegel während des Worts in dBFS.
  final double levelDb;
}

/// Eine ausgewertete Äußerung.
class SpeechResult {
  const SpeechResult({
    required this.id,
    required this.text,
    required this.decision,
    required this.time,
    required this.spokenAt,
    this.command,
    this.minutes,
    this.confidence = 1,
    this.levelDb = 0,
  });

  /// Fortlaufende Nummer, damit die UI neue Ergebnisse erkennt.
  final int id;
  final String text;
  final SpeechCommand? command;
  final int? minutes;
  final double confidence;
  final double levelDb;
  final SpeechDecision decision;

  /// Zeitpunkt der Meldung bzw. Sprechbeginn.
  final DateTime time;
  final DateTime spokenAt;

  bool get accepted => decision == SpeechDecision.accepted;

  SpeechIntent? get intent => switch (command) {
    final command? => (command: command, minutes: minutes),
    null => null,
  };

  String get details => '$text (Konf. ${confidence.toStringAsFixed(2)}, ${levelDb.round()} dB, ${decision.label})';
}
