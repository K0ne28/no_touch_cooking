import 'gesture_event.dart';

class HandPoseSettings {
  const HandPoseSettings({
    this.minScore = 0.5,
    this.holdMs = 200,
    this.openFrames = 2,
    this.maxPalmAngleDeg = 25,
    this.closeWindowMs = 1000,
    this.cooldownMs = 1000,
  });

  /// Mindest-Konfidenz des Gesture Recognizers.
  final double minScore;

  /// So lange muss "Daumen hoch" gehalten werden (mindestens 2 Bilder).
  final int holdMs;

  /// So viele Bilder in Folge muss die offene Handfläche zu sehen sein, bevor
  /// "Hand schließen" möglich ist.
  final int openFrames;

  /// Maximale Abweichung der Handfläche von der Kamerarichtung, damit sie als
  /// "gerade zur Kamera" gilt.
  final double maxPalmAngleDeg;

  /// Die Faust muss innerhalb dieser Zeit nach der offenen Handfläche folgen.
  final int closeWindowMs;

  final int cooldownMs;

  HandPoseSettings copyWith({double? minScore, double? maxPalmAngleDeg}) => HandPoseSettings(
    minScore: minScore ?? this.minScore,
    holdMs: holdMs,
    openFrames: openFrames,
    maxPalmAngleDeg: maxPalmAngleDeg ?? this.maxPalmAngleDeg,
    closeWindowMs: closeWindowMs,
    cooldownMs: cooldownMs,
  );
}

/// Eine Hand in einem Bild: Ausgabe des Gesture Recognizers plus Handgeometrie.
typedef RecognizedPose = ({
  String gesture,
  double score,

  /// Winkel der Handfläche zur Kamera in Grad (0° = gerade zur Kamera, null = unbekannt).
  double? palmAngleDeg,

  /// Ausgestreckte Finger ohne Daumen (0..4).
  int extendedFingers,
});

abstract final class CannedGesture {
  static const thumbUp = 'Thumb_Up';
  static const closedFist = 'Closed_Fist';
  static const openPalm = 'Open_Palm';
}

class _HandState {
  int? thumbSince;
  int thumbFrames = 0;
  bool thumbLatched = false;
  int openFrames = 0;

  /// Zeitpunkt, zu dem zuletzt eine stabile offene Handfläche gesehen wurde.
  int? lastOpenPalm;
}

/// Erkennt "Daumen hoch" (gehalten) und "Hand schließen" (offene Handfläche → Faust).
///
/// Eine Faust zählt nur, wenn direkt davor die offene Handfläche zur Kamera zu sehen
/// war. Eine einfach gehaltene Faust, z. B. beim Umrühren, löst nichts aus.
class HandPoseDetector {
  HandPoseDetector([this.settings = const HandPoseSettings()]);

  HandPoseSettings settings;

  final _states = <String, _HandState>{};
  int _cooldownUntil = -1;

  /// [hands] enthält die Hände eines Bildes, Schlüssel ist eine stabile Hand-ID.
  ({GestureType type, String handId})? update(int timestampMs, Map<String, RecognizedPose> hands) {
    _states.removeWhere((id, _) => !hands.containsKey(id));

    ({GestureType type, String handId})? match;
    for (final MapEntry(key: id, value: pose) in hands.entries) {
      final state = _states.putIfAbsent(id, _HandState.new);
      final confident = pose.score >= settings.minScore;
      final gesture = confident ? pose.gesture : '';

      // Offene Handfläche: alle 4 Finger gestreckt und Handfläche gerade zur Kamera.
      final palmAngle = pose.palmAngleDeg;
      final openPalm = pose.extendedFingers == 4 && palmAngle != null && palmAngle <= settings.maxPalmAngleDeg;
      state.openFrames = openPalm ? state.openFrames + 1 : 0;
      if (state.openFrames >= settings.openFrames) state.lastOpenPalm = timestampMs;

      if (gesture == CannedGesture.thumbUp) {
        state.thumbSince ??= timestampMs;
        state.thumbFrames++;
      } else {
        state
          ..thumbSince = null
          ..thumbFrames = 0
          ..thumbLatched = false;
      }

      if (match != null || timestampMs < _cooldownUntil) continue;

      final thumbSince = state.thumbSince;
      if (!state.thumbLatched &&
          thumbSince != null &&
          state.thumbFrames >= 2 &&
          timestampMs - thumbSince >= settings.holdMs) {
        state.thumbLatched = true;
        match = (type: GestureType.thumbsUp, handId: id);
        continue;
      }

      final fist =
          gesture == CannedGesture.closedFist || (pose.extendedFingers == 0 && gesture != CannedGesture.thumbUp);
      final lastOpen = state.lastOpenPalm;
      if (fist && lastOpen != null && timestampMs - lastOpen <= settings.closeWindowMs) {
        state.lastOpenPalm = null;
        match = (type: GestureType.closeHand, handId: id);
      }
    }

    if (match != null) _cooldownUntil = timestampMs + settings.cooldownMs;
    return match;
  }

  /// Vergisst gesehene offene Handflächen, z. B. nach einer Wischgeste, damit
  /// Wischen und anschließendes Faustmachen kein "Hand schließen" auslöst.
  void forgetOpenPalms() {
    for (final state in _states.values) {
      state
        ..lastOpenPalm = null
        ..openFrames = 0;
    }
  }

  void reset() {
    _states.clear();
    _cooldownUntil = -1;
  }
}
