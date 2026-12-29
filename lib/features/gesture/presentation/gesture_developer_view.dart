import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/app_menu.dart';
import '../application/vision_providers.dart';
import '../domain/vision_config.dart';
import 'gesture_widgets.dart';
import 'info_panels.dart';
import 'landmark_overlay_painter.dart';

/// Entwickler-Ansicht der Gestenerkennung (Wischen, Daumen hoch, Hand schließen) mit
/// Anzeige der Gesichts- und Schulterausrichtung. Liegt über der Kameravorschau.
class GestureDeveloperView extends ConsumerWidget {
  const GestureDeveloperView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cameras = ref.watch(availableCamerasProvider).value ?? const <LensFacing>[];

    return Stack(
      fit: StackFit.expand,
      children: [
        const IgnorePointer(child: _Overlay()),
        const IgnorePointer(child: Center(child: GestureBanner())),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Stack(
              children: [
                const Align(
                  alignment: Alignment.topLeft,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [VisionStatsPanel(), SizedBox(height: 8), OrientationPanel()],
                  ),
                ),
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
                      const SizedBox(height: 8),
                      const GestureHistoryPanel(),
                    ],
                  ),
                ),
                if (cameras.length > 1)
                  Align(
                    alignment: Alignment.bottomCenter,
                    child: FloatingActionButton(
                      tooltip: 'Kamera wechseln',
                      onPressed: () => ref
                          .read(visionConfigProvider.notifier)
                          .change(
                            (c) => c.copyWith(
                              lensFacing: c.lensFacing == LensFacing.front ? LensFacing.back : LensFacing.front,
                            ),
                          ),
                      child: const Icon(Icons.cameraswitch),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _Overlay extends ConsumerWidget {
  const _Overlay();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final results = ref.watch(visionResultsProvider);
    final settings = ref.watch(overlaySettingsProvider);
    return CustomPaint(
      painter: LandmarkOverlayPainter(hand: results.hand, pose: results.pose, face: results.face, settings: settings),
    );
  }
}
