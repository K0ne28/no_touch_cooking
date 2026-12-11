import 'dart:math' as math;
import 'dart:ui';

import 'landmarks.dart';

/// Einheitsvektor in Bildkoordinaten: x nach rechts, y nach unten, z negativ = zur Kamera.
typedef Vector3 = ({double x, double y, double z});

/// Normale der Handfläche (zeigt aus der Handinnenfläche heraus).
///
/// Berechnet aus Handgelenk, Zeigefinger- und Kleinfinger-Grundgelenk. Das
/// Vorzeichen des Kreuzprodukts hängt von linker/rechter Hand und davon ab, ob die
/// Koordinaten gespiegelt sind (Frontkamera); beides wird hier ausgeglichen.
Vector3? palmNormal(HandDetection hand, Size imageSize, {required bool mirrored}) {
  final lm = hand.landmarks;
  if (lm.length < 21 || (hand.handedness != 'Left' && hand.handedness != 'Right')) return null;
  final wrist = lm[HandLandmarkIndex.wrist];
  final index = lm[HandLandmarkIndex.indexMcp];
  final pinky = lm[HandLandmarkIndex.pinkyMcp];

  // z ist bei MediaPipe ungefähr im Maßstab der Bildbreite.
  final ax = (index.x - wrist.x) * imageSize.width;
  final ay = (index.y - wrist.y) * imageSize.height;
  final az = (index.z - wrist.z) * imageSize.width;
  final bx = (pinky.x - wrist.x) * imageSize.width;
  final by = (pinky.y - wrist.y) * imageSize.height;
  final bz = (pinky.z - wrist.z) * imageSize.width;

  var nx = ay * bz - az * by;
  var ny = az * bx - ax * bz;
  var nz = ax * by - ay * bx;
  final length = math.sqrt(nx * nx + ny * ny + nz * nz);
  if (length == 0) return null;

  final sign = (hand.handedness == 'Right' ? 1 : -1) * (mirrored ? -1 : 1);
  nx = nx / length * sign;
  ny = ny / length * sign;
  nz = nz / length * sign;
  return (x: nx, y: ny, z: nz);
}

/// Winkel zwischen Handflächen-Normale und Blickrichtung zur Kamera (0° = Handfläche zeigt gerade zur Kamera).
double palmAngleToCameraDeg(Vector3 n) => math.acos((-n.z).clamp(-1.0, 1.0)) * 180 / math.pi;

/// Kurzbeschreibung der Richtung, in die die Handfläche zeigt (Bildschirmsicht).
String describePalm(Vector3 n) {
  if (n.z <= -0.5) return 'zur Kamera';
  if (n.z >= 0.5) return 'weg';
  if (n.x.abs() >= n.y.abs()) return n.x > 0 ? 'rechts' : 'links';
  return n.y > 0 ? 'unten' : 'oben';
}

/// Fingerpaare (Spitze, Mittelgelenk) für Zeige-, Mittel-, Ring- und kleinen Finger.
const _fingers = [(8, 6), (12, 10), (16, 14), (20, 18)];

/// Welche Finger ohne Daumen ausgestreckt sind: [Zeige, Mittel, Ring, klein].
///
/// Ein Finger gilt als gestreckt, wenn seine Spitze deutlich weiter vom Handgelenk
/// entfernt ist als sein Mittelgelenk. Bei eingerollten Fingern (Faust) liegt die
/// Spitze näher am Handgelenk.
List<bool> extendedFingers(HandDetection hand, Size imageSize) {
  final lm = hand.landmarks;
  if (lm.length < 21) return const [false, false, false, false];
  final wrist = lm[HandLandmarkIndex.wrist];
  double distance(Landmark a) {
    final dx = (a.x - wrist.x) * imageSize.width;
    final dy = (a.y - wrist.y) * imageSize.height;
    final dz = (a.z - wrist.z) * imageSize.width;
    return math.sqrt(dx * dx + dy * dy + dz * dz);
  }

  return [for (final (tip, pip) in _fingers) distance(lm[tip]) > distance(lm[pip]) * 1.15];
}

/// Anzahl ausgestreckter Finger ohne Daumen (0..4).
int extendedFingerCount(HandDetection hand, Size imageSize) => extendedFingers(hand, imageSize).where((e) => e).length;

enum HandShape {
  /// Mindestens 3 Finger ausgestreckt.
  open('offen'),

  /// Nur der Zeigefinger ausgestreckt, die übrigen Finger eingerollt.
  pointing('Zeigefinger'),
  other('andere');

  const HandShape(this.label);

  final String label;
}

HandShape handShape(HandDetection hand, Size imageSize) {
  final fingers = extendedFingers(hand, imageSize);
  if (fingers[0] && !fingers[1] && !fingers[2] && !fingers[3]) return HandShape.pointing;
  if (fingers.where((e) => e).length >= 3) return HandShape.open;
  return HandShape.other;
}
