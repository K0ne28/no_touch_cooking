import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/gesture_test/application/test_session_provider.dart';
import '../features/speech_test/application/speech_test_provider.dart';
import 'app_view.dart';

/// Menü oben rechts zur Auswahl der Seite. Ein laufender Test wird nur nach
/// Rückfrage verlassen.
class AppMenu extends ConsumerWidget {
  const AppMenu({this.color, this.filled = false, super.key});

  final Color? color;

  /// Mit Hintergrund, für Seiten mit Kamerabild.
  final bool filled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = ref.watch(appViewProvider);
    return PopupMenuButton<AppView>(
      tooltip: 'Seite wählen',
      icon: const Icon(Icons.menu),
      iconColor: color,
      style: filled ? IconButton.styleFrom(backgroundColor: Theme.of(context).colorScheme.secondaryContainer) : null,
      initialValue: current,
      onSelected: (view) => _select(context, ref, view),
      itemBuilder: (_) => [
        for (final view in AppView.values)
          CheckedPopupMenuItem(value: view, checked: view == current, child: Text(view.label)),
      ],
    );
  }

  Future<void> _select(BuildContext context, WidgetRef ref, AppView view) async {
    final current = ref.read(appViewProvider);
    if (view == current) return;
    final views = ref.read(appViewProvider.notifier);
    final abort = switch (current) {
      AppView.gestureTest when ref.read(testSessionProvider).phase == TestPhase.running =>
        ref.read(testSessionProvider.notifier).backToIntro,
      AppView.speechTest when ref.read(speechTestProvider).phase == SpeechTestPhase.running =>
        ref.read(speechTestProvider.notifier).backToIntro,
      _ => null,
    };
    if (abort != null) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Test abbrechen?'),
          content: const Text('Die bisherigen Ergebnisse dieses Durchlaufs gehen verloren.'),
          actions: [
            TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Weiter testen')),
            FilledButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('Abbrechen')),
          ],
        ),
      );
      if (confirmed != true) return;
      abort();
    }
    views.show(view);
  }
}
