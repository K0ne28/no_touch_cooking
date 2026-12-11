import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show ImageFilter, VertexMode, Vertices;

import 'package:flutter/material.dart';

import '../../gesture/domain/landmarks.dart';
import '../domain/hand_mesh.dart';
import '../domain/vec3.dart';

/// Darstellung im Stil der Referenzbilder: nur Konturen in Offwhite mit leichtem Glow.
class HandModelStyle {
  const HandModelStyle({
    this.line = const Color(0xFFF4F1EA),
    this.background = Colors.black,
    this.outlineWidth = 4,
    this.detailWidth = 2.2,
    this.glowSigma = 5,
    this.glowOpacity = 0.55,
  });

  final Color line;

  /// Füllt die Hand, damit verdeckte Linien verschwinden. Sollte dem Hintergrund entsprechen.
  final Color background;

  /// Breite der Umriss- und Überdeckungskonturen in logischen Pixeln.
  final double outlineWidth;

  /// Breite von Nägeln, Falten und Handlinien in logischen Pixeln.
  final double detailWidth;

  final double glowSigma;
  final double glowOpacity;
}

/// Zeichnet ein [HandMesh] perspektivisch auf die Canvas.
///
/// Konturen entstehen per "Inverted Hull": eine entlang der Normalen aufgeblähte
/// Kopie wird nur mit ihren Rückseiten gezeichnet, die Vorderseiten in
/// Hintergrundfarbe verdecken alles dahinter. Alle Dreiecke und Detaillinien werden
/// gemeinsam nach Tiefe sortiert (Painter's Algorithm), dadurch erscheinen auch
/// Innenkonturen, z. B. von Fingern vor der Handfläche.
class HandModelPainter extends CustomPainter {
  HandModelPainter({
    required this.mesh,
    this.rotation = Mat3.identity,
    this.placement,
    this.style = const HandModelStyle(),
    this.showSkeleton = false,
    this.zoom = 1,
  });

  final HandMesh mesh;

  /// Drehung des Modells in die Ansicht (Modell- → Kameraraum).
  final Mat3 rotation;

  /// Feste Lage auf dem Bildschirm (orthografisch), z. B. über der getrackten Hand.
  /// Ohne Angabe wird die Hand zentriert und perspektivisch gezeichnet.
  final HandPlacement? placement;
  final HandModelStyle style;

  /// Zeigt die 21 Gelenke mit Nummern und Knochen über dem Modell.
  final bool showSkeleton;
  final double zoom;

  static const _cameraDistance = 60.0;

  /// So viele Zentimeter passen in die kürzere Seite der Zeichenfläche.
  static const _viewExtentCm = 24.0;

  /// Detaillinien werden um so viel cm zur Kamera vorgezogen, damit sie nicht von
  /// ihrer eigenen Oberfläche verdeckt werden.
  static const _detailBias = 0.3;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final placement = this.placement;
    final ortho = placement != null;
    final r = rotation.m;

    // Projektion: orthografisch an fester Lage oder perspektivisch zentriert.
    final Vec3 center;
    final double scale, ox, oy;
    if (placement != null) {
      center = Vec3.zero;
      scale = placement.pxPerCm;
      ox = placement.origin.dx;
      oy = placement.origin.dy;
    } else {
      center = _center(mesh.joints);
      scale = size.shortestSide / _viewExtentCm * _cameraDistance * zoom;
      ox = size.width / 2;
      oy = size.height / 2;
    }
    final pxPerCm = ortho ? scale : scale / _cameraDistance;
    if (pxPerCm <= 0 || !pxPerCm.isFinite) return;
    final hullOffset = style.outlineWidth / pxPerCm;
    final fill = style.background.toARGB32();
    final lineArgb = style.line.toARGB32() & 0x00FFFFFF;
    final lineAlpha = style.line.a;
    int lineColor(double alpha) => lineArgb | ((lineAlpha * alpha.clamp(0.0, 1.0) * 255).round() << 24);

    // Wiederverwendete Puffer je Teil: Ansichtsraum, Normalen, Bildschirm.
    var cap = 0;
    var vx = Float64List(0), vy = vx, vz = vx, nx = vx, ny = vx, nz = vx;
    var sx = vx, sy = vx, hx = vx, hy = vx, hz = vx;

