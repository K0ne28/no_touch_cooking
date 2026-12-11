import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/gesture_providers.dart';
import '../domain/gesture_event.dart';
import 'info_panels.dart';

/// Zeigt die zuletzt erkannte Geste groß in der Mitte und blendet sie wieder aus.
class GestureBanner extends ConsumerStatefulWidget {
  const GestureBanner({super.key});

  @override
  ConsumerState<GestureBanner> createState() => _GestureBannerState();
}

class _GestureBannerState extends ConsumerState<GestureBanner> {
  static const _visibleFor = Duration(milliseconds: 1200);

  GestureEvent? _event;
  var _visible = false;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(gestureProvider.select((s) => s.latest), (_, event) {
      if (event == null) return;
      _timer?.cancel();
      setState(() {
        _event = event;
        _visible = true;
      });
      _timer = Timer(_visibleFor, () {
        if (mounted) setState(() => _visible = false);
      });
    });

    final event = _event;
    if (event == null) return const SizedBox.shrink();
    final color = event.accepted ? Colors.white : Colors.white54;

    return AnimatedOpacity(
      opacity: _visible ? 1 : 0,
      duration: Duration(milliseconds: _visible ? 80 : 400),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: (event.accepted ? Colors.deepOrange : Colors.grey.shade800).withValues(alpha: 0.85),
          borderRadius: BorderRadius.circular(24),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(event.type.symbol, style: TextStyle(fontSize: 72, color: color, height: 1.1)),
              Text(
                event.type.label,
                style: TextStyle(fontSize: 44, fontWeight: FontWeight.bold, color: color),
              ),
              if (!event.accepted)
                Text('verworfen – nicht zum Tablet gerichtet', style: TextStyle(fontSize: 18, color: color)),
            ],
          ),
        ),
      ),
    );
  }
}

class GestureHistoryPanel extends ConsumerWidget {
  const GestureHistoryPanel({super.key});

  static const _maxVisible = 8;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final history = ref.watch(gestureProvider.select((s) => s.history));

    String time(DateTime t) =>
        '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}:'
        '${t.second.toString().padLeft(2, '0')}';

    return InfoBox(
      child: SizedBox(
        width: 260,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text('Verlauf', style: TextStyle(fontWeight: FontWeight.bold)),
                ),
                if (history.isNotEmpty)
                  InkWell(
                    onTap: ref.read(gestureProvider.notifier).clearHistory,
                    child: const Icon(Icons.delete_outline, size: 18, color: Colors.white70),
                  ),
              ],
            ),
            if (history.isEmpty) const Text('Noch keine Gesten', style: TextStyle(color: Colors.white70)),
            for (final event in history.take(_maxVisible))
              Opacity(
                opacity: event.accepted ? 1 : 0.5,
                child: Text(
                  '${time(event.time)}  ${event.type.symbol} ${event.type.label}'
                  '${event.accepted ? '' : ' ✗'}\n          ${event.source}',
                ),
              ),
          ],
        ),
      ),
    );
  }
}
