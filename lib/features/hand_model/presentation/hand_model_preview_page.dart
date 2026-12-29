import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/app_menu.dart';
import '../application/hand_model_providers.dart';

import '../domain/hand_mesh.dart';
import '../domain/hand_presets.dart';
import '../domain/hand_rig.dart';
import '../domain/vec3.dart';
import 'hand_model_painter.dart';

/// Vorschau des 3D-Handmodells: Posen aus den Referenzbildern, animierte
/// Übergänge, Drehen per Wischen.
class HandModelPreviewPage extends ConsumerStatefulWidget {
  const HandModelPreviewPage({super.key});

  @override
  ConsumerState<HandModelPreviewPage> createState() => _HandModelPreviewPageState();
}

class _HandModelPreviewPageState extends ConsumerState<HandModelPreviewPage> with SingleTickerProviderStateMixin {
  late final _transition = AnimationController(vsync: this, duration: const Duration(milliseconds: 600))
    ..addListener(() => setState(() {}));

  var _selected = 0;
  var _fromPose = handPresets.first.pose;
  var _fromOrientation = handPresets.first.orientation;
  var _yaw = 0.0;
  var _pitch = 0.0;
  var _showSkeleton = false;
  var _mirror = false;
  Timer? _demo;

  double get _t => Curves.easeInOut.transform(_transition.value);
  HandPose get _pose => HandPose.lerp(_fromPose, handPresets[_selected].pose, _t);
  HandOrientation get _orientation => HandOrientation.lerp(_fromOrientation, handPresets[_selected].orientation, _t);

  @override
  void initState() {
    super.initState();
    _transition.value = 1;
  }

  @override
  void dispose() {
    _demo?.cancel();
    _transition.dispose();
    super.dispose();
  }

  void _select(int index) {
    setState(() {
      _fromPose = _pose;
      _fromOrientation = _orientation;
      _selected = index;
    });
    _transition.forward(from: 0);
  }

  void _toggleDemo() {
    setState(() {
      if (_demo != null) {
        _demo!.cancel();
        _demo = null;
      } else {
        _demo = Timer.periodic(
          const Duration(milliseconds: 1800),
          (_) => _select((_selected + 1) % handPresets.length),
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final details = ref.watch(handDetailsProvider);
    final mesh = HandMeshBuilder.build(
      HandRig.solve(_pose, mirror: _mirror),
      mirror: _mirror,
      details: details,
    );
    final orientation = _orientation;
    // Bei linker Hand die Ausrichtung spiegeln, damit die Ansicht vergleichbar bleibt.
    final presetRotation = _mirror
        ? HandOrientation(rx: orientation.rx, ry: -orientation.ry, rz: -orientation.rz).matrix
        : orientation.matrix;
    final rotation = Mat3.rotationX(degToRad(_pitch)) * Mat3.rotationY(degToRad(_yaw)) * presetRotation;

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: const HandModelStyle().line,
        title: Text(handPresets[_selected].label),
        actions: [
          IconButton(
            tooltip: details ? 'Handdetails ausblenden' : 'Handdetails einblenden',
            isSelected: details,
            icon: const Icon(Icons.fingerprint),
            onPressed: ref.read(handDetailsProvider.notifier).toggle,
          ),
          IconButton(
            tooltip: 'Gelenke anzeigen',
            isSelected: _showSkeleton,
            icon: const Icon(Icons.timeline),
            onPressed: () => setState(() => _showSkeleton = !_showSkeleton),
          ),
          IconButton(
            tooltip: _mirror ? 'Linke Hand' : 'Rechte Hand',
            isSelected: _mirror,
            icon: const Icon(Icons.flip),
            onPressed: () => setState(() => _mirror = !_mirror),
          ),
          IconButton(
            tooltip: 'Posen automatisch durchlaufen',
            isSelected: _demo != null,
            icon: Icon(_demo != null ? Icons.pause : Icons.play_arrow),
            onPressed: _toggleDemo,
          ),
          IconButton(
            tooltip: 'Ansicht zurücksetzen',
            icon: const Icon(Icons.center_focus_strong),
            onPressed: () => setState(() => _yaw = _pitch = 0),
          ),
          const AppMenu(),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: GestureDetector(
              onPanUpdate: (d) => setState(() {
                _yaw += d.delta.dx * 0.5;
                _pitch = (_pitch + d.delta.dy * 0.5).clamp(-90.0, 90.0);
              }),
              onDoubleTap: () => setState(() => _yaw = _pitch = 0),
              child: SizedBox.expand(
                child: CustomPaint(
                  painter: HandModelPainter(mesh: mesh, rotation: rotation, showSkeleton: _showSkeleton),
                ),
              ),
            ),
          ),
          SafeArea(
            top: false,
            child: SizedBox(
              height: 64,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                itemCount: handPresets.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, i) => ChoiceChip(
                  label: Text(handPresets[i].label),
                  selected: i == _selected,
                  onSelected: (_) => _select(i),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