    // Abstand zur Kamera, größer = weiter weg.
    double depthOf(double z) => ortho ? -z : _cameraDistance - z;
    double projX(double x, double z) => ortho ? ox + x * scale : ox + x * scale / (_cameraDistance - z);
    double projY(double y, double z) => ortho ? oy - y * scale : oy - y * scale / (_cameraDistance - z);
    // Skalarprodukt der Normalen mit der Richtung zur Kamera.
    double facing(double nxv, double nyv, double nzv, double x, double y, double z) =>
        ortho ? nzv : -nxv * x - nyv * y + nzv * (_cameraDistance - z);

    var triCount = 0;
    for (final part in mesh.parts) {
      triCount += part.triangles.length ~/ 3;
    }
    final buffer = _TriBuffer(triCount + 1024);

    for (final part in mesh.parts) {
      final n = part.vertices.length;
      if (n > cap) {
        cap = n;
        vx = Float64List(n);
        vy = Float64List(n);
        vz = Float64List(n);
        nx = Float64List(n);
        ny = Float64List(n);
        nz = Float64List(n);
        sx = Float64List(n);
        sy = Float64List(n);
        hx = Float64List(n);
        hy = Float64List(n);
        hz = Float64List(n);
      }
      for (var i = 0; i < n; i++) {
        final p = part.vertices[i], q = part.normals[i];
        final px = p.x - center.x, py = p.y - center.y, pz = p.z - center.z;
        final x = r[0] * px + r[1] * py + r[2] * pz;
        final y = r[3] * px + r[4] * py + r[5] * pz;
        final z = r[6] * px + r[7] * py + r[8] * pz;
        final a = r[0] * q.x + r[1] * q.y + r[2] * q.z;
        final b = r[3] * q.x + r[4] * q.y + r[5] * q.z;
        final c = r[6] * q.x + r[7] * q.y + r[8] * q.z;
        vx[i] = x;
        vy[i] = y;
        vz[i] = z;
        nx[i] = a;
        ny[i] = b;
        nz[i] = c;
        sx[i] = projX(x, z);
        sy[i] = projY(y, z);
        final hxv = x + a * hullOffset, hyv = y + b * hullOffset, hzv = z + c * hullOffset;
        hx[i] = projX(hxv, hzv);
        hy[i] = projY(hyv, hzv);
        hz[i] = hzv;
      }
      final hullColors = [for (final f in part.fade) lineColor(f)];

      final t = part.triangles;
      for (var i = 0; i < t.length; i += 3) {
        final a = t[i], b = t[i + 1], c = t[i + 2];
        final tnx = nx[a] + nx[b] + nx[c], tny = ny[a] + ny[b] + ny[c], tnz = nz[a] + nz[b] + nz[c];

        final cx = (vx[a] + vx[b] + vx[c]) / 3, cy = (vy[a] + vy[b] + vy[c]) / 3, cz = (vz[a] + vz[b] + vz[c]) / 3;
        if (facing(tnx, tny, tnz, cx, cy, cz) > 0) {
          buffer.add(depthOf(cz), sx[a], sy[a], sx[b], sy[b], sx[c], sy[c], fill, fill, fill);
        }
        final hcz = (hz[a] + hz[b] + hz[c]) / 3;
        final hcx = cx + tnx / 3 * hullOffset, hcy = cy + tny / 3 * hullOffset;
        if (facing(tnx, tny, tnz, hcx, hcy, hcz) <= 0) {
          buffer.add(
            depthOf(hcz),
            hx[a],
            hy[a],
            hx[b],
            hy[b],
            hx[c],
            hy[c],
            hullColors[a],
            hullColors[b],
            hullColors[c],
          );
        }
      }
    }

