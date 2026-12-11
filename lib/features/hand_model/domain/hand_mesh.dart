import 'dart:math' as math;

import 'hand_rig.dart';
import 'vec3.dart';

/// Geschlossene Teiloberfläche (Fingerglied, Mittelhand, Daumenballen).
class MeshPart {
  MeshPart(this.vertices, this.triangles, {List<Vec3>? normals, List<double>? fade})
    : normals = normals ?? _vertexNormals(vertices, triangles),
      fade = fade ?? List.filled(vertices.length, 1.0);

  final List<Vec3> vertices;

  /// Je drei Indizes in [vertices].
  final List<int> triangles;

  /// Nach außen zeigende Vertex-Normalen.
  final List<Vec3> normals;

  /// Sichtbarkeit der Kontur je Vertex (0..1), z. B. zum Ausblenden am Unterarm.
  final List<double> fade;

  MeshPart mirrored() => MeshPart(
    [for (final v in vertices) _mirror(v)],
    triangles,
    normals: [for (final n in normals) _mirror(n)],
    fade: fade,
  );

  static List<Vec3> _vertexNormals(List<Vec3> v, List<int> tri) {
    final acc = List<Vec3>.filled(v.length, Vec3.zero);
    for (var i = 0; i < tri.length; i += 3) {
      final a = tri[i], b = tri[i + 1], c = tri[i + 2];
      final n = (v[b] - v[a]).cross(v[c] - v[a]);
      acc[a] = acc[a] + n;
      acc[b] = acc[b] + n;
      acc[c] = acc[c] + n;
    }
    var centroid = Vec3.zero;
    for (final p in v) {
      centroid = centroid + p;
    }
    centroid = centroid * (1 / v.length);

    // Wicklungsrichtung ist je nach Aufbau beliebig: an der Mitte nach außen ausrichten.
    var outward = 0.0;
    for (var i = 0; i < v.length; i++) {
      outward += acc[i].dot(v[i] - centroid);
    }
    final sign = outward < 0 ? -1.0 : 1.0;
    return [for (final n in acc) n.normalized * sign];
  }
}

/// Auf die Oberfläche projizierte Linie (Nagel, Falte, Handlinie).
class DetailLine {
  const DetailLine(this.points, this.normals);

  final List<Vec3> points;

  /// Oberflächennormale je Punkt, für die Rückseitenprüfung.
  final List<Vec3> normals;

  DetailLine mirrored() => DetailLine([for (final p in points) _mirror(p)], [for (final n in normals) _mirror(n)]);
}

class HandMesh {
  const HandMesh(this.parts, this.details, {required this.joints});

  final List<MeshPart> parts;
  final List<DetailLine> details;

  /// Die 21 Gelenke, aus denen das Mesh erzeugt wurde.
  final List<Vec3> joints;
}

Vec3 _mirror(Vec3 v) => Vec3(-v.x, v.y, v.z);

/// Erzeugt Hautoberfläche und Detaillinien aus den 21 Gelenkpositionen.
///
/// Es werden ausschließlich Gelenkpositionen verwendet, damit später dieselbe
/// Funktion mit getrackten Landmarks gefüttert werden kann. Gebaut wird immer als
/// rechte Hand; eine linke Hand ([mirror]) wird dafür gespiegelt und das Ergebnis
/// zurückgespiegelt.
abstract final class HandMeshBuilder {
  /// Ohne [details] werden nur die Umrisse erzeugt (keine Nägel, Falten, Handlinien).
  static HandMesh build(List<Vec3> joints, {bool mirror = false, bool details = true}) {
    final j = mirror ? [for (final p in joints) _mirror(p)] : joints;
    final r = HandRig.jointRadii;
    final f = _PalmFrame(j);
    final palm = _PalmShape(j, f);

    final parts = <MeshPart>[palm.mesh(), _thenar(j, f)];
    final lines = <DetailLine>[if (details) ...palm.details()];

    for (final (c, chain) in HandRig.chains.indexed) {
      final thumb = c == 0;
      // Der Daumen-Mittelhandknochen steckt im Daumenballen.
      for (var s = thumb ? 1 : 0; s < 3; s++) {
        final a = chain[s], b = chain[s + 1];
        final seg = _Segment(j[a], j[b], r[a], r[b], thumb ? f.thumbLateral : f.side);
        parts.add(seg.mesh());
        if (details) lines.addAll(_segmentDetails(seg, thumb: thumb, phalanx: thumb ? s - 1 : s));
      }
    }

    if (!mirror) return HandMesh(parts, lines, joints: joints);
    return HandMesh([for (final p in parts) p.mirrored()], [for (final d in lines) d.mirrored()], joints: joints);
  }

