# Plan: No Touch Cooking – Struktur, Features, Meilensteine

## Ausgangslage
- Frisches Flutter-Projekt (android/ios/web), nur Hello-World in `lib/main.dart`.
- Einzelentwickler, 3+ Studien-Iterationen, kein Wizard-of-Oz, Studien-Logging gewünscht.
- **Zielplattformen zuerst: Android + iOS** (Flutter). Web wird zurückgestellt.
- Vorgehen: **Prototypen zuerst** in grober Reihenfolge *Gestenerkennung → Spracherkennung → Steuerung/Interaktion → …*, danach Ausbau zur Vollversion.
- Was genau in den Prototypen/Studien getestet wird, wird **später** festgelegt → Prototypen werden flexibel/konfigurierbar gebaut.

## Kernidee der Architektur
Alle Eingabequellen erzeugen abstrakte **`AppCommand`s** (z. B. next, previous, repeat, timerToggle, showIngredients, lock/unlock).

```
Kamera ─► MediaPipe (Hand/Face/Pose, nativ) ─► GestureRecognizer ─┐
Mikrofon ─► Vosk (nativ) ─► CommandMatcher ───────────────────────┼─► ContextGate ─► CommandBus ─► UI / CookingSession
Debug-Eingabe (Buttons/Tastatur) ──────────────────────────────────┘        │
                                                                  StudyLogger (alle Events, auch verworfene)
```
- Erkennung hinter Interfaces (`HandTracker`, `FaceTracker`, `PoseTracker`) → Web kann später als weitere Implementierung ergänzt werden.
- Gesten-/Befehls-Mappings, Schwellwerte und Gate-Modi konfigurierbar, damit offene Studienfragen später ohne Umbau testbar sind.

## Technologie-Entscheidungen
| Bereich | Wahl |
|---|---|
| State | Riverpod |
| Routing | `go_router` |
| Kamera | `camera` (Frame-Stream) + `permission_handler` |
| Gesten | MediaPipe Tasks nativ (Android: Kotlin `tasks-vision`, iOS: Swift `MediaPipeTasksVision`) via Platform Channel / Pigeon. Zu Beginn kurzer Spike: Community-Plugins vs. eigener Channel, Performance prüfen |
| Sprache | Vosk nativ (Android: `vosk-android`, `vosk-model-small-de-0.15`), offline, feste Wortliste, kein Aktivierungswort |
| Vorlesen | `flutter_tts` |
| Datenbank (Vollversion) | Drift |
| Logging-Export | CSV/JSON-Datei + Teilen (`share_plus`) |

## Projektstruktur (feature-first)
```
lib/
  main.dart
  app/                  # App-Widget, Router, Theme
  core/
    commands/           # AppCommand, CommandBus, CommandSource
    context_gate/       # ContextGate + Modi
    logging/            # StudyLogger, Event-Modelle, Export
    platform/           # Berechtigungen, Plattform-Infos
  features/
    gesture/
      domain/           # GestureEvent, Gesten-Mappings
      data/             # Tracker-Interfaces + Platform-Channel-Implementierung
      recognizers/      # Gesten-Erkenner (Kandidaten: Swipe, Handpose, Air-Tap, Dwell, Kopfnicken)
      presentation/     # Kamera-Vorschau + Landmark-Debug-Overlay
    speech/             # SpeechService, CommandMatcher
    recipe/             # Modelle, Mock-/später Drift-Repository, Ansichten
    cooking_session/    # aktueller Schritt, Timer, Lock, TTS
    study/              # Studienmodus, Konfiguration, Export
    settings/           # (Vollversion)
    onboarding/         # (Vollversion) Kalibrierung, Tutorial
android/ ios/           # native MediaPipe-Brücken + Modelle (.task)
test/                   # Unit-Tests für Recognizer, Matcher, Gate, Session
```

## Meilensteine

### M0 – Fundament
Abhängigkeiten, Ordnerstruktur, Riverpod/go_router, Domain-Modelle, Mock-Rezepte, CommandBus, Debug-Eingabe, minimale Schrittansicht, Kamera-/Mikrofon-Berechtigungen (AndroidManifest, iOS Info.plist).

### M1 – Prototyp Gestenerkennung (Android + iOS)
Spike zur MediaPipe-Integration, Kamera → native Landmark-Erkennung → Dart, Debug-Overlay, erste Gesten-Recognizer, konfigurierbare Mappings und Schwellwerte.

### M2 – Prototyp Spracherkennung
Umgesetzt für Android (siehe README, Prototyp 3, und `ideas/sprachsteuerung/plan.md`): Vosk im Dauerhören, Befehlsauswertung, Gate über die Ausrichtung statt Aktivierungswort, Testansicht mit CSV. TTS steht noch aus.

### M3 – Prototyp Steuerung/Interaktion
Kochansicht, Befehle über CommandBus aus Geste + Sprache, Feedback bei erkannten Befehlen, Kontextprüfung (Gesicht/Schulter) als zuschaltbares Gate, Studien-Logging + Export.

### M4 – Weitere Prototypen & Studien-Iterationen (3+)
Inhalte und Studiendesign werden später konkretisiert; Prototypen werden pro Runde angepasst.

### M5 – Vollversion
Drift-Datenbank, Rezeptliste, Zutatenliste, Timer pro Schritt, TTS, Portionen umrechnen, eigene Rezepte anlegen/importieren, Einstellungen, Kalibrierung + Gesten-Tutorial, Tablet-/Phone-Layouts.

### M6 – Web-Unterstützung (zurückgestellt)
MediaPipe JS-Interop als weitere Tracker-Implementierung, Browser-Spracherkennung.

### M7 – Evaluation & Abschluss
Whisper-Evaluation, finale Studie, Polishing, README aktualisieren.

## Hinweise / Risiken
- Native MediaPipe-Brücke auf zwei Plattformen ist der größte Aufwand → früh einen Spike machen, ggf. erst Android, dann iOS.
- Kamera-Handling möglichst komplett nativ halten, um Frame-Kopien über den Channel zu vermeiden.
- iOS-Builds/Tests erfordern Mac + Xcode.
- Datenschutz in Studien: keine Video-Aufzeichnung, nur abgeleitete Events loggen.
