# No Touch Cooking

Eine Kochbuch-Anwendung, die das Kochen durch vollständig berührungslose Bedienung vereinfacht. Mithilfe von Gesten- und Sprachsteuerung können Rezeptschritte navigiert werden, ohne das Tablet oder Smartphone mit nassen oder schmutzigen Händen zu berühren.

## Projektidee

Beim Kochen möchten Nutzerinnen und Nutzer ihren Rezepten folgen, ohne den Kochprozess zu unterbrechen oder das Display zu verschmutzen. Die Anwendung zeigt deshalb jeweils den aktuellen Schritt klar und gut lesbar an und ermöglicht die Navigation zwischen den Schritten intuitiv per Handgesten oder Sprache.

Ziel ist eine reduzierte Benutzeroberfläche, die beim Kochen nicht ablenkt und sowohl auf Tablets als auch auf anderen unterstützten Plattformen zuverlässig bedient werden kann.

## Ziele

- Verschmutzung des Displays durch nasse oder schmutzige Hände vermeiden
- Den Kochprozess durch übersichtliche Darstellung der aktuellen Rezeptschritte erleichtern
- Eine extrem einfache, intuitive Steuerung bereitstellen
- Gerätesichere Navigation per Gesten und Sprache ermöglichen
- Alltägliche Kochbewegungen möglichst nicht fälschlicherweise als Befehle erkennen

## Geplante Funktionen

- Darstellung eines Rezeptschritts auf einen Blick
- Navigation zum nächsten oder vorherigen Rezeptschritt
- Gestensteuerung ohne direkte Berührung des Displays
- Sprachsteuerung zum Navigieren durch das Rezept
- Reduzierte und gut lesbare Benutzeroberfläche
- Unterstützung mehrerer Eingabemethoden je nach Situation und Nutzerpräferenz

## Bedienkonzept

Die Anwendung kombiniert Handgesten mit Sprachbefehlen. Durch eine Kontextprüfung soll sichergestellt werden, dass normale Kochbewegungen wie Umrühren oder Hinweise nicht versehentlich als Steuerungsbefehle interpretiert werden. Dafür werden unter anderem Körper- beziehungsweise Schulterausrichtung und Blickrichtung zum Gerät berücksichtigt.

Konkrete Gesten und Sprachbefehle sollen in einer Nutzerstudie so gestaltet und ausgewählt werden, dass sie intuitiv, ergonomisch und leicht merkbar sind.

## Technische Umsetzung

- **Framework:** Flutter für eine gemeinsame Codebasis
- **Gestenerkennung:** Google MediaPipe Vision
- **Kontextprüfung:** Erkennung von Körperausrichtung, Blickrichtung und Gerätebezug zum Schutz vor unbeabsichtigten Befehlen
- **Spracherkennung:** Vosk, offline auf dem Gerät mit fester Wortliste (siehe Prototyp 3)

## Zielplattformen

- **Primäre Plattform:** Tablet mit integrierter Kamera, Mikrofon und Lautsprecher
- **Alternative Plattformen:** Smartphones und Webbrowser mit angepasstem Layout und unterstützter Kamera- beziehungsweise Mikrofon-Hardware

## Prototyp 2: Gestenerkennung (Android)

Erkennt Gesten vor der Frontkamera und zeigt sie groß in der Bildmitte sowie in einem Verlauf an. Kamera und Erkennung laufen nativ (CameraX + MediaPipe Tasks in Kotlin, `android/app/src/main/kotlin/.../vision`), Flutter erhält nur die Ergebnisse, wertet die Gesten aus und zeichnet das Overlay (`lib/features/gesture`). Ersetzt Prototyp 1 (reine Landmark-Anzeige).

