import 'dart:math' as math;
import 'dart:ui';

import '../../gesture/domain/landmarks.dart';
import 'hand_rig.dart';
import 'vec3.dart';

/// Getrackte Hand, übertragen auf das Handmodell.
class RetargetedHand {
  const RetargetedHand({required this.joints, required this.isRight, required this.pxPerCm, required this.origin});

  /// 21 Gelenke in Modell-Zentimetern im Ansichtsraum (x rechts, y oben, z zur
  /// Kamera), Handgelenk im Ursprung.
  final List<Vec3> joints;

  /// Ob die Hand in der Ansicht wie eine rechte Hand aussieht (bei gespiegelter
  /// Frontkamera ist das die linke Hand).
  final bool isRight;

  /// Bildschirmposition eines Gelenks p: [origin] + Offset(p.x, -p.y) · [pxPerCm].
  final double pxPerCm;
  final Offset origin;
}

/// Überträgt getrackte Landmarks auf das Handmodell, ohne dessen Proportionen zu
/// verändern: Die Mittelhand bleibt starr und wird nur ausgerichtet, von den
/// Fingern wird je Knochen nur die Richtung übernommen, die Länge kommt aus dem Modell.
abstract final class HandRetarget {
  static const _palm = [0, 5, 9, 13, 17];

  /// 3D-Punkte im Ansichtsraum (x rechts, y oben, z zur Kamera). Bevorzugt die
  /// Weltkoordinaten (cm); sonst Bildpunkte in Pixeln mit MediaPipe-Tiefe.
  static List<Vec3> trackedPoints(HandDetection hand, Size imageSize) {
    final world = hand.worldLandmarks;
    if (world.length == 21) return [for (final l in world) Vec3(l.x * 100, -l.y * 100, -l.z * 100)];
    return [
      for (final l in hand.landmarks) Vec3(l.x * imageSize.width, -l.y * imageSize.height, -l.z * imageSize.width),
    ];
  }

  /// Bildpunkte normiert auf die Bildgröße (0..1).
  static List<Offset> normalizedPoints(HandDetection hand) => [for (final l in hand.landmarks) Offset(l.x, l.y)];

  /// Händigkeit in der Ansicht; Spiegeln (Frontkamera) kehrt sie um.
  static bool isRightInView(HandDetection hand, {required bool mirrored}) => (hand.handedness != 'Left') != mirrored;

  static RetargetedHand retarget(List<Vec3> tracked, List<Offset> screen, {required bool isRight}) {
    final model = joints(tracked, isRight: isRight);

    // Maßstab Bildschirm-Pixel je getrackter Einheit (Kleinste Quadrate über alle Punkte).
    var tc = Offset.zero, pc = Offset.zero;
    for (var i = 0; i < 21; i++) {
      tc += Offset(tracked[i].x, -tracked[i].y);
      pc += screen[i];
    }
    tc /= 21;
    pc /= 21;
    var num = 0.0, den = 0.0;
    for (var i = 0; i < 21; i++) {
      final d = Offset(tracked[i].x, -tracked[i].y) - tc;
      final e = screen[i] - pc;
      num += d.dx * e.dx + d.dy * e.dy;
      den += d.distanceSquared;
    }
    final pxPerUnit = den > 0 ? (num / den).abs() : 0.0;

    // Modell auf die Größe der getrackten Hand bringen (gleichmäßig, Proportionen bleiben).
    final rest = HandRig.restJoints;
    final unitsPerCm = (tracked[9] - tracked[0]).length / (rest[9] - rest[0]).length;
    final pxPerCm = pxPerUnit * unitsPerCm;

    // Mittelhand des Modells auf die getrackte Mittelhand legen.
    var modelPalm = Vec3.zero;
    var screenPalm = Offset.zero;
    for (final j in _palm) {
      modelPalm = modelPalm + model[j];
      screenPalm += screen[j];
    }
    modelPalm = modelPalm * (1 / _palm.length);
    screenPalm /= _palm.length.toDouble();
    final origin = screenPalm - Offset(modelPalm.x, -modelPalm.y) * pxPerCm;

    return RetargetedHand(joints: model, isRight: isRight, pxPerCm: pxPerCm, origin: origin);
  }

