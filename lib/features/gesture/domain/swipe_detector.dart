import 'dart:math' as math;
import 'dart:ui';

import 'gesture_event.dart';
import 'hand_geometry.dart';

/// Zusätzliche Bedingung an die Handausrichtung während einer Wischbewegung.
enum PalmRule {
  off('Aus'),
  facingCamera('Zur Kamera'),
  leading('In Bewegungsrichtung');

  const PalmRule(this.label);

  final String label;
}

class SwipeSettings {
  const SwipeSettings({
    this.minDistance = 0.2,
    this.minSpeed = 0.8,
    this.maxDurationMs = 700,
    this.cooldownMs = 600,
    this.reverseLockMs = 1500,
    this.palmRule = PalmRule.off,
    this.requireOpenHand = true,
    this.pointingEnabled = true,
    this.pointingMinDistance = 0.08,
    this.pointingMinSpeed = 0.4,
    this.pointingReverseLockMs = 700,
    this.axisDominance = 1.5,
    this.maxGapMs = 400,
  });

  /// Mindestweg als Anteil der kurzen Bildkante.
  final double minDistance;

  /// Mindestgeschwindigkeit in kurzen Bildkanten pro Sekunde.
  final double minSpeed;

  /// Der Weg muss innerhalb dieser Zeit zurückgelegt werden.
  final int maxDurationMs;

  /// Sperrzeit nach jeder erkannten Wischgeste.
  final int cooldownMs;

  /// So lange ist nach einer Wischgeste die Gegenrichtung gesperrt (Rückholbewegung).
  final int reverseLockMs;

  final PalmRule palmRule;

  /// Wischen zählt nur mit ausgestreckten Fingern, nicht mit Faust oder eingerollten Fingern.
  final bool requireOpenHand;

  /// Zweiter Wischmodus: mit erhobenem Zeigefinger nur links/rechts, dafür reichen
  /// kleinere und langsamere Bewegungen der Fingerspitze.
  final bool pointingEnabled;
  final double pointingMinDistance;
  final double pointingMinSpeed;

  /// Kürzere Sperre der Gegenrichtung beim Zeigefinger, damit schnelles Hin- und
  /// Herwischen möglich ist.
  final int pointingReverseLockMs;

  /// Hauptachse muss um diesen Faktor länger sein als die Nebenachse.
  final double axisDominance;

  /// Längere Erkennungslücken beginnen eine neue Bewegung.
  final int maxGapMs;

  SwipeSettings copyWith({
    double? minDistance,
    double? minSpeed,
    int? maxDurationMs,
    int? cooldownMs,
    int? reverseLockMs,
    PalmRule? palmRule,
    bool? requireOpenHand,
    bool? pointingEnabled,
    double? pointingMinDistance,
    int? pointingReverseLockMs,
  }) => SwipeSettings(
    minDistance: minDistance ?? this.minDistance,
    minSpeed: minSpeed ?? this.minSpeed,
    maxDurationMs: maxDurationMs ?? this.maxDurationMs,
    cooldownMs: cooldownMs ?? this.cooldownMs,
    reverseLockMs: reverseLockMs ?? this.reverseLockMs,
    palmRule: palmRule ?? this.palmRule,
    requireOpenHand: requireOpenHand ?? this.requireOpenHand,
    pointingEnabled: pointingEnabled ?? this.pointingEnabled,
    pointingMinDistance: pointingMinDistance ?? this.pointingMinDistance,
    pointingMinSpeed: pointingMinSpeed,
    pointingReverseLockMs: pointingReverseLockMs ?? this.pointingReverseLockMs,
    axisDominance: axisDominance,
    maxGapMs: maxGapMs,
  );
}

/// Position eines verfolgten Punktes in Einheiten der kurzen Bildkante, optional mit
/// der Normale der Handfläche (nur mit Hand-Modell verfügbar).
class TrackPoint {
  const TrackPoint(this.position, {this.palmNormal, this.shape});

  final Offset position;
  final Vector3? palmNormal;

  /// Handform, nur mit Hand-Modell bekannt.
  final HandShape? shape;
}

class SwipeMatch {
  const SwipeMatch(this.type, this.trackId);

  final GestureType type;
  final String trackId;
}

/// Erkennt Wischbewegungen aus Punktpositionen über die Zeit.
///
/// Arbeitet mit einem Zeitfenster statt mit Bild-zu-Bild-Differenzen und
/// funktioniert daher auch bei niedriger Bildrate, solange mindestens zwei
/// Samples innerhalb von [SwipeSettings.maxDurationMs] liegen.
class SwipeDetector {
  SwipeDetector([this.settings = const SwipeSettings()]);

  SwipeSettings settings;

  final _tracks = <String, List<(int, TrackPoint)>>{};
  int _cooldownUntil = -1;
  GestureType? _lastType;
  int _lastTimestampMs = -1;

