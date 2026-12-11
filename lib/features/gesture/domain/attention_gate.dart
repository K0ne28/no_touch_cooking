/// Ob die Person zum Gerät gerichtet ist, als Ampel.
enum Attention { facing, partly, away, unknown }

/// Grün bis [maxAngleDeg], Gelb bis zum 1,5-Fachen, darüber Rot.
Attention classifyAttention(double? angleDeg, double maxAngleDeg) {
  if (angleDeg == null) return Attention.unknown;
  if (angleDeg <= maxAngleDeg) return Attention.facing;
  if (angleDeg <= maxAngleDeg * 1.5) return Attention.partly;
  return Attention.away;
}

/// Hält das Gate nach dem letzten "offen" noch [graceMs] lang offen, z. B. wenn die
/// Hand beim Wischen hoch/runter kurz das Gesicht verdeckt.
class GateHold {
  GateHold({this.graceMs = 1000});

  int graceMs;
  int? _lastOpenMs;

  void record(int nowMs, {required bool open}) {
    if (open) _lastOpenMs = nowMs;
  }

  bool allows(int nowMs, {required bool open}) {
    if (open) return true;
    final last = _lastOpenMs;
    return last != null && nowMs - last <= graceMs;
  }
}

/// Welche Ausrichtung erfüllt sein muss, damit Gesten zählen.
enum GateMode {
  off('Aus'),
  face('Gesicht'),
  shoulders('Schultern'),
  both('Beides');

  const GateMode(this.label);

  final String label;

  bool passes({required Attention face, required Attention shoulders}) => switch (this) {
    GateMode.off => true,
    GateMode.face => face == Attention.facing,
    GateMode.shoulders => shoulders == Attention.facing,
    GateMode.both => face == Attention.facing && shoulders == Attention.facing,
  };
}