- Start: `flutter run` mit angeschlossenem Android-Gerät (Android 7+). Die Modelle (`*.task`) werden beim ersten Build automatisch nach `android/app/src/main/assets/models/` heruntergeladen.
- Gesten: Wischen links/rechts/hoch/runter (nur mit mindestens 3 ausgestreckten Fingern, keine Faust), Zeigefinger-Wischen links/rechts (nur Zeigefinger erhoben, kleine Bewegungen der Fingerspitze reichen, kürzere Sperre der Gegenrichtung für schnelles Hin- und Herwischen), Daumen hoch (kurz halten), Hand schließen (offene Hand mit 4 ausgestreckten Fingern und Handfläche gerade zur Kamera, max. 25° Abweichung, für mindestens 2 Bilder → Faust innerhalb 1 s). Nach jeder erkannten Geste folgt eine Pause von mindestens 300 ms (einstellbar).
- Wischen: Mindestweg, Mindesttempo, Sperre der Gegenrichtung gegen Rückholbewegungen und optional eine Regel für die Handfläche (zur Kamera / in Bewegungsrichtung).
- Ausrichtung: Gesichts- und Schulterwinkel zur Kamera als Ampel mit einstellbarem Grenzwinkel. Die Kontextprüfung (Gate) verwirft Gesten, wenn die Person nicht zum Tablet gerichtet ist; eine einstellbare Nachlaufzeit (Standard 1 s) lässt Gesten trotzdem zu, wenn die Ausrichtung kurz davor noch gepasst hat (z. B. wenn die Hand beim Wischen hoch/runter das Gesicht verdeckt). Verworfene Gesten erscheinen grau im Verlauf.
- Einstellungen (Knopf oben rechts): Leistungsmodus, Quelle der Gesichtsausrichtung (grob aus Pose oder genau mit Face Landmarker), Analyse-Auflösung, Pose-Modell, CPU/GPU, Gate-Modus, Gesten-Parameter, Kamera, Overlay, Erkennungsschwellen.

### Test-Ansicht für Nutzertests

Seite „Gestentest“ im Menü oben rechts. Schwarzer Hintergrund ohne Kamerabild; die erkannte Hand erscheint als warmweißes Skelett mit Glow, oben links zeigt ein zweigeteiltes Symbol die Ausrichtung (Kopf = Gesicht, Oberkörper = Schultern; grün/gelb/rot/grau).

- **Testablauf:** 8 Gesten (Wischen links/rechts/hoch/runter mit offener Hand, Zeigefinger links/rechts, Daumen hoch, Hand schließen) je 4× in zufälliger Reihenfolge, dieselbe Geste höchstens 2× hintereinander. Die Anweisung steht oben; die erkannte Geste erscheint grün (richtig, weiter nach 0,8 s), rot (falsch, Aufgabe bleibt) oder grau (von der Kontextprüfung verworfen). Der Versuchsleiter kann Aufgaben überspringen.
- **Ergebnis:** Zusammenfassung pro Geste (richtig, übersprungen, Fehlversuche, verworfen, mittlere Reaktionszeit) und CSV-Export über das Android-Teilen-Menü (Semikolon-getrennt, eine Zeile pro Aufgabe).
- **Freier Modus:** Danach (oder direkt vom Start) werden alle erkannten Gesten ausführlich angezeigt, z. B. „Zeigefinger links · rechte Hand“.
- **Hand-Darstellung:** vorerst nur das erkannte Handskelett (Gitterlinien und Gelenkpunkte) in Warmweiß mit Glow.

### Leistung auf schwachen Geräten

| Modus | Modelle | Galaxy Tab S6 Lite, GPU, 480p | 240p |
|---|---|---|---|
| Eco | nur Pose (Wischen über die Handgelenke, keine Handposen) | 13,6 FPS | 19 FPS |
| Ausgewogen | Hand auf jedem Bild, Pose parallel auf jedem 2. Bild | Hand 12,6 / Pose 6,2 FPS | Hand 13,1 / Pose 6,5 FPS |
| Präzise | Hand und Pose auf jedem Bild | je ~10 FPS | je ~10 FPS |

