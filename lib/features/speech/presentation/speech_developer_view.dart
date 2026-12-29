import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/app_menu.dart';
import '../../gesture/domain/attention_gate.dart';
import '../../gesture/presentation/info_panels.dart';
import '../../gesture_test/presentation/attention_icon.dart';
import '../application/kitchen_timer_provider.dart';
import '../application/speech_providers.dart';
import 'mic_widgets.dart';

/// Entwickler-Ansicht der Spracherkennung: was Vosk gerade versteht, Pegel,
/// Ausrichtung und Verlauf. Die Regler liegen im Einstellungsfach.
class SpeechDeveloperView extends ConsumerWidget {
  const SpeechDeveloperView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Auf schmalen Bildschirmen passt der Verlauf nicht neben die Live-Anzeige.
    final narrow = MediaQuery.sizeOf(context).width < 600;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Stack(
          children: [
            const Align(alignment: Alignment.topLeft, child: _LivePanel()),
            Align(
              alignment: Alignment.topRight,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Builder(
                        builder: (context) => IconButton.filledTonal(
                          tooltip: 'Einstellungen',
                          icon: const Icon(Icons.tune),
                          onPressed: () => Scaffold.of(context).openEndDrawer(),
                        ),
                      ),
                      const SizedBox(width: 8),
                      const AppMenu(filled: true),
                    ],
                  ),
                  if (!narrow) ...const [SizedBox(height: 8), Flexible(child: _History())],
                ],
              ),
            ),
            if (narrow)
              const Align(
                alignment: Alignment.bottomCenter,
                child: SizedBox(
                  height: 240,
                  child: Align(alignment: Alignment.bottomCenter, child: _History()),
                ),
              ),
            const Align(alignment: Alignment.bottomCenter, child: MicProblem()),
          ],
        ),
      ),
    );
  }
}

class _LivePanel extends ConsumerWidget {
  const _LivePanel();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final speech = ref.watch(speechProvider);
    final orientation = ref.watch(speechOrientationProvider);
    final level = ref.watch(micLevelProvider);
    final head = orientation.head?.deviationDeg;
    final shoulders = orientation.shoulders?.angleDeg;
    String deg(double? value) => value == null ? 'nicht erkannt' : '${value.round()}°';

    return SizedBox(
      width: 260,
      child: InfoBox(
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AttentionIcon(face: orientation.faceAttention, shoulders: orientation.shoulderAttention, size: 40),
                  const SizedBox(width: 16),
                  const MicIndicator(width: 160),
                ],
              ),
              const SizedBox(height: 8),
              Text('Pegel: ${speech.status == MicStatus.listening ? '${level.round()} dB' : '–'}'),
              Text('Gesicht: ${deg(head)} · Schultern: ${deg(shoulders)}'),
              Text(
                orientation.gateMode == GateMode.off
                    ? 'Gate aus: alle Befehle zählen'
                    : 'Gate (${orientation.gateMode.label}): ${orientation.gateOpen ? 'offen' : 'zu'}',
              ),
              if (speech.noiseSuppressorAvailable == false) const Text('Gerät bietet keine Rauschunterdrückung'),
              if (speech.unknownWords.isNotEmpty)
                Text(
                  'Unbekannte Wörter: ${speech.unknownWords.join(', ')}',
                  style: const TextStyle(color: Colors.amber),
                ),
              const SizedBox(height: 8),
              const Text('Vosk versteht gerade:'),
              Text(
                speech.partial.isEmpty ? '…' : speech.partial,
                style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
              ),
              const Divider(),
              const _Timer(),
            ],
          ),
        ),
      ),
    );
  }
}

class _Timer extends ConsumerWidget {
  const _Timer();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final timer = ref.watch(kitchenTimerProvider);
    if (timer == null) return const Text('Kein Timer. Sage z. B. »fünf minuten timer«.');
    String two(int v) => v.toString().padLeft(2, '0');
    final time = '${two(timer.remaining.inMinutes)}:${two(timer.remaining.inSeconds % 60)}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          timer.done
              ? 'Timer abgelaufen'
              : timer.running
              ? 'Timer läuft'
              : 'Timer angehalten',
        ),
        Text(
          time,
          style: TextStyle(
            fontSize: 40,
            fontWeight: FontWeight.bold,
            color: timer.done
                ? Colors.redAccent
                : timer.running
                ? Colors.greenAccent
                : Colors.amber,
          ),
        ),
      ],
    );
  }
}

class _History extends ConsumerWidget {
  const _History();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final history = ref.watch(speechProvider.select((s) => s.history));
    if (history.isEmpty) return const SizedBox.shrink();
    return SizedBox(
      width: 300,
      child: InfoBox(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final result in history)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Text(
                  result.details,
                  style: TextStyle(color: result.accepted ? Colors.greenAccent : Colors.grey),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
