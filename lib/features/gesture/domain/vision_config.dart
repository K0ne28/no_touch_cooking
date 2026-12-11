enum LensFacing { front, back }

enum PoseModel { lite, full }

enum InferenceDelegate { cpu, gpu }

/// Welche Modelle wie oft laufen (Zeitplan siehe VisionConfig.kt auf Android-Seite).
enum PerformanceMode {
  eco('Eco', 'Nur Pose-Modell. Wischen über die Handgelenke, keine Handposen. Am schnellsten.'),
  balanced('Ausgewogen', 'Hand-Modell auf jedem Bild, Pose parallel auf jedem 2. Bild.'),
  precise('Präzise', 'Hand- und Pose-Modell auf jedem Bild. Nur für starke Geräte.');

  const PerformanceMode(this.label, this.description);

  final String label;
  final String description;

  bool get usesHandModel => this != eco;
}

/// Quelle für die Gesichtsausrichtung.
enum FaceSource {
  pose('pose', 'Pose (grob)'),
  faceLandmarker('face', 'Face Landmarker (genau)');

  const FaceSource(this.nativeName, this.label);

  final String nativeName;
  final String label;
}

/// Kurze Bildkante des Analysebilds (Seitenverhältnis 4:3).
enum CameraResolution {
  p240(240),
  p480(480),
  p720(720);

  const CameraResolution(this.shortSide);

  final int shortSide;
}

class DetectorThresholds {
  const DetectorThresholds({this.detection = 0.5, this.presence = 0.5, this.tracking = 0.5});

  final double detection;
  final double presence;
  final double tracking;

  DetectorThresholds copyWith({double? detection, double? presence, double? tracking}) => DetectorThresholds(
    detection: detection ?? this.detection,
    presence: presence ?? this.presence,
    tracking: tracking ?? this.tracking,
  );
}

/// Einstellungen, die an die native Erkennung übergeben werden.
class VisionConfig {
  const VisionConfig({
    this.lensFacing = LensFacing.front,
    this.resolution = CameraResolution.p480,
    this.delegate = InferenceDelegate.gpu,
    this.mode = PerformanceMode.balanced,
    this.faceSource = FaceSource.pose,
    this.poseModel = PoseModel.lite,
    this.numHands = 1,
    this.handThresholds = const DetectorThresholds(),
    this.poseThresholds = const DetectorThresholds(),
  });

  final LensFacing lensFacing;
  final CameraResolution resolution;
  final InferenceDelegate delegate;
  final PerformanceMode mode;
  final FaceSource faceSource;
  final PoseModel poseModel;
  final int numHands;
  final DetectorThresholds handThresholds;
  final DetectorThresholds poseThresholds;

  VisionConfig copyWith({
    LensFacing? lensFacing,
    CameraResolution? resolution,
    InferenceDelegate? delegate,
    PerformanceMode? mode,
    FaceSource? faceSource,
    PoseModel? poseModel,
    int? numHands,
    DetectorThresholds? handThresholds,
    DetectorThresholds? poseThresholds,
  }) => VisionConfig(
    lensFacing: lensFacing ?? this.lensFacing,
    resolution: resolution ?? this.resolution,
    delegate: delegate ?? this.delegate,
    mode: mode ?? this.mode,
    faceSource: faceSource ?? this.faceSource,
    poseModel: poseModel ?? this.poseModel,
    numHands: numHands ?? this.numHands,
    handThresholds: handThresholds ?? this.handThresholds,
    poseThresholds: poseThresholds ?? this.poseThresholds,
  );

  Map<String, Object> toMap() => {
    'lensFacing': lensFacing.name,
    'resolution': resolution.shortSide,
    'delegate': delegate.name,
    'mode': mode.name,
    'faceSource': faceSource.nativeName,
    'poseModel': poseModel.name,
    'numHands': numHands,
    'handMinDetection': handThresholds.detection,
    'handMinPresence': handThresholds.presence,
    'handMinTracking': handThresholds.tracking,
    'poseMinDetection': poseThresholds.detection,
    'poseMinPresence': poseThresholds.presence,
    'poseMinTracking': poseThresholds.tracking,
  };
}

/// Rein Flutter-seitige Darstellungsoptionen.
class OverlaySettings {
  const OverlaySettings({this.showPoints = true, this.showConnections = true, this.showIndices = false});

  final bool showPoints;
  final bool showConnections;
  final bool showIndices;

  OverlaySettings copyWith({bool? showPoints, bool? showConnections, bool? showIndices}) => OverlaySettings(
    showPoints: showPoints ?? this.showPoints,
    showConnections: showConnections ?? this.showConnections,
    showIndices: showIndices ?? this.showIndices,
  );
}
