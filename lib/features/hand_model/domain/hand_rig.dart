import 'dart:ui' show lerpDouble;

import 'vec3.dart';

/// Beugung eines Fingers in Grad. Positive Werte beugen zur Handfläche.
class FingerPose {
  const FingerPose({this.spread = 0, this.mcp = 0, this.pip = 0, this.dip = 0});

  /// Spreizen im Grundgelenk; positiv = Richtung Daumen.
  final double spread;
  final double mcp;
  final double pip;
  final double dip;

  /// Typische Faust-/Krallenbeugung, [amount] 0 = gestreckt, 1 = Faust.
  const FingerPose.curl(double amount, {this.spread = 0})
    : mcp = 88.0 * amount,
      pip = 102.0 * amount,
      dip = 62.0 * amount;

  static FingerPose lerp(FingerPose a, FingerPose b, double t) => FingerPose(
    spread: lerpDouble(a.spread, b.spread, t)!,
    mcp: lerpDouble(a.mcp, b.mcp, t)!,
    pip: lerpDouble(a.pip, b.pip, t)!,
    dip: lerpDouble(a.dip, b.dip, t)!,
  );
}

/// Daumenstellung in Grad.
class ThumbPose {
  const ThumbPose({this.across = 0, this.lift = 0, this.mcp = 0, this.ip = 0});

  /// Sattelgelenk in der Handebene: positiv = über die Handfläche Richtung kleiner
  /// Finger, negativ = abspreizen.
  final double across;

  /// Sattelgelenk aus der Handebene heraus Richtung Handfläche (Opposition).
  final double lift;
  final double mcp;
  final double ip;

  static ThumbPose lerp(ThumbPose a, ThumbPose b, double t) => ThumbPose(
    across: lerpDouble(a.across, b.across, t)!,
    lift: lerpDouble(a.lift, b.lift, t)!,
    mcp: lerpDouble(a.mcp, b.mcp, t)!,
    ip: lerpDouble(a.ip, b.ip, t)!,
  );
}

class HandPose {
  const HandPose({
    this.thumb = const ThumbPose(),
    this.index = const FingerPose(),
    this.middle = const FingerPose(),
    this.ring = const FingerPose(),
    this.pinky = const FingerPose(),
    this.cup = 0,
  });

  final ThumbPose thumb;
  final FingerPose index;
  final FingerPose middle;
  final FingerPose ring;
  final FingerPose pinky;

  /// Wölbung der Mittelhand (0..1): Ring- und kleiner Finger rücken nach vorne,
  /// wie beim Faustschluss.
  final double cup;

  List<FingerPose> get fingers => [index, middle, ring, pinky];

  static HandPose lerp(HandPose a, HandPose b, double t) => HandPose(
    thumb: ThumbPose.lerp(a.thumb, b.thumb, t),
    index: FingerPose.lerp(a.index, b.index, t),
    middle: FingerPose.lerp(a.middle, b.middle, t),
    ring: FingerPose.lerp(a.ring, b.ring, t),
    pinky: FingerPose.lerp(a.pinky, b.pinky, t),
    cup: lerpDouble(a.cup, b.cup, t)!,
  );
}

/// Ausrichtung der ganzen Hand in Grad, angewendet als Ry · Rx · Rz.
class HandOrientation {
  const HandOrientation({this.rx = 0, this.ry = 0, this.rz = 0});

  final double rx;
  final double ry;
  final double rz;

  Mat3 get matrix => Mat3.rotationY(degToRad(ry)) * Mat3.rotationX(degToRad(rx)) * Mat3.rotationZ(degToRad(rz));

  static HandOrientation lerp(HandOrientation a, HandOrientation b, double t) =>
      HandOrientation(rx: lerpDouble(a.rx, b.rx, t)!, ry: lerpDouble(a.ry, b.ry, t)!, rz: lerpDouble(a.rz, b.rz, t)!);
}

/// Kinematisches Handmodell mit denselben 21 Gelenken wie der MediaPipe Hand
/// Landmarker (Indizes siehe `HandLandmarkIndex`).
///
/// Modellraum einer rechten Hand in Zentimetern: Handgelenk im Ursprung, +y zu den
/// Fingerspitzen, +x zum Daumen, +z aus der Handfläche heraus. Die Ruhepose ist die
/// flache Hand mit geschlossenen Fingern und anliegendem Daumen.
abstract final class HandRig {
  static const jointCount = 21;

  /// Gelenkketten: Daumen, Zeige-, Mittel-, Ring-, kleiner Finger.
  static const chains = <List<int>>[
    [1, 2, 3, 4],
    [5, 6, 7, 8],
    [9, 10, 11, 12],
    [13, 14, 15, 16],
    [17, 18, 19, 20],
  ];

