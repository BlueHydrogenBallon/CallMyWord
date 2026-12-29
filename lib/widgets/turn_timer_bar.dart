import 'dart:async';

import 'package:flutter/material.dart';

import '../config/app_strings.dart';
import '../models/game.dart' show secondsUntil;

/// A thin bar that runs out with the turn. Without a [deadline] it is empty.
class TurnTimerBar extends StatefulWidget {
  static const double height = 5;

  /// The last seconds of a turn, when the bar is orange and the clock ticks.
  static const int urgentSeconds = 10;

  final DateTime? deadline;
  final int totalSeconds;

  const TurnTimerBar({super.key, this.deadline, this.totalSeconds = 60});

  @override
  State<TurnTimerBar> createState() => _TurnTimerBarState();
}

class _TurnTimerBarState extends State<TurnTimerBar> {
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(milliseconds: 100), (_) {
      if (widget.deadline != null) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final deadline = widget.deadline;
    if (deadline == null) return const SizedBox(height: TurnTimerBar.height);

    final left = deadline.difference(DateTime.now());
    // More than the total is left while a turn has not started counting yet
    final fraction =
        (left.inMilliseconds / (widget.totalSeconds * 1000)).clamp(0.0, 1.0);
    final seconds = secondsUntil(deadline).clamp(0, widget.totalSeconds);
    final color =
        seconds <= TurnTimerBar.urgentSeconds ? Colors.orange : Colors.green;

    return Semantics(
      label: S.turnTimeLeft(seconds),
      child: Container(
        height: TurnTimerBar.height,
        width: double.infinity,
        color: color.withAlpha(70),
        alignment: Alignment.centerLeft,
        child: FractionallySizedBox(
          widthFactor: fraction,
          heightFactor: 1,
          child: ColoredBox(color: color),
        ),
      ),
    );
  }
}
