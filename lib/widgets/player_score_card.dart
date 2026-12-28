import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';

import '../config/app_strings.dart';
import '../models/game.dart' show secondsUntil;
import '../models/player.dart';

/// A player's name and score, in front of a bar that fills up to the target score
class PlayerScoreCard extends StatelessWidget {
  static const double height = 34;

  final Player? player;
  final String label;
  final bool isCurrentTurn;
  final int targetScore;
  final MaterialColor accentColor;

  /// Set while the player has left and can still come back.
  final DateTime? rejoinDeadline;

  const PlayerScoreCard({
    super.key,
    required this.player,
    required this.label,
    this.isCurrentTurn = false,
    this.targetScore = 50,
    this.accentColor = Colors.green,
    this.rejoinDeadline,
  });

  static const _greyscale = ColorFilter.matrix(<double>[
    0.2126, 0.7152, 0.0722, 0, 0, //
    0.2126, 0.7152, 0.0722, 0, 0, //
    0.2126, 0.7152, 0.0722, 0, 0, //
    0, 0, 0, 1, 0, //
  ]);

  @override
  Widget build(BuildContext context) {
    final deadline = rejoinDeadline;
    final isOut = player?.isEliminated ?? false;
    if (deadline == null && !isOut) return _buildCard(context);

    return Stack(
      children: [
        ExcludeSemantics(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: ImageFiltered(
              imageFilter: ImageFilter.blur(sigmaX: 3, sigmaY: 3),
              child: ColorFiltered(
                colorFilter: _greyscale,
                child: _buildCard(context),
              ),
            ),
          ),
        ),
        Positioned.fill(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              color: Colors.black.withAlpha(140),
              borderRadius: BorderRadius.circular(10),
            ),
            child: isOut
                ? Center(
                    child: Text(
                      S.playerIsOut(label),
                      style: _overlayStyle,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  )
                : _WaitingForPlayer(deadline: deadline!, name: label),
          ),
        ),
      ],
    );
  }

  Widget _buildCard(BuildContext context) {
    final score = player?.score ?? 0;
    final progress = (score / targetScore).clamp(0.0, 1.0);

    // Dark in dark mode too: the bar behind it is always light
    const textStyle = TextStyle(
      fontSize: 15,
      fontWeight: FontWeight.bold,
      color: Colors.black87,
      height: 1.2,
    );

    return Container(
      height: height,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: accentColor.shade100,
        borderRadius: BorderRadius.circular(10),
      ),
      // In front, so the fill does not cover it
      foregroundDecoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isCurrentTurn ? accentColor.shade800 : Colors.transparent,
          width: 2,
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Points so far, filling up from the left
          AnimatedFractionallySizedBox(
            duration: const Duration(milliseconds: 500),
            curve: Curves.easeOut,
            alignment: Alignment.centerLeft,
            widthFactor: progress,
            heightFactor: 1,
            child: ColoredBox(color: accentColor.shade400),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                // Turn indicator dot
                if (isCurrentTurn)
                  Container(
                    width: 6,
                    height: 6,
                    margin: const EdgeInsets.only(right: 6),
                    decoration: BoxDecoration(
                      color: accentColor.shade900,
                      shape: BoxShape.circle,
                    ),
                  ),
                Expanded(
                  child: Text(
                    label,
                    style: textStyle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
                Text('$score/$targetScore', style: textStyle),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

const _overlayStyle = TextStyle(
  color: Colors.white,
  fontSize: 13,
  fontWeight: FontWeight.bold,
  height: 1.2,
);

/// "Waiting for player" and the seconds they have left to come back.
class _WaitingForPlayer extends StatefulWidget {
  final DateTime deadline;
  final String name;

  const _WaitingForPlayer({required this.deadline, required this.name});

  @override
  State<_WaitingForPlayer> createState() => _WaitingForPlayerState();
}

class _WaitingForPlayerState extends State<_WaitingForPlayer> {
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(
      const Duration(milliseconds: 500),
      (_) => setState(() {}),
    );
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Row(
            children: [
              Flexible(
                child: Text(
                  S.waitingForAwayPlayer,
                  style: _overlayStyle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  widget.name,
                  style: _overlayStyle.copyWith(fontWeight: FontWeight.normal),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 6),
        Text(
          '${secondsUntil(widget.deadline)}',
          style: _overlayStyle.copyWith(fontSize: 18),
        ),
      ],
    );
  }
}
