import 'dart:async';

import 'package:flutter/material.dart' show CheckedPopupMenuItem;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:no_touch_cooking/app/app.dart';
import 'package:no_touch_cooking/app/app_view.dart';
import 'package:no_touch_cooking/features/gesture/application/gesture_providers.dart';
import 'package:no_touch_cooking/features/gesture/application/vision_providers.dart';
import 'package:no_touch_cooking/features/gesture/data/vision_channel.dart';
import 'package:no_touch_cooking/features/gesture/domain/attention_gate.dart';
import 'package:no_touch_cooking/features/gesture/domain/landmarks.dart';
import 'package:no_touch_cooking/features/gesture/domain/vision_config.dart';
import 'package:no_touch_cooking/features/speech/application/speech_providers.dart';
import 'package:no_touch_cooking/features/speech/data/speech_channel.dart';
import 'package:no_touch_cooking/features/speech/domain/speech_command.dart';
import 'package:no_touch_cooking/features/speech/domain/speech_settings.dart';
import 'package:no_touch_cooking/features/speech_test/application/speech_test_provider.dart';

class FakeSpeechChannel extends SpeechChannel {
  final controller = StreamController<SpeechEvent>.broadcast(sync: true);
  final calls = <String>[];

  @override
  Stream<SpeechEvent> get events => controller.stream;

  @override
  Future<bool> requestMicrophonePermission() async => true;

  @override
  Future<void> start(SpeechSettings settings) async {
    calls.add('start');
    controller.add(const SpeechStatus('listening'));
  }

  @override
  Future<void> stop() async => calls.add('stop');

  void say(String text, {int startAgoMs = 0}) => controller.add(
    SpeechUtterance(text, [for (final word in text.split(' ')) HeardWord(word: word, startAgoMs: startAgoMs)]),
  );
}

class FakeVisionChannel extends VisionChannel {
  final modes = <PerformanceMode>[];
  final saved = <String>[];

  @override
  Future<String?> saveFile(String fileName, String content, String mimeType) async {
    saved.add(content);
    return fileName;
  }

  @override
  Stream<VisionEvent> get events => const Stream.empty();

  @override
  Future<bool> requestCameraPermission() async => true;

  @override
  Future<void> configure(VisionConfig config) async => modes.add(config.mode);

  @override
  Future<List<LensFacing>> availableCameras() async => const [LensFacing.front];
}

final _facing = NotifierProvider<FacingNotifier, bool>(FacingNotifier.new);

class FacingNotifier extends Notifier<bool> {
  @override
  bool build() => true;

  void set(bool facing) => state = facing;
}