    final halfWidth = style.detailWidth / 2;
    for (final line in mesh.details) {
      final m = line.points.length;
      final lx = Float64List(m), ly = Float64List(m), lz = Float64List(m), alpha = Float64List(m);
      for (var i = 0; i < m; i++) {
        final p = line.points[i], q = line.normals[i];
        final px = p.x - center.x, py = p.y - center.y, pz = p.z - center.z;
        final x = r[0] * px + r[1] * py + r[2] * pz;
        final y = r[3] * px + r[4] * py + r[5] * pz;
        final z = r[6] * px + r[7] * py + r[8] * pz;
        final a = r[0] * q.x + r[1] * q.y + r[2] * q.z;
        final b = r[3] * q.x + r[4] * q.y + r[5] * q.z;
        final c = r[6] * q.x + r[7] * q.y + r[8] * q.z;
        // Sichtbarkeit: Rückseiten ausblenden, an der Silhouette weich auslaufen.
        var f = facing(a, b, c, x, y, z);
        if (!ortho) f /= math.sqrt(x * x + y * y + (_cameraDistance - z) * (_cameraDistance - z));
        final s = ((f - 0.05) / 0.3).clamp(0.0, 1.0);
        alpha[i] = s * s * (3 - 2 * s);
        lx[i] = projX(x, z);
        ly[i] = projY(y, z);
        lz[i] = z;
      }
      for (var i = 0; i < m - 1; i++) {
        if (alpha[i] <= 0 && alpha[i + 1] <= 0) continue;
        final dx = lx[i + 1] - lx[i], dy = ly[i + 1] - ly[i];
        final len = math.sqrt(dx * dx + dy * dy);
        if (len < 1e-3) continue;
        final ax = dx / len * halfWidth, ay = dy / len * halfWidth;
        // Quer zur Linie (-ay, ax), entlang verlängert um eine halbe Breite.
        final p0x = lx[i] - ax - ay, p0y = ly[i] - ay + ax;
        final p1x = lx[i] - ax + ay, p1y = ly[i] - ay - ax;
        final q0x = lx[i + 1] + ax - ay, q0y = ly[i + 1] + ay + ax;
        final q1x = lx[i + 1] + ax + ay, q1y = ly[i + 1] + ay - ax;
        final d = depthOf((lz[i] + lz[i + 1]) / 2) - _detailBias;
        final ca = lineColor(alpha[i]), cb = lineColor(alpha[i + 1]);
        buffer
          ..add(d, p0x, p0y, p1x, p1y, q1x, q1y, ca, ca, cb)
          ..add(d, p0x, p0y, q1x, q1y, q0x, q0y, ca, cb, cb);
      }
    }

    if (buffer.count == 0) return;
    final vertices = buffer.sortedVertices();
    canvas.drawVertices(vertices, BlendMode.dst, Paint());

    // Glow: unscharfe Kopie additiv darüber, die Verdeckung ist darin schon aufgelöst.
    // Die Ebene wird auf die Hand begrenzt, damit nicht der ganze Bildschirm geblurrt wird.
    if (style.glowOpacity > 0) {
      canvas
        ..saveLayer(
          buffer.bounds.inflate(style.glowSigma * 3),
          Paint()
            ..blendMode = BlendMode.plus
            ..color = Colors.black.withValues(alpha: style.glowOpacity)
            ..imageFilter = ImageFilter.blur(sigmaX: style.glowSigma, sigmaY: style.glowSigma),
        )
        ..drawVertices(vertices, BlendMode.dst, Paint())
        ..restore();
    }

