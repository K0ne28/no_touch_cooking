import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../gesture/domain/attention_gate.dart';
import '../application/speech_providers.dart';
import '../domain/speech_command.dart';
import '../domain/speech_settings.dart';

/// Regler der Spracherkennung. Alle Werte gelten auch im Sprachtest und bleiben
/// nach einem Neustart erhalten.
class SpeechSettingsPanel extends ConsumerWidget {
  const SpeechSettingsPanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(speechSettingsProvider);
    final notifier = ref.read(speechSettingsProvider.notifier);
    final speech = ref.watch(speechProvider);
    final hint = Theme.of(context).textTheme.bodySmall;

    return Drawer(
      width: 380,
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          children: [
            const _Section('Erkennung'),
            _Slider(
              label: 'Konfidenz min.',
              value: settings.minConfidence,
              min: 0,
              max: 1,
              divisions: 20,
              format: (v) => v.toStringAsFixed(2),
              onChanged: (v) => notifier.change((s) => s.copyWith(minConfidence: v)),
            ),
            _Slider(
              label: 'Sprechpause',
              value: settings.pauseMs.toDouble(),
              min: 200,
              max: 1500,
              divisions: 13,
              format: (v) => '${v.round()} ms',
              onChanged: (v) => notifier.change((s) => s.copyWith(pauseMs: v.round())),
            ),
            _Slider(
              label: 'Pegel min.',
              value: settings.minLevelDb,
              min: SpeechSettings.levelOff,
              max: -10,
              divisions: 30,
              format: (v) => v <= SpeechSettings.levelOff ? 'aus' : '${v.round()} dB',
              onChanged: (v) => notifier.change((s) => s.copyWith(minLevelDb: v)),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Rauschunterdrückung'),
              subtitle: speech.noiseSuppressorAvailable == false ? const Text('Vom Gerät nicht unterstützt') : null,
              value: settings.noiseSuppression,
              onChanged: speech.noiseSuppressorAvailable == false
                  ? null
                  : (v) => notifier.change((s) => s.copyWith(noiseSuppression: v)),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Befehl mitten im Satz zählt'),
              value: settings.allowInSentence,
              onChanged: (v) => notifier.change((s) => s.copyWith(allowInSentence: v)),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Ablenkwörter'),
              subtitle: const Text('Fangen fremde Wörter ab, damit sie seltener als Befehl verstanden werden'),
              value: settings.decoysEnabled,
              onChanged: (v) => notifier.change((s) => s.copyWith(decoysEnabled: v)),
            ),
            if (settings.decoysEnabled)
              _CommitField(
                key: ValueKey(settings.decoys.join(' ')),
                label: 'Ablenkwörter (mit Leerzeichen getrennt)',
                text: settings.decoys.join(' '),
                errorText: speech.unknownWords.any(settings.decoys.contains) ? 'Enthält unbekannte Wörter' : null,
                onCommit: (text) {
                  final words = normalizePhrase(text).split(' ').where((w) => w.isNotEmpty).toSet().toList();
                  notifier.change((s) => s.copyWith(decoys: words));
                },
              ),

            const _Section('Befehlswörter'),
            for (final command in SpeechCommand.values)
              _CommitField(
                key: ValueKey('${command.name}:${settings.word(command)}'),
                label: command == SpeechCommand.timerCustom ? '${command.label}: Wort neben der Dauer' : command.label,
                text: settings.word(command),
                errorText: settings.word(command).split(' ').any(speech.unknownWords.contains)
                    ? 'Kennt das Sprachmodell nicht'
                    : null,
                onCommit: (text) => _setWord(context, notifier, settings, command, text),
              ),

            const _Section('Kontextprüfung'),
            const Text('Befehle nur zählen, wenn zum Tablet gerichtet'),
            const SizedBox(height: 4),
            SegmentedButton<GateMode>(
              segments: [for (final m in GateMode.values) ButtonSegment(value: m, label: Text(m.label))],
              selected: {settings.gateMode},
              showSelectedIcon: false,
              onSelectionChanged: (s) => notifier.change((g) => g.copyWith(gateMode: s.first)),
            ),
            _Slider(
              label: 'Gesicht max.',
              value: settings.faceMaxAngleDeg,
              min: 5,
              max: 60,
              divisions: 11,
              format: (v) => '${v.round()}°',
              onChanged: (v) => notifier.change((s) => s.copyWith(faceMaxAngleDeg: v)),
            ),
            _Slider(
              label: 'Schultern max.',
              value: settings.shoulderMaxAngleDeg,
              min: 5,
              max: 60,
              divisions: 11,
              format: (v) => '${v.round()}°',
              onChanged: (v) => notifier.change((s) => s.copyWith(shoulderMaxAngleDeg: v)),
            ),
            _Slider(
              label: 'Nachlaufzeit',
              value: settings.gateGraceMs.toDouble(),
              min: 0,
              max: 3000,
              divisions: 12,
              format: (v) => '${v.round()} ms',
              onChanged: (v) => notifier.change((s) => s.copyWith(gateGraceMs: v.round())),
            ),
            Text(
              'Bewertet wird die Ausrichtung beim Sprechbeginn. Pegel min.: die Marke im Pegelbalken zeigt den '
              'Wert. Sprechpause: so lange Stille beendet das Wort und löst den Befehl aus.',
              style: hint,
            ),
            const SizedBox(height: 16),
            OutlinedButton(onPressed: notifier.reset, child: const Text('Auf Standard zurücksetzen')),
          ],
        ),
      ),
    );
  }

  void _setWord(
    BuildContext context,
    SpeechSettingsNotifier notifier,
    SpeechSettings settings,
    SpeechCommand command,
    String text,
  ) {
    final normalized = normalizePhrase(text);
    final word = normalized.isEmpty ? command.defaultWord : normalized;
    if (SpeechCommand.values.any((other) => other != command && settings.word(other) == word)) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('»$word« ist schon vergeben')));
      // Feld zurücksetzen.
      notifier.change((s) => s.copyWith());
      return;
    }
    notifier.change((s) => s.copyWith(words: {...s.words, command: word}));
  }
}