  /// Modellgelenke (cm) in der Ausrichtung der getrackten Hand [tracked].
  static List<Vec3> joints(List<Vec3> tracked, {required bool isRight}) {
    final rest = [for (final p in HandRig.restJoints) isRight ? p : Vec3(-p.x, p.y, p.z)];
    final handedness = isRight ? 1.0 : -1.0;
    final model = _Frame(rest, handedness);
    final target = _Frame(tracked, handedness);
    Vec3 rotate(Vec3 v) =>
        target.side * v.dot(model.side) + target.up * v.dot(model.up) + target.normal * v.dot(model.normal);

    final out = List<Vec3>.filled(21, Vec3.zero);
    for (final j in [1, 5, 9, 13, 17]) {
      out[j] = rotate(rest[j] - rest[0]);
    }
    for (final chain in HandRig.chains) {
      for (var s = 0; s < 3; s++) {
        final a = chain[s], b = chain[s + 1];
        final bone = rest[b] - rest[a];
        var dir = (tracked[b] - tracked[a]).normalized;
        if (dir.length == 0) dir = rotate(bone).normalized;
        out[b] = out[a] + dir * bone.length;
      }
    }
    return out;
  }
}

/// Orthonormales Mittelhand-System; [normal] zeigt aus der Handfläche heraus.
class _Frame {
  factory _Frame(List<Vec3> p, double handedness) {
    final up = (p[9] - p[0]).normalized;
    final side = (p[5] - p[17]).orthogonalTo(up).normalized;
    return _Frame._(up, side, side.cross(up) * handedness);
  }

  const _Frame._(this.up, this.side, this.normal);

  final Vec3 up;
  final Vec3 side;
  final Vec3 normal;
}

/// One-Euro-Filter (Casiez et al., 2012) für einen Wert: glättet stark, solange er
/// sich langsam ändert (Zittern), und folgt schnellen Bewegungen fast ohne Verzögerung.
class OneEuroFilter {
  OneEuroFilter({required this.minCutoff, required this.beta, this.derivativeCutoff = 1});

  /// Grenzfrequenz in Hz bei Stillstand; kleiner = ruhiger, aber träger.
  final double minCutoff;

  /// Wie stark die Grenzfrequenz mit der Geschwindigkeit steigt; größer = weniger Verzögerung.
  final double beta;
  final double derivativeCutoff;

  double? _value;
  double? _time;
  double _speed = 0;

  static double _alpha(double cutoff, double dt) => 1 / (1 + 1 / (2 * math.pi * cutoff * dt));

  double filter(double value, double timeSec) {
    final previous = _value, t = _time;
    if (previous == null || t == null) {
      _value = value;
      _time = timeSec;
      return value;
    }
    final dt = timeSec - t;
    if (dt <= 0) return previous;
    _speed += _alpha(derivativeCutoff, dt) * ((value - previous) / dt - _speed);
    final result = previous + _alpha(minCutoff + beta * _speed.abs(), dt) * (value - previous);
    _value = result;
    _time = timeSec;
    return result;
  }
}

/// Glättet die Landmarks je Hand mit [OneEuroFilter]n gegen Zittern.
class HandSmoother {
  HandSmoother({this.resetAfterMs = 300});

  /// Nach so langer Pause wird ohne Glättung neu begonnen.
  final int resetAfterMs;

  final _state = <String, _SmoothedHandState>{};

  (List<Vec3>, List<Offset>) smooth(String id, int timestampMs, List<Vec3> tracked, List<Offset> image) {
    var state = _state[id];
    if (state == null || timestampMs - state.lastMs > resetAfterMs || timestampMs < state.lastMs) {
      state = _state[id] = _SmoothedHandState(tracked.length, image.length);
    }
    state.lastMs = timestampMs;
    final t = timestampMs / 1000;
    final f3 = state.tracked, f2 = state.image;
    return (
      [
        for (final (i, p) in tracked.indexed)
          Vec3(f3[i * 3].filter(p.x, t), f3[i * 3 + 1].filter(p.y, t), f3[i * 3 + 2].filter(p.z, t)),
      ],
      [for (final (i, p) in image.indexed) Offset(f2[i * 2].filter(p.dx, t), f2[i * 2 + 1].filter(p.dy, t))],
    );
  }

  /// Vergisst Hände, die nicht mehr in [ids] vorkommen.
  void retain(Iterable<String> ids) {
    final keep = ids.toSet();
    _state.removeWhere((id, _) => !keep.contains(id));
  }
}

class _SmoothedHandState {
  _SmoothedHandState(int trackedCount, int imageCount)
    // 3D-Punkte in cm: Zittern ~0,3 cm/Bild, Fingerbewegungen bis ~100 cm/s.
    : tracked = [for (var i = 0; i < trackedCount * 3; i++) OneEuroFilter(minCutoff: 1, beta: 0.3)],
      // Bildpunkte normiert (0..1): schnelle Wischbewegungen bis ~3 Bildbreiten/s.
      image = [for (var i = 0; i < imageCount * 2; i++) OneEuroFilter(minCutoff: 1, beta: 30)];

  final List<OneEuroFilter> tracked;
  final List<OneEuroFilter> image;
  int lastMs = 0;
}