    if (showSkeleton) {
      _paintSkeleton(canvas, [
        for (final j in mesh.joints)
          () {
            final v = rotation.apply(j - center);
            return Offset(projX(v.x, v.z), projY(v.y, v.z));
          }(),
      ]);
    }
  }

  void _paintSkeleton(Canvas canvas, List<Offset> points) {
    const accent = Colors.deepOrangeAccent;
    final line = Paint()
      ..color = accent.withValues(alpha: 0.8)
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    for (final (a, b) in HandLandmarkIndex.connections) {
      canvas.drawLine(points[a], points[b], line);
    }
    final dot = Paint()..color = accent;
    for (final (i, p) in points.indexed) {
      canvas.drawCircle(p, 4, dot);
      final label = TextPainter(
        text: TextSpan(
          text: '$i',
          style: const TextStyle(color: accent, fontSize: 11, fontWeight: FontWeight.bold),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      label.paint(canvas, p + const Offset(5, -14));
    }
  }

  /// Mittelpunkt der Gelenk-Bounding-Box, damit die Hand unabhängig von der Pose
  /// zentriert bleibt.
  static Vec3 _center(List<Vec3> joints) {
    var min = joints.first, max = joints.first;
    for (final j in joints) {
      min = Vec3(math.min(min.x, j.x), math.min(min.y, j.y), math.min(min.z, j.z));
      max = Vec3(math.max(max.x, j.x), math.max(max.y, j.y), math.max(max.z, j.z));
    }
    return Vec3.lerp(min, max, 0.5);
  }

  @override
  bool shouldRepaint(HandModelPainter old) =>
      old.mesh != mesh ||
      old.rotation != rotation ||
      old.placement != placement ||
      old.showSkeleton != showSkeleton ||
      old.zoom != zoom ||
      old.style != style;
}

/// Lage einer Hand auf dem Bildschirm: Punkt p (cm) liegt bei origin + (p.x, -p.y) · pxPerCm.
class HandPlacement {
  const HandPlacement({required this.origin, required this.pxPerCm});

  final Offset origin;
  final double pxPerCm;
}

/// Sammelt Dreiecke in typisierten Puffern und sortiert sie von hinten nach vorne.
class _TriBuffer {
  _TriBuffer(int capacity)
    : _depth = Float64List(capacity),
      _pos = Float32List(capacity * 6),
      _col = Int32List(capacity * 3);

  /// Tiefenauflösung der Sortierung; bei ~20 cm Handtiefe unter 0,01 cm.
  static const _buckets = 4096;

  Float64List _depth;
  Float32List _pos;
  Int32List _col;
  int count = 0;
  double _minX = double.infinity, _minY = double.infinity;
  double _maxX = double.negativeInfinity, _maxY = double.negativeInfinity;

  Rect get bounds => count == 0 ? Rect.zero : Rect.fromLTRB(_minX, _minY, _maxX, _maxY);

  void add(double depth, double ax, double ay, double bx, double by, double cx, double cy, int ca, int cb, int cc) {
    if (count == _depth.length) _grow();
    _depth[count] = depth;
    final p = count * 6;
    _pos
      ..[p] = ax
      ..[p + 1] = ay
      ..[p + 2] = bx
      ..[p + 3] = by
      ..[p + 4] = cx
      ..[p + 5] = cy;
    final c = count * 3;
    _col
      ..[c] = ca
      ..[c + 1] = cb
      ..[c + 2] = cc;
    _minX = math.min(_minX, math.min(ax, math.min(bx, cx)));
    _maxX = math.max(_maxX, math.max(ax, math.max(bx, cx)));
    _minY = math.min(_minY, math.min(ay, math.min(by, cy)));
    _maxY = math.max(_maxY, math.max(ay, math.max(by, cy)));
    count++;
  }

  void _grow() {
    final n = _depth.length * 2;
    _depth = Float64List(n)..setRange(0, count, _depth);
    _pos = Float32List(n * 6)..setRange(0, count * 6, _pos);
    _col = Int32List(n * 3)..setRange(0, count * 3, _col);
  }

  /// Dreiecke von hinten (große Tiefe) nach vorne, per Bucket-Sortierung.
  Vertices sortedVertices() {
    var lo = double.infinity, hi = double.negativeInfinity;
    for (var i = 0; i < count; i++) {
      lo = math.min(lo, _depth[i]);
      hi = math.max(hi, _depth[i]);
    }
    final range = hi - lo;
    final k = range > 0 ? (_buckets - 1) / range : 0.0;
    final keys = Int32List(count);
    final starts = Int32List(_buckets + 1);
    for (var i = 0; i < count; i++) {
      // Weit entfernte Dreiecke bekommen kleine Schlüssel und kommen zuerst.
      final key = ((hi - _depth[i]) * k).toInt();
      keys[i] = key;
      starts[key + 1]++;
    }
    for (var b = 0; b < _buckets; b++) {
      starts[b + 1] += starts[b];
    }
    final pos = Float32List(count * 6);
    final col = Int32List(count * 3);
    for (var i = 0; i < count; i++) {
      final o = starts[keys[i]]++;
      for (var j = 0; j < 6; j++) {
        pos[o * 6 + j] = _pos[i * 6 + j];
      }
      for (var j = 0; j < 3; j++) {
        col[o * 3 + j] = _col[i * 3 + j];
      }
    }
    return Vertices.raw(VertexMode.triangles, pos, colors: col);
  }
}
