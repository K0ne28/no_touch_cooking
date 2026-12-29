# Roast: Sprachsteuerung (Prototyp)

Datum: 2026-12-23

## Offene Schwachstellen (schwerste zuerst)

1. **Annahme: Vosk (kleines deutsches Modell) versteht einzelne kurze Wörter bei laufendem Dunstabzug.**
   Ungeprüft. Widerlegt, wenn im Prototyp mit Dunstabzug viele Wörter fehlen oder verwechselt werden.
2. **Annahme: Die feste Wortliste schützt vor fremden Wörtern.** Widerlegt: Mit synthetischer Stimme wurde z. B.
   "Wasser" mit Konfidenz 1,0 zu "weiter". Die Regel "nur allein gesprochen" fängt Sätze oft ab, einzelne Wörter
   nicht. Schalter "Ablenkwörter" mildert das.
3. **Annahme: Falsch auslösen ist bei jedem Befehl besser als nicht auslösen.** Für "Stopp" beim Timer fraglich.
   Im Prototyp folgenlos, in der späteren App nicht.

## Im Prototyp berücksichtigt

- Fehlauslösungen im Gespräch: freier Modus mit vollem Protokoll (muss im Test auch genutzt werden).
- Stumme Fehlschläge: Knopf "Nicht erkannt" für die Versuchsleitung.

## Gehalten

- Im Prototyp ist nur Sprache aktiv. Ergebnisse sind eindeutig der Sprache zuzuordnen, Doppelauslösungen mit Gesten
  gibt es nicht.
- Bei der Abfrageliste ist das Zielwort bekannt, falsch verstandene Wörter sind damit messbar.
- Ein negatives Ergebnis ist akzeptiert und führt zu einer neuen Runde.
- Vosk läuft offline, und das kleine Modell erlaubt eine eingeschränkte Wortliste (im Emulator geprüft).

## Unbeantwortet

- In welcher Situation ist Sprache besser als Gesten?
- Ab wann ist die Erkennung nicht gut genug? (bewusst offen gelassen)
- Wer testet zuerst, auf welchem Gerät, und wo steht das Tablet?

## Riskanteste Annahme

Vosk erkennt die Befehlswörter in der lauten Küche. Entschieden: kein separater Vortest, sondern direkt im Prototyp
prüfen (freier Modus, Dunstabzug aus und an), bevor Testpersonen eingeladen werden.

## Verdikt

**BUILD.** Als Erkundungsprototyp ist der Aufwand begrenzt und auch ein schlechtes Ergebnis nützlich.