  /// [points] enthält die aktuell sichtbaren Punkte pro Spur (z. B. pro Hand).
  /// [timestampMs] muss monoton steigen.
  SwipeMatch? update(int timestampMs, Map<String, TrackPoint> points) {
    _tracks.removeWhere((id, samples) => !points.containsKey(id) && timestampMs - samples.last.$1 > settings.maxGapMs);

    if (timestampMs < _cooldownUntil) {
      // Während der Sperrzeit keine Historie aufbauen.
      _tracks
        ..clear()
        ..addAll({
          for (final entry in points.entries) entry.key: [(timestampMs, entry.value)],
        });
      return null;
    }

    for (final MapEntry(key: id, value: point) in points.entries) {
      final samples = _tracks.putIfAbsent(id, () => []);
      if (samples.isNotEmpty && timestampMs - samples.last.$1 > settings.maxGapMs) {
        samples.clear();
      }
      samples
        ..add((timestampMs, point))
        ..removeWhere((s) => timestampMs - s.$1 > settings.maxDurationMs);

      for (var i = 0; i < samples.length - 1; i++) {
        final (startMs, start) = samples[i];
        final type = _match(samples.sublist(i), point.position - start.position, timestampMs - startMs, timestampMs);
        if (type != null) {
          _cooldownUntil = timestampMs + settings.cooldownMs;
          _lastType = type;
          _lastTimestampMs = timestampMs;
          _tracks.clear();
          return SwipeMatch(type, id);
        }
      }
    }
    return null;
  }

  void reset() {
    _tracks.clear();
    _cooldownUntil = -1;
    _lastType = null;
    _lastTimestampMs = -1;
  }

  GestureType? _match(List<(int, TrackPoint)> segment, Offset delta, int durationMs, int nowMs) {
    if (durationMs <= 0) return null;
    final pointing = settings.pointingEnabled && segment.every((s) => s.$2.shape == HandShape.pointing);
    final minDistance = pointing ? settings.pointingMinDistance : settings.minDistance;
    final minSpeed = pointing ? settings.pointingMinSpeed : settings.minSpeed;
    if (delta.distance < minDistance) return null;
    if (delta.distance / (durationMs / 1000) < minSpeed) return null;

    final type = _classify(delta);
    if (type == null) return null;
    final reverseLockMs = pointing ? settings.pointingReverseLockMs : settings.reverseLockMs;
    if (_isReverse(type) && nowMs - _lastTimestampMs < reverseLockMs) return null;
    if (pointing) {
      // Mit Zeigefinger nur links/rechts; die Handflächen-Regel gilt hier nicht.
      return switch (type) {
        GestureType.swipeLeft => GestureType.fingerSwipeLeft,
        GestureType.swipeRight => GestureType.fingerSwipeRight,
        _ => null,
      };
    }
    if (!_palmMatches(segment, delta)) return null;
    if (!_handOpen(segment)) return null;
    return type;
  }

  /// Alle Samples mit bekannter Handform müssen eine offene Hand zeigen. Ohne
  /// Handform (Handgelenk aus dem Pose-Modell) entfällt die Prüfung.
  bool _handOpen(List<(int, TrackPoint)> segment) {
    if (!settings.requireOpenHand) return true;
    return segment.every((s) => s.$2.shape == null || s.$2.shape == HandShape.open);
  }

  /// Gegenrichtung zur letzten Wischgeste, unabhängig von Hand oder Zeigefinger.
  bool _isReverse(GestureType type) {
    final last = _lastType?.direction;
    final current = type.direction;
    return last != null && current != null && last == -current;
  }

  /// Prüft die mittlere Handflächen-Normale der Bewegung. Ohne Normalen (z. B.
  /// Handgelenk aus dem Pose-Modell) ist keine Prüfung möglich und die Regel entfällt.
  bool _palmMatches(List<(int, TrackPoint)> segment, Offset delta) {
    if (settings.palmRule == PalmRule.off) return true;
    var x = 0.0, y = 0.0, z = 0.0, count = 0;
    for (final (_, point) in segment) {
      final n = point.palmNormal;
      if (n == null) continue;
      x += n.x;
      y += n.y;
      z += n.z;
      count++;
    }
    if (count == 0) return true;
    final norm = math.sqrt(x * x + y * y + z * z);
    if (norm == 0) return false;
    return switch (settings.palmRule) {
      PalmRule.off => true,
      PalmRule.facingCamera => z / norm <= -0.5,
      // Anteil der Normalen in Bewegungsrichtung (Handfläche schiebt voran).
      PalmRule.leading => (x * delta.dx + y * delta.dy) / (norm * delta.distance) >= 0.35,
    };
  }

  GestureType? _classify(Offset delta) {
    final dx = delta.dx.abs();
    final dy = delta.dy.abs();
    if (dx >= settings.axisDominance * dy) {
      return delta.dx > 0 ? GestureType.swipeRight : GestureType.swipeLeft;
    }
    if (dy >= settings.axisDominance * dx) {
      return delta.dy > 0 ? GestureType.swipeDown : GestureType.swipeUp;
    }
    return null;
  }
}