  /// Vermessen an der Vorlage "Handfläche nach vorne" (≈ 68 px/cm).
  static const restJoints = <Vec3>[
    Vec3(0, 0, 0), // 0 Handgelenk
    Vec3(2.3, 2.7, 0.7), // 1 Daumen CMC
    Vec3(3.9, 6.1, 1.3), // 2 Daumen MCP
    Vec3(4.3, 8.8, 1.4), // 3 Daumen IP
    Vec3(4.4, 10.6, 1.3), // 4 Daumenspitze
    Vec3(2.5, 9.0, 0), // 5 Zeigefinger MCP
    Vec3(2.45, 13.0, 0), // 6 PIP
    Vec3(2.42, 15.4, 0), // 7 DIP
    Vec3(2.4, 17.0, 0), // 8 Spitze
    Vec3(0.4, 9.4, 0), // 9 Mittelfinger MCP
    Vec3(0.4, 13.8, 0), // 10
    Vec3(0.4, 16.6, 0), // 11
    Vec3(0.4, 18.3, 0), // 12
    Vec3(-1.6, 9.0, 0), // 13 Ringfinger MCP
    Vec3(-1.45, 13.0, 0), // 14
    Vec3(-1.35, 15.5, 0), // 15
    Vec3(-1.3, 17.1, 0), // 16
    Vec3(-3.4, 8.0, 0), // 17 kleiner Finger MCP
    Vec3(-3.15, 11.1, 0), // 18
    Vec3(-3.0, 12.9, 0), // 19
    Vec3(-2.9, 14.3, 0), // 20
  ];

  /// Radius der Hautoberfläche an jedem Gelenk in cm.
  static const jointRadii = <double>[
    2.6, //
    1.5, 1.12, 1.02, 0.86,
    1.0, 0.92, 0.82, 0.72,
    1.02, 0.95, 0.85, 0.74,
    0.95, 0.88, 0.78, 0.68,
    0.82, 0.75, 0.68, 0.6,
  ];

  static const _palmNormal = Vec3(0, 0, 1);

  /// Beugerichtung des Daumens in Ruhe: zur Handfläche und Richtung kleiner Finger.
  static const _thumbBend = Vec3(-0.75, 0, 0.66);

  /// Berechnet die 21 Gelenkpositionen im Modellraum. [mirror] erzeugt eine linke Hand.
  static List<Vec3> solve(HandPose pose, {bool mirror = false}) {
    final joints = List<Vec3>.of(restJoints);

    final cupShift = <int, Vec3>{13: Vec3(0.15, -0.1, 0.6) * pose.cup, 17: Vec3(0.4, -0.25, 1.4) * pose.cup};

    // Daumen.
    final t = pose.thumb;
    _solveChain(joints, chains[0], _thumbBend, (seg) {
      if (seg == 0) {
        return Mat3.rotation(_palmNormal, degToRad(t.across)) *
            Mat3.rotation(_segment(chains[0], 0).cross(_palmNormal), degToRad(t.lift));
      }
      return null;
    }, [0, t.mcp, t.ip]);

    // Finger.
    for (var f = 0; f < 4; f++) {
      final chain = chains[f + 1];
      final fp = pose.fingers[f];
      final shift = cupShift[chain[0]];
      if (shift != null) {
        for (final j in chain) {
          joints[j] = joints[j] + shift;
        }
      }
      _solveChain(joints, chain, _palmNormal, (seg) {
        if (seg == 0) return Mat3.rotation(_palmNormal, degToRad(-fp.spread));
        return null;
      }, [fp.mcp, fp.pip, fp.dip]);
    }

    return mirror ? [for (final j in joints) Vec3(-j.x, j.y, j.z)] : joints;
  }

  static Vec3 _segment(List<int> chain, int seg) => (restJoints[chain[seg + 1]] - restJoints[chain[seg]]).normalized;

  /// Vorwärtskinematik einer Kette aus 3 Segmenten. Achsen sind im Ruheraum
  /// definiert und wandern dadurch mit den übergeordneten Gelenken mit.
  static void _solveChain(
    List<Vec3> joints,
    List<int> chain,
    Vec3 bendDirection,
    Mat3? Function(int segment) extraRotation,
    List<double> flexDeg,
  ) {
    final rest = [for (final j in chain) joints[j]];
    var m = Mat3.identity;
    var p = rest[0];
    for (var s = 0; s < 3; s++) {
      final seg = rest[s + 1] - rest[s];
      final dir = seg.normalized;
      final bend = bendDirection.orthogonalTo(dir).normalized;
      // Positiver Winkel dreht das Segment in Richtung [bend].
      var local = Mat3.rotation(dir.cross(bend), degToRad(flexDeg[s]));
      final extra = extraRotation(s);
      if (extra != null) local = extra * local;
      m = m * local;
      p = p + m.apply(seg);
      joints[chain[s + 1]] = p;
    }
  }
}
