import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/app_view.dart';
import '../data/vision_channel.dart';
import '../domain/fps_counter.dart';
import '../domain/landmarks.dart';
import '../domain/vision_config.dart';

final visionChannelProvider = Provider<VisionChannel>((ref) => VisionChannel());

final availableCamerasProvider = FutureProvider<List<LensFacing>>(
  (ref) => ref.watch(visionChannelProvider).availableCameras(),
);

final visionConfigProvider = NotifierProvider<VisionConfigNotifier, VisionConfig>(VisionConfigNotifier.new);

final overlaySettingsProvider = NotifierProvider<OverlaySettingsNotifier, OverlaySettings>(OverlaySettingsNotifier.new);

final visionResultsProvider = NotifierProvider<VisionResultsNotifier, VisionResultsState>(VisionResultsNotifier.new);

class VisionConfigNotifier extends Notifier<VisionConfig> {
  @override
  VisionConfig build() => const VisionConfig();

  /// Mit [sync] = false wird nur der lokale Zustand geändert, z. B. während ein
  /// Slider gezogen wird. [push] überträgt den Zustand dann später.
  void change(VisionConfig Function(VisionConfig config) update, {bool sync = true}) {
    state = update(state);
    if (sync) unawaited(push());
  }

  /// Auf den Sprachseiten läuft nur das Pose-Modell, die gewählten Einstellungen
  /// der Gestenerkennung bleiben erhalten.
  Future<void> push() => ref
      .read(visionChannelProvider)
      .configure(ref.read(appViewProvider).usesSpeech ? state.copyWith(mode: PerformanceMode.eco) : state);
}

class OverlaySettingsNotifier extends Notifier<OverlaySettings> {
  @override
  OverlaySettings build() => const OverlaySettings();

  void change(OverlaySettings Function(OverlaySettings settings) update) {
    state = update(state);
  }
}

class VisionResultsState {
  const VisionResultsState({
    this.hand,
    this.pose,
    this.face,
    this.handFps = 0,
    this.poseFps = 0,
    this.faceFps = 0,
    this.stats,
    this.lastError,
  });

  final HandResult? hand;
  final PoseResult? pose;
  final FaceResult? face;
  final double handFps;
  final double poseFps;
  final double faceFps;
  final VisionStats? stats;
  final VisionError? lastError;

  VisionResultsState copyWith({
    HandResult? Function()? hand,
    PoseResult? Function()? pose,
    FaceResult? Function()? face,
    double? handFps,
    double? poseFps,
    double? faceFps,
    VisionStats? stats,
    VisionError? lastError,
  }) => VisionResultsState(
    hand: hand == null ? this.hand : hand(),
    pose: pose == null ? this.pose : pose(),
    face: face == null ? this.face : face(),
    handFps: handFps ?? this.handFps,
    poseFps: poseFps ?? this.poseFps,
    faceFps: faceFps ?? this.faceFps,
    stats: stats ?? this.stats,
    lastError: lastError ?? this.lastError,
  );
}

class VisionResultsNotifier extends Notifier<VisionResultsState> {
  final _clock = Stopwatch()..start();
  final _handFps = FpsCounter();
  final _poseFps = FpsCounter();
  final _faceFps = FpsCounter();

  @override
  VisionResultsState build() {
    final subscription = ref.read(visionChannelProvider).events.listen(_onEvent);
    ref.onDispose(subscription.cancel);

    // Ergebnisse von Modellen verwerfen, die nach einer Einstellungsänderung nicht mehr laufen.
    ref.listen(visionConfigProvider, (previous, next) {
      final handOff = !next.mode.usesHandModel;
      final faceOff = next.faceSource != FaceSource.faceLandmarker;
      if (handOff) _handFps.reset();
      if (faceOff) _faceFps.reset();
      state = state.copyWith(
        hand: handOff ? () => null : null,
        face: faceOff ? () => null : null,
        handFps: handOff ? 0 : null,
        faceFps: faceOff ? 0 : null,
      );
    });

    return const VisionResultsState();
  }

  void _onEvent(VisionEvent event) {
    final config = ref.read(visionConfigProvider);
    final now = _clock.elapsed;
    state = switch (event) {
      HandResult() when config.mode.usesHandModel => state.copyWith(hand: () => event, handFps: _handFps.tick(now)),
      PoseResult() => state.copyWith(pose: () => event, poseFps: _poseFps.tick(now)),
      FaceResult() when config.faceSource == FaceSource.faceLandmarker => state.copyWith(
        face: () => event,
        faceFps: _faceFps.tick(now),
      ),
      VisionStats() => state.copyWith(stats: event),
      VisionError() => state.copyWith(lastError: event),
      // Nachzügler eines gerade deaktivierten Modells ignorieren.
      _ => state,
    };
  }
}
