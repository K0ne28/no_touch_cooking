import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/app_view.dart';
import '../../gesture_test/presentation/test_view.dart';
import '../../hand_model/presentation/hand_model_preview_page.dart';
import '../application/gesture_providers.dart';
import '../application/vision_providers.dart';
import '../data/vision_channel.dart';
import '../domain/vision_config.dart';
import 'gesture_widgets.dart';
import 'info_panels.dart';
import 'landmark_overlay_painter.dart';
import 'vision_settings_panel.dart';

/// Prototyp: Gestenerkennung (Wischen, Daumen hoch, Hand schließen) mit Anzeige
/// der Gesichts- und Schulterausrichtung.
class GesturePrototypePage extends ConsumerStatefulWidget {
  const GesturePrototypePage({super.key});

  @override
  ConsumerState<GesturePrototypePage> createState() => _GesturePrototypePageState();
}

enum _PermissionState { checking, granted, denied }

class _GesturePrototypePageState extends ConsumerState<GesturePrototypePage> {
  var _permission = _PermissionState.checking;

  bool get _isSupported => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  void initState() {
    super.initState();
    if (_isSupported) _requestPermission();
  }

  Future<void> _requestPermission() async {
    final granted = await ref.read(visionChannelProvider).requestCameraPermission();
    if (granted) {
      await ref.read(visionConfigProvider.notifier).push();
    }
    if (!mounted) return;
    setState(() => _permission = granted ? _PermissionState.granted : _PermissionState.denied);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(visionResultsProvider.select((s) => s.lastError), (_, error) {
      if (error == null) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(error.message)));
    });

    return Scaffold(
      backgroundColor: Colors.black,
      endDrawer: ref.watch(appViewProvider) == AppView.developer ? const VisionSettingsPanel() : null,
      body: switch ((_isSupported, _permission)) {
        (false, _) => const _Message('Dieser Prototyp läuft aktuell nur auf Android.'),
        (_, _PermissionState.checking) => const Center(child: CircularProgressIndicator()),
        (_, _PermissionState.denied) => _Message(
          'Kein Kamerazugriff.',
          action: Wrap(
            spacing: 12,
            children: [
              FilledButton(onPressed: _requestPermission, child: const Text('Erneut anfragen')),
              OutlinedButton(
                onPressed: ref.read(visionChannelProvider).openAppSettings,
                child: const Text('App-Einstellungen'),
              ),
            ],
          ),
        ),
        (_, _PermissionState.granted) => const _CameraView(),
      },
    );
  }
}

class _CameraView extends ConsumerWidget {
  const _CameraView();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cameras = ref.watch(availableCamerasProvider).value ?? const <LensFacing>[];
    final view = ref.watch(appViewProvider);
    // Hält die Gestenerkennung aktiv, auch wenn gerade kein Widget den Verlauf anzeigt.
    ref.watch(gestureProvider.select((_) => null));

    return Stack(
      fit: StackFit.expand,
      children: [
        // Bleibt in beiden Ansichten eingebunden, da die Kamera an die Vorschau gekoppelt ist.
        const AndroidView(viewType: VisionChannel.previewViewType, creationParamsCodec: StandardMessageCodec()),
        if (view == AppView.test)
          const TestView()
        else ...[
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
                            IconButton.filledTonal(
                              tooltip: 'Test-Ansicht',
                              icon: const Icon(Icons.person_outline),
                              onPressed: ref.read(appViewProvider.notifier).toggle,
                            ),
                            const SizedBox(width: 8),
                            IconButton.filledTonal(
                              tooltip: 'Handmodell (Vorschau)',
                              icon: const Icon(Icons.back_hand_outlined),
                              onPressed: () => Navigator.of(
                                context,
                              ).push(MaterialPageRoute<void>(builder: (_) => const HandModelPreviewPage())),
                            ),
                            const SizedBox(width: 8),
                            Builder(
                              builder: (context) => IconButton.filledTonal(
                                tooltip: 'Einstellungen',
                                icon: const Icon(Icons.tune),
                                onPressed: () => Scaffold.of(context).openEndDrawer(),
                              ),
                            ),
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

class _Message extends StatelessWidget {
  const _Message(this.text, {this.action});

  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(text, style: const TextStyle(color: Colors.white, fontSize: 18)),
        if (action != null) ...[const SizedBox(height: 16), action!],
      ],
    ),
  );
}
