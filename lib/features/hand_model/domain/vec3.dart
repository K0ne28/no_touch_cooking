import 'dart:math' as math;

class Vec3 {
  const Vec3(this.x, this.y, this.z);

  static const zero = Vec3(0, 0, 0);

  final double x;
  final double y;
  final double z;

  Vec3 operator +(Vec3 o) => Vec3(x + o.x, y + o.y, z + o.z);
  Vec3 operator -(Vec3 o) => Vec3(x - o.x, y - o.y, z - o.z);
  Vec3 operator *(double s) => Vec3(x * s, y * s, z * s);
  Vec3 operator -() => Vec3(-x, -y, -z);

  double dot(Vec3 o) => x * o.x + y * o.y + z * o.z;
  Vec3 cross(Vec3 o) => Vec3(y * o.z - z * o.y, z * o.x - x * o.z, x * o.y - y * o.x);
  double get length => math.sqrt(dot(this));

  Vec3 get normalized {
    final l = length;
    return l < 1e-12 ? Vec3.zero : this * (1 / l);
  }

  /// Anteil von [this], der senkrecht zur (normierten) Achse [axis] steht.
  Vec3 orthogonalTo(Vec3 axis) => this - axis * dot(axis);

  static Vec3 lerp(Vec3 a, Vec3 b, double t) => a + (b - a) * t;

  @override
  String toString() => 'Vec3(${x.toStringAsFixed(2)}, ${y.toStringAsFixed(2)}, ${z.toStringAsFixed(2)})';
}

/// 3×3-Matrix (zeilenweise), nur für Rotationen.
class Mat3 {
  const Mat3(this.m);

  static const identity = Mat3([1, 0, 0, 0, 1, 0, 0, 0, 1]);

  final List<double> m;

  /// Rotation um die Achse [axis] um [radians] (rechte Hand).
  factory Mat3.rotation(Vec3 axis, double radians) {
    final a = axis.normalized;
    final c = math.cos(radians);
    final s = math.sin(radians);
    final t = 1 - c;
    return Mat3([
      t * a.x * a.x + c, t * a.x * a.y - s * a.z, t * a.x * a.z + s * a.y, //
      t * a.x * a.y + s * a.z, t * a.y * a.y + c, t * a.y * a.z - s * a.x,
      t * a.x * a.z - s * a.y, t * a.y * a.z + s * a.x, t * a.z * a.z + c,
    ]);
  }

  factory Mat3.rotationX(double radians) => Mat3.rotation(const Vec3(1, 0, 0), radians);
  factory Mat3.rotationY(double radians) => Mat3.rotation(const Vec3(0, 1, 0), radians);
  factory Mat3.rotationZ(double radians) => Mat3.rotation(const Vec3(0, 0, 1), radians);

  Mat3 operator *(Mat3 o) {
    final r = List<double>.filled(9, 0);
    for (var i = 0; i < 3; i++) {
      for (var j = 0; j < 3; j++) {
        r[i * 3 + j] = m[i * 3] * o.m[j] + m[i * 3 + 1] * o.m[3 + j] + m[i * 3 + 2] * o.m[6 + j];
      }
    }
    return Mat3(r);
  }

  Vec3 apply(Vec3 v) => Vec3(
    m[0] * v.x + m[1] * v.y + m[2] * v.z,
    m[3] * v.x + m[4] * v.y + m[5] * v.z,
    m[6] * v.x + m[7] * v.y + m[8] * v.z,
  );
}

double degToRad(double deg) => deg * math.pi / 180;