  /// Falten und Nägel eines Fingerglieds. [phalanx]: 0 = Grund-, 1 = Mittel-, 2 = Endglied
  /// (beim Daumen 0 = Grund-, 1 = Endglied).
  static List<DetailLine> _segmentDetails(_Segment seg, {required bool thumb, required int phalanx}) {
    final len = seg.length;
    final isTip = thumb ? phalanx == 1 : phalanx == 2;
    final lines = <DetailLine>[];

    // Beugefalte auf der Handflächenseite (θ = 0) bei axialer Position s.
    void palmarCrease(double s, double halfAngle) =>
        lines.add(seg.line([for (var i = 0; i <= 8; i++) (s, -halfAngle + 2 * halfAngle * i / 8)]));
    // Leicht gebogene Knöchelfalte auf dem Handrücken (θ = π).
    void dorsalWrinkle(double s, double halfAngle, double bow) => lines.add(
      seg.line([
        for (var i = 0; i <= 8; i++)
          () {
            final t = -1 + 2 * i / 8;
            return (s + bow * (1 - t * t), math.pi + halfAngle * t);
          }(),
      ]),
    );

    if (isTip) {
      lines.add(_nail(seg, halfAngle: thumb ? 0.85 : 0.72));
      return lines;
    }
    if (phalanx == 0) palmarCrease(len * 0.2, 0.75);
    // Gelenkfalten am distalen Ende: am Mittelgelenk doppelt, sonst einfach.
    final doubleCrease = !thumb && phalanx == 0;
    palmarCrease(len - 0.12, 0.8);
    if (doubleCrease) palmarCrease(len - 0.38, 0.8);
    dorsalWrinkle(len - 0.05, 0.42, 0.12);
    if (doubleCrease) dorsalWrinkle(len - 0.32, 0.35, 0.1);
    return lines;
  }

  /// Geschlossene Nagelkontur auf dem Handrücken des Endglieds.
  static DetailLine _nail(_Segment seg, {required double halfAngle}) {
    final base = seg.length * 0.28;
    final tip = seg.length + seg.rb * 0.55;
    const corner = 0.22;
    final pts = <(double, double)>[];
    // Seite 1 von der Spitze zur Basis.
    for (var i = 0; i <= 5; i++) {
      pts.add((tip - (tip - base - corner) * i / 5, math.pi - halfAngle));
    }
    // Abgerundete Basis.
    for (var i = 1; i < 10; i++) {
      final a = math.pi * i / 10;
      pts.add((base + corner * (1 - math.sin(a)), math.pi - halfAngle * math.cos(a)));
    }
    // Seite 2 zur Spitze.
    for (var i = 0; i <= 5; i++) {
      pts.add((base + corner + (tip - base - corner) * i / 5, math.pi + halfAngle));
    }
    // Freier Rand, leicht zur Spitze gewölbt, zurück zum Anfang.
    for (var i = 1; i <= 8; i++) {
      final t = 1 - 2 * i / 8;
      pts.add((tip + 0.08 * (1 - t * t), math.pi + halfAngle * t));
    }
    return seg.line(pts);
  }

  /// Daumenballen: vom Handgelenk über das Sattelgelenk zum Daumengrundgelenk,
  /// zur Handfläche hin gewölbt.
  static MeshPart _thenar(List<Vec3> j, _PalmFrame f) {
    final p0 = j[0] + f.side * 1.0 + f.up * 0.9 + f.normal * 0.1;
    final p1 = j[1] + f.normal * 0.25;
    final p2 = j[2];
    Vec3 curve(double t) => p0 * ((1 - t) * (1 - t)) + p1 * (2 * t * (1 - t)) + p2 * (t * t);

    // (t, Breite, Tiefe, Versatz zur Handfläche)
    const stations = <(double, double, double, double)>[
      (0.0, 1.6, 1.3, 0.35),
      (0.1, 1.9, 1.5, 0.45),
      (0.25, 2.0, 1.55, 0.45),
      (0.45, 1.85, 1.45, 0.35),
      (0.65, 1.6, 1.3, 0.2),
      (0.8, 1.35, 1.2, 0.1),
      (0.92, 1.18, 1.13, 0),
      (1.0, 1.12, 1.12, 0),
    ];
    final rings = <List<Vec3>>[];
    for (final (t, width, depth, offset) in stations) {
      final c = curve(t);
      final tangent = (curve(math.min(1, t + 0.02)) - curve(math.max(0, t - 0.02))).normalized;
      final u = f.normal.orthogonalTo(tangent).normalized;
      final w = tangent.cross(u);
      rings.add([
        for (var k = 0; k < 20; k++)
          c + u * (offset + depth * math.cos(2 * math.pi * k / 20)) + w * (width * math.sin(2 * math.pi * k / 20)),
      ]);
    }
    return _loft(rings, capStart: true, capEnd: true);
  }

