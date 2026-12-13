import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../engine/playback_models.dart';

/// Rebuilds with an extrapolated playback position several times a second
/// while playing, and not at all while paused (no idle timers).
class PositionBuilder extends StatefulWidget {
  const PositionBuilder({super.key, required this.snapshot, required this.builder, this.interval = const Duration(milliseconds: 250)});

  final PlayerSnapshot snapshot;
  final Duration interval;
  final Widget Function(BuildContext context, Duration position, Duration? duration) builder;

  @override
  State<PositionBuilder> createState() => _PositionBuilderState();
}

class _PositionBuilderState extends State<PositionBuilder> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(PositionBuilder old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    final playing = widget.snapshot.isPlaying;
    if (playing && _timer == null) {
      _timer = Timer.periodic(widget.interval, (_) {
        if (mounted) setState(() {});
      });
    } else if (!playing) {
      _timer?.cancel();
      _timer = null;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.snapshot;
    return widget.builder(context, s.positionAt(DateTime.now()), s.duration ?? s.current?.duration);
  }
}
