# Sprachsteuerung (Prototyp)

Datum: 2026-12-23

## Einzeiler (noch zu bestätigen)

Für Menschen beim Kochen: Rezeptschritte mit kurzen Sprachbefehlen steuern, aktiviert durch Gesichts- und
Schulterausrichtung zum Gerät, statt per Aktivierungswort oder Berührung.

## Originalbeschreibung

> neben der gestensteuerung soll auch sprachsteuerung in einem prototyp getestet werden. /roast-me was für eine
> steuerung nutzen wir? welches pakete werden in flutter unterstützt?. ich habe an speach to phrase gedascht oder an
> sowas wie wisper? was wird am besten unterstütrzt sowohl von flutter als auch von android geräten? Die befehle
> sollen möglichst simpel und kurz sein. aktiviert werden soll die spachsteuerung ähnlich wie die gestensteuerung
> über schultern und geischt ausrichtung, nicht durch ein aktivierungswort

## Recherche (Stand 2026-12-23)

- `speech_to_text`: Android-Systemerkennung; laut Paket nicht für Dauerhören, Signalton bei Start/Stopp, kurzes
  Pausen-Timeout. https://pub.dev/packages/speech_to_text
- Vosk: offline, feste Wortliste möglich, kleines deutsches Modell. https://alphacephei.com/vosk/models
  Plugins: https://pub.dev/packages/vosk_flutter_service (jung), https://pub.dev/packages/vosk_flutter (seit 2023 alt)
- `sherpa_onnx`: gepflegt; Keyword-Spotting-Modelle laut Doku nur Chinesisch/Englisch.
  https://pub.dev/packages/sherpa_onnx
- `whisper_ggml`: Whisper on-device, neigt bei Stille/Lärm zu Halluzinationen. https://pub.dev/packages/whisper_ggml
- Speech-to-Phrase: Server-Komponente für Home Assistant, kein Flutter-Paket.
  https://github.com/OHF-Voice/speech-to-phrase
- Vergleichbar: Google "Look and Talk" (Nest Hub Max) ohne Aktivierungswort, kombiniert Blick, Nähe,
  Lippenbewegung, Absichtserkennung u. a. https://research.google/blog/look-and-talk-natural-conversations-with-google-assistant/