  /// Verbindet aufeinanderfolgende Ringe gleicher Punktzahl zu einer Röhre.
  static MeshPart _loft(
    List<List<Vec3>> rings, {
    bool capStart = false,
    bool capEnd = false,
    double Function(Vec3)? fade,
  }) {
    final n = rings.first.length;
    final vertices = [for (final ring in rings) ...ring];
    final tri = <int>[];
    for (var i = 0; i < rings.length - 1; i++) {
      for (var k = 0; k < n; k++) {
        final a = i * n + k, b = i * n + (k + 1) % n;
        final c = a + n, d = b + n;
        tri.addAll([a, b, d, a, d, c]);
      }
    }
    void cap(int ring, bool flip) {
      var centroid = Vec3.zero;
      for (final p in rings[ring]) {
        centroid = centroid + p;
      }
      vertices.add(centroid * (1 / n));
      final ci = vertices.length - 1;
      for (var k = 0; k < n; k++) {
        final a = ring * n + k, b = ring * n + (k + 1) % n;
        tri.addAll(flip ? [ci, b, a] : [ci, a, b]);
      }
    }

    if (capStart) cap(0, false);
    if (capEnd) cap(rings.length - 1, true);
    return MeshPart(vertices, tri, fade: fade == null ? null : [for (final v in vertices) fade(v)]);
  }
}

/// Fingerglied als Kapsel von [a] nach [b] mit Halbkugeln an beiden Enden.
///
/// Oberflächenkoordinaten: axiale Position s in cm ab [a] (negativ bzw. > [length]
/// liegt auf den Halbkugeln) und Winkel θ um die Achse; θ = 0 ist die
/// Handflächenseite, θ = π der Handrücken.
class _Segment {
  factory _Segment(Vec3 a, Vec3 b, double ra, double rb, Vec3 lateral) {
    final axis = b - a;
    final len = axis.length;
    final d = len < 1e-6 ? const Vec3(0, 1, 0) : axis * (1 / len);
    var l = lateral.orthogonalTo(d);
    if (l.length < 1e-3) l = const Vec3(0, 0, 1).orthogonalTo(d);
    final palmar = l.normalized.cross(d);
    return _Segment._(a, b, ra, rb, len, d, palmar, d.cross(palmar));
  }

  const _Segment._(this.a, this.b, this.ra, this.rb, this.length, this.d, this.u, this.w);

  final Vec3 a;
  final Vec3 b;
  final double ra;
  final double rb;
  final double length;
  final Vec3 d;

  /// Richtung Handflächenseite des Glieds.
  final Vec3 u;
  final Vec3 w;

  static const _around = 14;
  static const _capRings = 5;

  Vec3 _radial(double theta) => u * math.cos(theta) + w * math.sin(theta);

  /// Oberflächenpunkt und Normale; [lift] hebt den Punkt etwas über die Haut.
  (Vec3, Vec3) surface(double s, double theta, {double lift = 0}) {
    final radial = _radial(theta);
    if (s < 0) {
      final rr = math.sqrt(math.max(0, ra * ra - s * s));
      final n = (d * s + radial * rr).normalized;
      return (a + n * (ra + lift), n);
    }
    if (s > length) {
      final e = s - length;
      final rr = math.sqrt(math.max(0, rb * rb - e * e));
      final n = (d * e + radial * rr).normalized;
      return (b + n * (rb + lift), n);
    }
    final r = ra + (rb - ra) * s / math.max(length, 1e-6);
    return (a + d * s + radial * (r + lift), radial);
  }

  MeshPart mesh() {
    final profile = <double>[
      for (var i = 0; i <= _capRings; i++) -ra * math.cos(i / _capRings * math.pi / 2),
      for (var i = 1; i < 4; i++) length * i / 4,
      for (var i = _capRings; i >= 0; i--) length + rb * math.cos(i / _capRings * math.pi / 2),
    ];
    final vertices = <Vec3>[];
    final normals = <Vec3>[];
    for (final s in profile) {
      for (var k = 0; k < _around; k++) {
        final (p, n) = surface(s, 2 * math.pi * k / _around);
        vertices.add(p);
        normals.add(n);
      }
    }
    final tri = <int>[];
    for (var i = 0; i < profile.length - 1; i++) {
      for (var k = 0; k < _around; k++) {
        final p = i * _around + k, q = i * _around + (k + 1) % _around;
        tri.addAll([p, q, q + _around, p, q + _around, p + _around]);
      }
    }
    return MeshPart(vertices, tri, normals: normals);
  }

