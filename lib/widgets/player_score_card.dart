import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';

import '../config/app_strings.dart';
import '../models/game.dart' show secondsUntil;
import '../models/player.dart';

/// Displays a player's score and status - compact version for small screens
class PlayerScoreCard extends StatelessWidget {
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
                      maxLines: 2,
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
    final colorScheme = Theme.of(context).colorScheme;

    final progressColor = accentColor.shade400;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: isCurrentTurn
            ? accentColor.shade50
            : colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(10),
        border: isCurrentTurn
            ? Border.all(color: accentColor.shade400, width: 2)
            : null,
      ),
      child: Row(
        children: [
          // Turn indicator dot
          if (isCurrentTurn)
            Container(
              width: 6,
              height: 6,
              margin: const EdgeInsets.only(right: 6),
              decoration: BoxDecoration(
                color: accentColor.shade500,
                shape: BoxShape.circle,
              ),
            ),
          // Player name
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.bold,
                color: colorScheme.onSurface,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 8),
          // Circular progress with score inside
          SizedBox(
            width: 52,
            height: 52,
            child: Stack(
              alignment: Alignment.center,
              children: [
                SizedBox.expand(
                  child: CircularProgressIndicator(
                    value: progress,
                    strokeWidth: 4,
                    backgroundColor: Colors.grey.shade600,
                    valueColor: AlwaysStoppedAnimation<Color>(progressColor),
                  ),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '$score',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        height: 1,
                      ),
                    ),
                    Text(
                      '/$targetScore',
                      style: TextStyle(
                        fontSize: 16,
                        color: Colors.grey[500],
                        height: 1,
                      ),
                    ),
                  ],
                ),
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
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                S.waitingForAwayPlayer,
                style: _overlayStyle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              Text(
                widget.name,
                style: _overlayStyle.copyWith(
                  fontSize: 11,
                  fontWeight: FontWeight.normal,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
        const SizedBox(width: 6),
        Text(
          '${secondsUntil(widget.deadline)}',
          style: _overlayStyle.copyWith(fontSize: 26),
        ),
      ],
    );
  }
}
