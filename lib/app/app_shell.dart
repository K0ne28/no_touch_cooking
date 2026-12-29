import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/gesture/application/gesture_providers.dart';
import '../features/gesture/application/vision_providers.dart';
import '../features/gesture/data/vision_channel.dart';
import '../features/gesture/presentation/gesture_developer_view.dart';
import '../features/gesture/presentation/vision_settings_panel.dart';
import '../features/gesture_test/presentation/test_view.dart';
import '../features/hand_model/presentation/hand_model_preview_page.dart';
import '../features/speech/application/speech_providers.dart';
import '../features/speech/presentation/speech_developer_view.dart';
import '../features/speech/presentation/speech_settings_panel.dart';
import '../features/speech_test/presentation/speech_test_view.dart';
import 'app_menu.dart';
import 'app_view.dart';

/// Rahmen aller Seiten: Kameraberechtigung, Kameravorschau und die gewählte Seite.
class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key});

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

enum _PermissionState { checking, granted, denied }

class _AppShellState extends ConsumerState<AppShell> {
  var _permission = _PermissionState.checking;
  late final AppLifecycleListener _lifecycle;

  bool get _isSupported => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  void initState() {
    super.initState();
    // "inactive" zählt noch als Vordergrund, z. B. während eines Berechtigungsdialogs.
    _lifecycle = AppLifecycleListener(
      onShow: () => ref.read(appForegroundProvider.notifier).set(true),
      onHide: () => ref.read(appForegroundProvider.notifier).set(false),
    );
    if (_isSupported) _requestPermission();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  // Beim Hot Reload liefe die native Aufnahme sonst mit der alten Wortliste weiter.
  @override
  void reassemble() {
    super.reassemble();
    if (_permission == _PermissionState.granted) ref.read(speechProvider.notifier).retry();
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
    final view = ref.watch(appViewProvider);
    ref.listen(appViewProvider.select((v) => v.usesSpeech), (_, _) {
      if (_permission == _PermissionState.granted) ref.read(visionConfigProvider.notifier).push();
    });

    return Scaffold(
      backgroundColor: Colors.black,
      endDrawer: switch (view) {
        AppView.gestureDeveloper => const VisionSettingsPanel(),
        AppView.speechDeveloper => const SpeechSettingsPanel(),
        _ => null,
      },
      body: switch ((view, _isSupported, _permission)) {
        (AppView.handModel, _, _) => const HandModelPreviewPage(),
        (_, false, _) => const _Message('Dieser Prototyp läuft aktuell nur auf Android.'),
        (_, _, _PermissionState.checking) => const Center(child: CircularProgressIndicator()),
        (_, _, _PermissionState.denied) => _Message(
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
        (_, _, _PermissionState.granted) => _CameraViews(view),
      },
    );
  }
}

class _CameraViews extends ConsumerWidget {
  const _CameraViews(this.view);

  final AppView view;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Hält die Gestenerkennung aktiv, auch wenn gerade kein Widget den Verlauf anzeigt.
    ref.watch(gestureProvider.select((_) => null));

    return Stack(
      fit: StackFit.expand,
      children: [
        // Bleibt beim Seitenwechsel eingebunden, da die Kamera an die Vorschau gekoppelt ist.
        const AndroidView(viewType: VisionChannel.previewViewType, creationParamsCodec: StandardMessageCodec()),
        switch (view) {
          AppView.speechTest => const SpeechTestView(),
          AppView.gestureTest => const TestView(),
          AppView.gestureDeveloper => const GestureDeveloperView(),
          AppView.speechDeveloper => const SpeechDeveloperView(),
          AppView.handModel => const SizedBox.shrink(),
        },
      ],
    );
  }
}

class _Message extends StatelessWidget {
  const _Message(this.text, {this.action});

  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Stack(
      children: [
        const Align(
          alignment: Alignment.topRight,
          child: AppMenu(color: Colors.white),
        ),
        Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(text, style: const TextStyle(color: Colors.white, fontSize: 18)),
              if (action != null) ...[const SizedBox(height: 16), action!],
            ],
          ),
        ),
      ],
    ),
  );
}