  DetailLine line(List<(double, double)> st) {
    final pts = <Vec3>[], normals = <Vec3>[];
    for (final (s, theta) in st) {
      final (p, n) = surface(s, theta, lift: 0.03);
      pts.add(p);
      normals.add(n);
    }
    return DetailLine(pts, normals);
  }
}

/// Mittelhand als Loft abgerundeter Querschnitte, vom kurzen Unterarmstumpf bis über
/// die Fingergrundgelenke, oben mit Wölbung entlang der Knöchelreihe.
class _PalmShape {
  factory _PalmShape(List<Vec3> j, _PalmFrame f) {
    final knuckleMid = Vec3.lerp(j[5], j[17], 0.5);
    final arch = math.max(0.0, (Vec3.lerp(j[9], j[13], 0.35) - knuckleMid).dot(f.up)) + 0.2;
    return _PalmShape._(
      f,
      j[0],
      wristRadial: j[0] + f.side * 2.6 + f.normal * 0.2,
      wristUlnar: j[0] - f.side * 2.7 + f.normal * 0.1,
      topRadial: j[5] + f.side * 0.75,
      topUlnar: j[17] - f.side * 0.65,
      arch: arch,
      palmLength: (knuckleMid - j[0]).dot(f.up),
    );
  }

  const _PalmShape._(
    this.f,
    this.wrist, {
    required this.wristRadial,
    required this.wristUlnar,
    required this.topRadial,
    required this.topUlnar,
    required this.arch,
    required this.palmLength,
  });

  final _PalmFrame f;
  final Vec3 wrist;
  final Vec3 wristRadial;
  final Vec3 wristUlnar;
  final Vec3 topRadial;
  final Vec3 topUlnar;
  final double arch;
  final double palmLength;

  /// Länge des angedeuteten Unterarms in cm; die Kontur blendet bis dorthin aus.
  static const stubLength = 3.2;

  /// (v, Halbdicke, Wölbungsanteil, Verkürzung oben); v = 0 Handgelenk, 1 Knöchelreihe.
  static const _stations = <(double, double, double, double)>[
    (-0.38, 1.9, 0, 0),
    (-0.2, 1.88, 0, 0),
    (0.0, 1.85, 0, 0),
    (0.15, 1.75, 0, 0),
    (0.35, 1.6, 0.1, 0),
    (0.55, 1.45, 0.35, 0),
    (0.75, 1.35, 0.75, 0),
    (0.9, 1.3, 1, 0),
    (1.0, 1.22, 1, 0),
    (1.05, 1.0, 1, 0.35),
    (1.09, 0.6, 1, 0.8),
  ];

  static const _around = 24;

  /// Querschnittsparameter bei [v], linear zwischen den Stützstellen.
  (double, double, double) _params(double v) {
    for (var i = 0; i < _stations.length - 1; i++) {
      final (v0, h0, a0, s0) = _stations[i];
      final (v1, h1, a1, s1) = _stations[i + 1];
      if (v <= v1 || i == _stations.length - 2) {
        final t = ((v - v0) / (v1 - v0)).clamp(0.0, 1.0);
        return (h0 + (h1 - h0) * t, a0 + (a1 - a0) * t, s0 + (s1 - s0) * t);
      }
    }
    throw StateError('unreachable');
  }

  /// Mitte, Querachse und halbe Breite des Querschnitts bei [v].
  (Vec3, Vec3, double) _section(double v) {
    final t = v.clamp(0.0, 1.0);
    // Kleinfingerseite leicht ausgebaucht (Kleinfingerballen).
    final bulge = 0.45 * math.sin(math.pi * t);
    final shift = f.up * ((v - 1).clamp(0.0, 1.0) * palmLength + math.min(0.0, v) * palmLength);
    final left = Vec3.lerp(wristUlnar, topUlnar, t) - f.side * bulge + shift;
    final right = Vec3.lerp(wristRadial, topRadial, t) + shift;
    final across = (right - left) * 0.5;
    // Handrücken flacher als die Handfläche: Mitte leicht zum Handrücken.
    return (Vec3.lerp(left, right, 0.5) - f.normal * 0.1, across.normalized, across.length - _params(v).$3);
  }

