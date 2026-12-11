import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:no_touch_cooking/features/gesture/domain/landmarks.dart';
import 'package:no_touch_cooking/features/hand_model/domain/hand_mesh.dart';
import 'package:no_touch_cooking/features/hand_model/domain/hand_presets.dart';
import 'package:no_touch_cooking/features/hand_model/domain/hand_retarget.dart';
import 'package:no_touch_cooking/features/hand_model/domain/hand_rig.dart';
import 'package:no_touch_cooking/features/hand_model/domain/vec3.dart';
import 'package:no_touch_cooking/features/hand_model/presentation/hand_model_preview_page.dart';

void main() {
  group('HandRetarget', () {
    final rotation = Mat3.rotationY(0.7) * Mat3.rotationX(-0.4) * Mat3.rotationZ(1.1);
    void expectClose(Vec3 a, Vec3 b, String reason) => expect((a - b).length, lessThan(1e-6), reason: reason);

    for (final isRight in [true, false]) {
      test('Gedrehte, skalierte Modellhand kommt unverändert zurück (${isRight ? 'rechts' : 'links'})', () {
        final model = HandRig.solve(
          const HandPose(
            thumb: ThumbPose(across: 12, lift: 20, mcp: 40, ip: 30),
            middle: FingerPose.curl(1),
            ring: FingerPose.curl(0.6, spread: -5),
            pinky: FingerPose.curl(1),
          ),
          mirror: !isRight,
        );
        final tracked = [for (final p in model) rotation.apply(p) * 1.3 + const Vec3(4, -2, 7)];
        final screen = [for (final t in tracked) Offset(t.x, -t.y) * 3 + const Offset(100, 200)];

        final r = HandRetarget.retarget(tracked, screen, isRight: isRight);

        expect(r.pxPerCm, closeTo(3 * 1.3, 1e-6));
        for (var j = 0; j < 21; j++) {
          expectClose(r.joints[j], rotation.apply(model[j] - model[0]), 'Gelenk $j');
          final onScreen = r.origin + Offset(r.joints[j].x, -r.joints[j].y) * r.pxPerCm;
          expect((onScreen - screen[j]).distance, lessThan(1.5), reason: 'Bildschirm $j');
        }
      });
    }

    test('One-Euro-Filter dämpft Zittern, folgt schnellen Bewegungen fast sofort', () {
      // Ruhige Hand mit ±0,3 cm Zittern bei 20 Bildern/s.
      final still = OneEuroFilter(minCutoff: 1, beta: 0.3);
      var maxDeviation = 0.0;
      for (var i = 0; i < 40; i++) {
        final v = still.filter(i.isEven ? 0.3 : -0.3, i * 0.05);
        if (i > 5) maxDeviation = math.max(maxDeviation, v.abs());
      }
      expect(maxDeviation, lessThan(0.15));

      // Schnelle Bewegung mit 100 cm/s: Rückstand bleibt unter einem Bild (5 cm).
      final fast = OneEuroFilter(minCutoff: 1, beta: 0.3);
      var lag = 0.0;
      for (var i = 0; i < 20; i++) {
        lag = i * 5 - fast.filter(i * 5.0, i * 0.05);
      }
      expect(lag, lessThan(5));
    });

    test('Fremde Fingerlängen werden auf Modellproportionen gebracht, Richtungen bleiben', () {
      final tracked = List.of(HandRig.solve(const HandPose()));
      // Zeigefinger künstlich verlängert und seitlich abgeknickt.
      tracked[6] = tracked[5] + const Vec3(1, 6, 1);
      tracked[7] = tracked[6] + const Vec3(0, 5, 0);
      final out = HandRetarget.joints(tracked, isRight: true);
      final rest = HandRig.restJoints;
      for (final (a, b) in [(5, 6), (6, 7), (7, 8)]) {
        expect((out[b] - out[a]).length, closeTo((rest[b] - rest[a]).length, 1e-9));
      }
      expectClose((out[6] - out[5]).normalized, const Vec3(1, 6, 1).normalized, 'Richtung 5→6');
    });
  });

  group('HandRig', () {
    test('Posen verändern keine Knochenlängen', () {
      double length(List<Vec3> j, (int, int) bone) => (j[bone.$2] - j[bone.$1]).length;
      final rest = HandRig.solve(const HandPose());
      for (final preset in handPresets) {
        final posed = HandRig.solve(preset.pose);
        expect(posed, hasLength(21));
        for (final bone in HandLandmarkIndex.connections) {
          // Mittelhandknochen dürfen sich durch die Wölbung leicht verschieben.
          final tolerance = bone.$1 == 0 || {13, 17}.contains(bone.$2) ? 2.0 : 1e-9;
          expect(length(posed, bone), closeTo(length(rest, bone), tolerance), reason: '${preset.label} $bone');
        }
      }
    });

    test('Faust beugt die Fingerspitzen zur Handfläche, linke Hand ist gespiegelt', () {
      final fist = handPresets.firstWhere((p) => p.label.startsWith('Faust')).pose;
      final right = HandRig.solve(fist);
      final left = HandRig.solve(fist, mirror: true);
      for (final tip in [8, 12, 16, 20]) {
        expect(right[tip].z, greaterThan(1), reason: 'Spitze $tip vor der Handfläche');
        expect(right[tip].y, lessThan(right[tip - 3].y), reason: 'Spitze $tip unter dem Grundgelenk');
        expect(left[tip].x, closeTo(-right[tip].x, 1e-9));
      }
    });
  });

  test('Mesh-Normalen zeigen nach außen, auch bei linker Hand', () {
    for (final mirror in [false, true]) {
      final mesh = HandMeshBuilder.build(HandRig.solve(handPresets.first.pose, mirror: mirror), mirror: mirror);
      // Handflächen-Normale an der Mitte der Mittelhand zeigt bei beiden Händen nach +z.
      final palm = mesh.parts.first;
      var best = 0;
      for (var i = 0; i < palm.vertices.length; i++) {
        if (palm.vertices[i].z > palm.vertices[best].z) best = i;
      }
      expect(palm.normals[best].z, greaterThan(0.5));
      for (final part in mesh.parts) {
        expect(part.vertices.every((v) => v.x.isFinite && v.y.isFinite && v.z.isFinite), isTrue);
      }
    }
  });

  test('Linke Hand ist das Spiegelbild der rechten', () {
    final pose = handPresets[5].pose;
    final right = HandMeshBuilder.build(HandRig.solve(pose));
    final left = HandMeshBuilder.build(HandRig.solve(pose, mirror: true), mirror: true);
    for (final (i, part) in right.parts.indexed) {
      for (final (k, v) in part.vertices.indexed) {
        final m = left.parts[i].vertices[k];
        expect((m.x + v.x).abs() + (m.y - v.y).abs() + (m.z - v.z).abs(), lessThan(1e-9));
      }
    }
  });

  test('Kontur blendet am Unterarm aus, Hand bleibt voll sichtbar', () {
    final mesh = HandMeshBuilder.build(HandRig.solve(handPresets.first.pose));
    final palm = mesh.parts.first;
    for (final (i, v) in palm.vertices.indexed) {
      if (v.y < -3.1) expect(palm.fade[i], lessThan(0.01), reason: '$v');
      if (v.y > -0.9) expect(palm.fade[i], 1, reason: '$v');
    }
  });

  test('Ohne Details nur Umrisse, gleiche Geometrie', () {
    final joints = HandRig.solve(handPresets.first.pose);
    final full = HandMeshBuilder.build(joints);
    final plain = HandMeshBuilder.build(joints, details: false);
    expect(full.details, isNotEmpty);
    expect(plain.details, isEmpty);
    expect(plain.parts.length, full.parts.length);
  });

  test('Nägel liegen auf dem Handrücken, Handlinien auf der Handfläche', () {
    final mesh = HandMeshBuilder.build(HandRig.solve(const HandPose()));
    // Flache Hand: Handfläche zeigt nach +z.
    // Nägel sind die einzigen geschlossenen Linien.
    final nails = mesh.details.where((d) => (d.points.first - d.points.last).length < 1e-6).toList();
    expect(nails, hasLength(5));
    for (final nail in nails) {
      final mean = nail.normals.fold(Vec3.zero, (a, n) => a + n);
      expect(mean.z, lessThan(0));
    }
    final palmLines = mesh.details.where((d) => d.points.every((p) => p.y > 3 && p.y < 8.5 && p.x.abs() < 3));
    expect(palmLines, isNotEmpty);
    for (final line in palmLines) {
      expect(line.normals.every((n) => n.z > 0.5), isTrue);
    }
  });

  testWidgets('Vorschau zeigt Presets und wechselt animiert', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: MaterialApp(home: HandModelPreviewPage())));
    await tester.tap(find.widgetWithText(ChoiceChip, 'Hand flach vertikal'));
    await tester.pumpAndSettle();
    expect(find.text('Hand flach vertikal'), findsNWidgets(2));
  });
}
