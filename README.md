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
- **Spracherkennung:** Integration einer Spracherkennungsbibliothek, beispielsweise Whisper

## Zielplattformen

- **Primäre Plattform:** Tablet mit integrierter Kamera, Mikrofon und Lautsprecher
- **Alternative Plattformen:** Smartphones und Webbrowser mit angepasstem Layout und unterstützter Kamera- beziehungsweise Mikrofon-Hardware
