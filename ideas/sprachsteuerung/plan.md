# Plan: Prototyp Sprachsteuerung

## Ziel

Herausfinden, wie zuverlässig und angenehm kurze Sprachbefehle in einer Küche mit Nebengeräuschen funktionieren.
Keine Erfolgsschwelle, keine Entscheidung zwischen Sprache und Gesten.

## Stand

Umgesetzt und im Emulator geprüft. Noch offen: Vosk mit echten Stimmen in einer lauten Küche (M5).

## Festgelegt

- Nur Sprache aktiv, Gesten im Test deaktiviert. Der Prototyp ist die Startseite der App; die anderen Seiten sind
  über das Menü oben rechts erreichbar.
- Kein Aktivierungswort. Befehle zählen nur bei Ausrichtung zum Tablet, Standard nur Gesicht, bewertet beim
  Sprechbeginn und ohne Nachlaufzeit.
- Vosk, offline, mit fester Wortliste, nativ in Kotlin.
- Auslösen nach der Sprechpause; ein Befehl zählt nur allein gesprochen (beides einstellbar).
- Im Zweifel lieber auslösen als nicht.
- Test als Abfrageliste wie im Gestentest, mit "Nicht erkannt" und "Überspringen"; protokolliert wird, was Vosk
  versteht.
- Freier Modus mit Protokoll für Fehlauslösungen.
- Eigene Entwickleransicht; Einstellungen und Befehlswörter gelten auch im Test.
- Kein Vortest, direkt im Prototyp testen.

## Befehle

`weiter`, `zurück`, `nochmal`, `zutaten`, `timer start`, `timer stopp`, `<1 bis 60> minuten timer` (auch
`timer <Dauer>`), dazu `[unk]` für alles andere. Alle Wörter stehen im Modellvokabular. Die Entwickleransicht zeigt
einen Countdown zum gestellten Timer.

## M1 bis M4: umgesetzt

- Erkennung: `android/app/src/main/kotlin/.../voice`, `com.alphacephei:vosk-android:0.3.75`.
- Befehlslogik, Gate, Einstellungen: `lib/features/speech`.
- Testansicht und CSV: `lib/features/speech_test`; `TestRun` und `buildTestSequence` mit dem Gestentest geteilt.
- Test je Befehl 4-mal (28 Aufgaben), höchstens 2-mal derselbe hintereinander; Angaben Dunstabzug und Abstand.

## M5: Testrunde

1. Vorher mit dem Tablet in der Küche im freien Modus ausprobieren, Dunstabzug aus und an.
2. Mehrere Personen in echter Küche, dazu einige Minuten freies Kochen mit Gespräch.
3. Kurzer Fragebogen zum Komfort. Ergebnis fließt in die nächste Runde.

## Befund zu fremden Wörtern

Mit synthetischer Stimme ordnet Vosk fremde Wörter oft mit Konfidenz 1,0 einem Befehl zu ("Wasser" zu "weiter",
"ja" und "Tomate" zu "timer"). Der Schalter "Ablenkwörter" (Standard aus) fängt viele davon ab, ohne dass die
damals sechs Befehle schlechter erkannt wurden. Mit echten Stimmen und Lärm ist das zu prüfen.

## Offen für später

"Timer stoppen" in der fertigen App strenger behandeln; Gesten und Sprache einzeln abschaltbar, mindestens eines an;
Doppelauslösung bei gleichzeitiger Nutzung verhindern.