void main() {
  late FakeSpeechChannel speech;
  late FakeVisionChannel vision;

  setUp(() {
    speech = FakeSpeechChannel();
    vision = FakeVisionChannel();
  });

  Future<ProviderContainer> pumpApp(WidgetTester tester) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform_views,
      (call) async => switch (call.method) {
        'create' => 1,
        'resize' => {'width': 1600.0, 'height': 1000.0},
        _ => null,
      },
    );
    tester.view.physicalSize = const Size(1600, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          speechChannelProvider.overrideWithValue(speech),
          visionChannelProvider.overrideWithValue(vision),
          speechOrientationProvider.overrideWith((ref) {
            final facing = ref.watch(_facing);
            return OrientationState(
              head: null,
              shoulders: null,
              faceAttention: facing ? Attention.facing : Attention.away,
              shoulderAttention: Attention.facing,
              gateMode: GateMode.face,
              gateOpen: facing,
            );
          }),
        ],
        child: const NoTouchCookingApp(),
      ),
    );
    await tester.pumpAndSettle();
    return ProviderScope.containerOf(tester.element(find.byType(NoTouchCookingApp)));
  }

  Future<void> choose(WidgetTester tester, AppView view) async {
    await tester.tap(find.byTooltip('Seite wählen'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(CheckedPopupMenuItem<AppView>, view.label));
    await tester.pumpAndSettle();
  }

  testWidgets('Mikrofon und Eco-Modus nur auf den Sprachseiten', (tester) async {
    await pumpApp(tester);
    expect(speech.calls, ['start']);
    expect(vision.modes.last, PerformanceMode.eco);

    await choose(tester, AppView.handModel);
    expect(speech.calls, ['start', 'stop']);

    await choose(tester, AppView.speechDeveloper);
    expect(speech.calls, ['start', 'stop', 'start']);
    await choose(tester, AppView.gestureTest);
    expect(speech.calls, ['start', 'stop', 'start', 'stop']);
    expect(vision.modes.last, PerformanceMode.balanced);
  });

  testWidgets('Hot Reload startet die Aufnahme mit der aktuellen Wortliste neu', (tester) async {
    await pumpApp(tester);
    unawaited(tester.binding.reassembleApplication());
    await tester.pumpAndSettle();
    expect(speech.calls, ['start', 'start']);
  });

  testWidgets('Testlauf: falsch, nicht erkannt, richtig und Abbruch mit Rückfrage', (tester) async {
    final container = await pumpApp(tester);
    await tester.tap(find.text('Test starten'));
    await tester.pump();

    SpeechTestState state() => container.read(speechTestProvider);
    final target = state().run!.target!;
    final SpeechIntent other = (
      command: target.command == SpeechCommand.next ? SpeechCommand.back : SpeechCommand.next,
      minutes: null,
    );

    speech.say(state().settings.phrase(other));
    await tester.tap(find.text('Nicht erkannt'));
    await tester.pump();
    speech.say(state().settings.phrase(target));
    await tester.pump(const Duration(seconds: 1));

    final result = state().run!.results.single;
    expect(result.wrongAttempts, [other]);
    expect(result.missedAttempts, 1);
    expect(result.correctAtFirstAttempt, isFalse);
    expect(state().heard[1], hasLength(2));
    expect(state().run!.index, 1);

    await choose(tester, AppView.gestureTest);
    expect(find.text('Test abbrechen?'), findsOneWidget);
    await tester.tap(find.text('Weiter testen'));
    await tester.pumpAndSettle();
    expect(container.read(appViewProvider), AppView.speechTest);
    expect(state().phase, SpeechTestPhase.running);
  });

  testWidgets('Ergebnisseite nach allen Aufgaben mit CSV-Download', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.text('Test starten'));
    await tester.pump();

    for (var i = 0; i < 28; i++) {
      await tester.tap(find.text('Überspringen'));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(find.text('Test abgeschlossen'), findsOneWidget);
    expect(find.text('0 / 28'), findsOneWidget);

    await tester.ensureVisible(find.text('CSV herunterladen'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('CSV herunterladen'));
    await tester.pump();
    expect(vision.saved.single.trim().split('\n'), hasLength(29));
  });

  testWidgets('Gate bewertet die Ausrichtung beim Sprechbeginn', (tester) async {
    final container = await pumpApp(tester);
    await tester.tap(find.text('Freier Modus'));
    await tester.pump();

    // Die Uhr des Gates läuft in echter Zeit.
    Future<void> wait() => tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 1200)));

    await wait();
    container.read(_facing.notifier).set(false);
    await tester.pump();
    // Gleich nach dem Wegsehen gesprochen: Es gibt keine Nachlaufzeit.
    speech.say('weiter');
    await wait();
    // Begonnen, als man noch zum Tablet sah, gemeldet erst danach.
    speech.say('weiter', startAgoMs: 1700);
    await tester.pump();

    expect(container.read(speechTestProvider).log.map((e) => e.result.decision), [
      SpeechDecision.notFacing,
      SpeechDecision.accepted,
    ]);
  });

  testWidgets('Entwickler-Ansicht: Timer stellen, anhalten und fortsetzen', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.text('Freier Modus'));
    await tester.pump();
    speech.say('zwei minuten timer');
    await tester.pump();

    await choose(tester, AppView.speechDeveloper);
    // Außerhalb der Entwickler-Ansicht Gesagtes stellt keinen Timer.
    expect(find.textContaining('Kein Timer'), findsOneWidget);

    speech.say('fünf minuten timer');
    await tester.pump();
    expect(find.text('05:00'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('04:58'), findsOneWidget);

    speech.say('timer stopp');
    await tester.pump(const Duration(seconds: 3));
    expect(find.text('04:58'), findsOneWidget);
    expect(find.text('Timer angehalten'), findsOneWidget);

    speech.say('timer start');
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('04:57'), findsOneWidget);
    speech.say('timer stopp');
    await tester.pump();
  });

  testWidgets('Sprache aus anderen Seiten landet nicht im Protokoll', (tester) async {
    final container = await pumpApp(tester);
    await tester.tap(find.text('Freier Modus'));
    await tester.pump();

    await choose(tester, AppView.speechDeveloper);
    speech.say('weiter');
    await tester.pump();
    await choose(tester, AppView.speechTest);

    expect(container.read(speechTestProvider).log, isEmpty);
    expect(container.read(speechProvider).history, hasLength(1));
  });
}