Was die Bildrate bestimmt:
- **GPU** war auf dem Testgerät in allen Modi schneller als CPU.
- **Analyse-Auflösung**: Die Vorschau bleibt scharf, nur das Analysebild wird verkleinert. 240p ist schneller, erkennt Hände aus größerer Entfernung aber schlechter.
- **Weniger Modelle**: Gesichts- und Schulterausrichtung ändern sich langsam, daher läuft die Pose im Modus „Ausgewogen“ nur auf jedem 2. Bild. Der Face Landmarker ist ein zusätzliches Modell und kostet Bildrate.
- **Keine Warteschlange**: Ein neues Bild geht erst an MediaPipe, wenn das vorige fertig ist; Bildpuffer werden wiederverwendet und das Bild wird nicht gespiegelt (nur die Koordinaten).
- **Licht**: Bei wenig Licht liefert die Kamera selbst weniger Bilder (Anzeige „Kamera … FPS“).

## Prototyp 3: Sprachsteuerung (Android)

Startseite der App. Erkennt kurze deutsche Befehle offline mit [Vosk](https://alphacephei.com/vosk/) und zählt sie nur, wenn die Person zum Tablet gerichtet ist. Es gibt kein Aktivierungswort. Aufnahme und Erkennung laufen nativ (`android/app/src/main/kotlin/.../voice`), Befehlslogik und Oberfläche in `lib/features/speech` und `lib/features/speech_test`. Ton wird nicht gespeichert.

- Start: `flutter run`. Das Sprachmodell (`vosk-model-small-de-0.15`) wird beim ersten Build nach `android/app/src/main/assets/vosk/` heruntergeladen. Die App fragt nach Kamera und Mikrofon; der erste Start dauert einige Sekunden, weil das Modell entpackt wird.
- **Seiten** (Menü oben rechts): Sprachtest, Gestentest, Entwickler Gesten, Entwickler Sprache, Handmodell-Vorschau. Ein laufender Test wird erst nach Rückfrage verlassen. Auf den Sprachseiten läuft nur das Pose-Modell, das Mikrofon nur dort.
- **Befehle:** weiter, zurück, nochmal, zutaten, timer start, timer stopp („starten“/„stoppen“ gelten auch) und ein eigener Timer mit Dauer („fünf minuten timer“ oder „timer fünf minuten“, 1 bis 60 Minuten). Ein Befehl löst nach der Sprechpause aus und nur, wenn er allein gesprochen wird.
- **Timer:** In der Entwickler-Ansicht Sprache läuft ein sichtbarer Countdown: Die Dauer stellt ihn, „timer stopp“ hält ihn an, „timer start“ setzt ihn fort. Kein Ton beim Ablaufen. Im Test wird nur die Erkennung geprüft.
- **Gate:** Standard „Gesicht“. Ein Befehl zählt nur, wenn man beim Sprechbeginn zum Tablet gerichtet ist, ohne Nachlaufzeit (in der Entwickleransicht einstellbar, Standard 0 s).
- **Testablauf:** Angaben zu Dunstabzug und Abstand, dann jeder der 7 Befehle 4× in zufälliger Reihenfolge (28 Aufgaben), höchstens 2× derselbe hintereinander. Jeder eigene Timer hat eine andere Dauer. „Nicht erkannt“ zählt einen Versuch, bei dem gar nichts ankam; „Überspringen“ geht zur nächsten Aufgabe. CSV mit einer Zeile pro Aufgabe im Download-Ordner.
- **Freier Modus:** protokolliert alles Gehörte samt Entscheidung, um Fehlauslösungen beim Reden zu messen; eigener CSV-Export.
- **Entwickler Sprache:** zeigt live Pegel, Ausrichtung und was Vosk versteht. Einstellbar sind Konfidenz, Sprechpause, Mindestpegel, Rauschunterdrückung (falls das Gerät sie bietet), „Befehl im Satz zählt“, Ablenkwörter, Befehlswörter und Gate. Alles gilt auch im Test, wird gespeichert und steht in der CSV.

**Fremde Wörter:** Mit nur wenigen Wörtern in der Grammatik ordnet Vosk fremde Wörter oft mit voller Konfidenz einem Befehl zu (bei Tests mit synthetischer Stimme z. B. „Wasser“ → „weiter“, „ja“ → „timer“). Die Konfidenzschwelle hilft dagegen kaum. Der Schalter „Ablenkwörter“ (Standard aus) nimmt häufige Wörter mit in die Grammatik, die viele dieser Fälle abfangen.
