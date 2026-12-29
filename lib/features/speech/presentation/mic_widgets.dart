import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../gesture/application/vision_providers.dart';
import '../application/speech_providers.dart';
import '../domain/speech_settings.dart';

/// Mikrofonsymbol mit Pegelbalken; die Marke zeigt den Mindestpegel.
class MicIndicator extends ConsumerWidget {
  const MicIndicator({this.width = 64, super.key});

  final double width;

  static double _fraction(double db) => ((db - SpeechSettings.levelOff) / -SpeechSettings.levelOff).clamp(0.0, 1.0);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(speechProvider.select((s) => s.status));
    final minLevel = ref.watch(speechSettingsProvider.select((s) => s.minLevelDb));
    final level = ref.watch(micLevelProvider);
    final listening = status == MicStatus.listening;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          switch (status) {
            MicStatus.listening => Icons.mic,
            MicStatus.loading => Icons.hourglass_top,
            MicStatus.off => Icons.mic_off,
          },
          size: 32,
          color: listening ? Colors.greenAccent : Colors.grey,
        ),
        const SizedBox(height: 4),
        SizedBox(
          width: width,
          height: 8,
          child: Stack(
            fit: StackFit.expand,
            children: [
              LinearProgressIndicator(
                value: listening ? _fraction(level) : 0,
                color: Colors.greenAccent,
                backgroundColor: Colors.white12,
              ),
              if (minLevel > SpeechSettings.levelOff)
                Positioned(
                  left: width * _fraction(minLevel),
                  top: 0,
                  bottom: 0,
                  width: 2,
                  child: const ColoredBox(color: Colors.amber),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Hinweis, wenn das Mikrofon nicht nutzbar ist, sonst nichts.
class MicProblem extends ConsumerWidget {
  const MicProblem({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final speech = ref.watch(speechProvider);
    final denied = speech.permission == MicPermission.denied;
    final message = denied ? 'Kein Mikrofonzugriff.' : speech.error;
    if (message == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.redAccent, fontSize: 18),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 12,
            children: [
              FilledButton(onPressed: ref.read(speechProvider.notifier).retry, child: const Text('Erneut versuchen')),
              if (denied)
                OutlinedButton(
                  onPressed: ref.read(visionChannelProvider).openAppSettings,
                  child: const Text('App-Einstellungen'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