  Vec3 point(double v, double theta) {
    final (center, ax, halfWidth) = _section(v);
    final (halfThickness, archShare, _) = _params(v);
    final c = math.cos(theta), s = math.sin(theta);
    // Superellipse für einen abgerundeten Rechteck-Querschnitt.
    final cx = c.sign * math.pow(c.abs(), 0.6).toDouble();
    final sy = s.sign * math.pow(s.abs(), 0.8).toDouble();
    final lift = arch * archShare * (1 - cx * cx);
    return center + ax * (halfWidth * cx) + f.normal * (halfThickness * sy) + f.up * lift;
  }

  double _fade(Vec3 p) {
    final t = (((p - wrist).dot(f.up) + stubLength) / (stubLength - 1.0)).clamp(0.0, 1.0);
    return t * t * (3 - 2 * t);
  }

  MeshPart mesh() => HandMeshBuilder._loft(
    [
      for (final (v, _, _, _) in _stations) [for (var k = 0; k < _around; k++) point(v, 2 * math.pi * k / _around)],
    ],
    capStart: true,
    capEnd: true,
    fade: _fade,
  );

  /// Punkt auf der Handflächenseite zu Koordinaten (x zum Daumen, y zu den Fingern)
  /// in cm relativ zum Handgelenk.
  (Vec3, Vec3) _palmSurface(double x, double y) {
    final v = y / palmLength;
    final (center, ax, halfWidth) = _section(v);
    final target = wrist + f.side * x + f.up * y;
    final u = ((target - center).dot(ax) / halfWidth).clamp(-0.98, 0.98);
    // Umkehrung von cx = sign(c)·|c|^0.6 auf der Vorderseite (sin θ > 0).
    final theta = math.acos(u.sign * math.pow(u.abs(), 1 / 0.6).toDouble());
    final p = point(v, theta);
    final n = (point(v, theta + 0.01) - point(v, theta - 0.01)).cross(point(v + 0.01, theta) - p).normalized;
    return (p + n * 0.03, n.dot(f.normal) < 0 ? -n : n);
  }

  /// Handlinien und Handgelenkfalte, vermessen an "Handfläche nach vorne" und auf die
  /// Proportionen des Modells skaliert.
  List<DetailLine> details() {
    const lines = <List<(double, double)>>[
      // Herzlinie
      [(-3.72, 6.06), (-2.28, 6.54), (-0.66, 7.35), (0.51, 8.24), (1.10, 8.85)],
      // Kopflinie
      [(-1.51, 4.88), (-0.51, 5.88), (0.66, 6.69), (1.84, 7.35), (2.87, 7.79)],
      // Lebenslinie
      [(2.16, 7.06), (1.40, 6.03), (0.88, 4.71), (0.66, 3.24), (0.74, 2.06), (1.10, 1.54)],
      // Handgelenkfalte (zwei Striche)
      [(-2.1, 0.25), (-1.0, 0.4), (0.0, 0.45)],
      [(0.9, 0.5), (1.6, 0.45), (2.1, 0.35)],
    ];
    return [
      for (final line in lines)
        () {
          final pts = <Vec3>[], normals = <Vec3>[];
          for (var i = 0; i < line.length - 1; i++) {
            for (var k = 0; k < 4; k++) {
              final t = k / 4;
              final (x0, y0) = line[i];
              final (x1, y1) = line[i + 1];
              final (p, n) = _palmSurface((x0 + (x1 - x0) * t) * 0.86 - 0.2, (y0 + (y1 - y0) * t) * 0.87);
              pts.add(p);
              normals.add(n);
            }
          }
          final (lx, ly) = line.last;
          final (p, n) = _palmSurface(lx * 0.86 - 0.2, ly * 0.87);
          return DetailLine([...pts, p], [...normals, n]);
        }(),
    ];
  }
}

/// Lokales Koordinatensystem der Mittelhand einer rechten Hand aus den Landmarks
/// 0, 5, 9 und 17.
class _PalmFrame {
  factory _PalmFrame(List<Vec3> j) {
    final up = (j[9] - j[0]).normalized;
    final side = (j[5] - j[17]).orthogonalTo(up).normalized;
    final normal = side.cross(up);
    // Querachse des Daumens in Ruhe: senkrecht zu seiner Beugeebene.
    final thumbLateral = (side * 0.587 - up * 0.397 + normal * 0.668).normalized;
    return _PalmFrame._(up, side, normal, thumbLateral);
  }

  const _PalmFrame._(this.up, this.side, this.normal, this.thumbLateral);

  final Vec3 up;

  /// Zeigt zum Daumen.
  final Vec3 side;

  /// Zeigt aus der Handfläche heraus.
  final Vec3 normal;
  final Vec3 thumbLateral;
}
