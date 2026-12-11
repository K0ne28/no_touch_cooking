import 'hand_rig.dart';

/// Pose und Blickrichtung einer Vorlage aus den Gemini-Referenzbildern.
class HandPreset {
  const HandPreset(this.label, this.pose, this.orientation);

  final String label;
  final HandPose pose;
  final HandOrientation orientation;
}

const _fist = HandPose(
  thumb: ThumbPose(across: 4, lift: 24, mcp: 35, ip: 35),
  index: FingerPose.curl(1),
  middle: FingerPose.curl(1),
  ring: FingerPose.curl(1),
  pinky: FingerPose.curl(1),
  cup: 1,
);

const _flat = HandPose(index: FingerPose(spread: -1), ring: FingerPose(spread: 1), pinky: FingerPose(spread: 3));

const handPresets = <HandPreset>[
  HandPreset(
    'Handfläche nach vorne',
    HandPose(
      thumb: ThumbPose(across: -32, lift: 12, mcp: 8, ip: 4),
      index: FingerPose(spread: 9, mcp: 3),
      middle: FingerPose(spread: 1, mcp: 3),
      ring: FingerPose(spread: -8, mcp: 3),
      pinky: FingerPose(spread: -18, mcp: 4),
    ),
    HandOrientation(),
  ),
  HandPreset('Hand flach vertikal', _flat, HandOrientation()),
  HandPreset('Faust frontal nach vorne', _fist, HandOrientation(rx: 80)),
  HandPreset('Faust seitlich vertikal', _fist, HandOrientation(ry: -70)),
  HandPreset('Faust seitlich horizontal', _fist, HandOrientation(rx: 80, rz: 90)),
  HandPreset(
    'Zeigefinger nach oben',
    HandPose(
      thumb: ThumbPose(across: 12, lift: 20, mcp: 40, ip: 30),
      middle: FingerPose.curl(1),
      ring: FingerPose.curl(1),
      pinky: FingerPose.curl(1),
      cup: 0.8,
    ),
    HandOrientation(ry: -10),
  ),
  HandPreset(
    'Daumen hoch',
    HandPose(
      thumb: ThumbPose(across: -30, lift: 10),
      index: FingerPose.curl(1),
      middle: FingerPose.curl(1),
      ring: FingerPose.curl(1),
      pinky: FingerPose.curl(1),
      cup: 1,
    ),
    HandOrientation(ry: 20, rz: 58),
  ),
  HandPreset(
    'Handrücken seitlich',
    HandPose(
      thumb: ThumbPose(across: -30, lift: 10, mcp: 5),
      index: FingerPose(spread: 4, mcp: 8, pip: 10, dip: 5),
      middle: FingerPose(mcp: 8, pip: 10, dip: 5),
      ring: FingerPose(spread: -3, mcp: 8, pip: 12, dip: 6),
      pinky: FingerPose(spread: -8, mcp: 10, pip: 14, dip: 6),
    ),
    HandOrientation(rx: -20, ry: 180, rz: 40),
  ),
  HandPreset('Hand flach seitlich', _flat, HandOrientation(rx: 80, rz: 90)),
];