/// Textfeld, das erst beim Bestätigen oder Verlassen übernommen wird.
class _CommitField extends StatefulWidget {
  const _CommitField({required this.label, required this.text, required this.onCommit, this.errorText, super.key});

  final String label;
  final String text;
  final String? errorText;
  final void Function(String text) onCommit;

  @override
  State<_CommitField> createState() => _CommitFieldState();
}

class _CommitFieldState extends State<_CommitField> {
  late final _controller = TextEditingController(text: widget.text);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _commit() {
    final text = _controller.text;
    if (text == widget.text) return;
    // Falls der Wert abgelehnt wird, zeigt das Feld wieder den alten.
    _controller.text = widget.text;
    widget.onCommit(text);
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Focus(
      onFocusChange: (focused) {
        if (!focused) _commit();
      },
      child: TextField(
        controller: _controller,
        autocorrect: false,
        decoration: InputDecoration(labelText: widget.label, errorText: widget.errorText),
        onSubmitted: (_) => _commit(),
      ),
    ),
  );
}

class _Section extends StatelessWidget {
  const _Section(this.title);

  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 20, bottom: 4),
    child: Text(title, style: Theme.of(context).textTheme.titleMedium),
  );
}

/// Übernimmt den Wert erst beim Loslassen, weil manche Änderungen die Aufnahme neu starten.
class _Slider extends StatefulWidget {
  const _Slider({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.format,
    required this.onChanged,
  });

  final String label;
  final double value;
  final double min;
  final double max;
  final int divisions;
  final String Function(double value) format;
  final void Function(double value) onChanged;

  @override
  State<_Slider> createState() => _SliderState();
}

class _SliderState extends State<_Slider> {
  double? _dragged;

  @override
  Widget build(BuildContext context) {
    final value = (_dragged ?? widget.value).clamp(widget.min, widget.max);
    return Row(
      children: [
        SizedBox(width: 110, child: Text(widget.label)),
        Expanded(
          child: Slider(
            value: value,
            min: widget.min,
            max: widget.max,
            divisions: widget.divisions,
            label: widget.format(value),
            onChanged: (v) => setState(() => _dragged = v),
            onChangeEnd: (v) {
              setState(() => _dragged = null);
              widget.onChanged(v);
            },
          ),
        ),
        SizedBox(width: 64, child: Text(widget.format(value))),
      ],
    );
  }
}
