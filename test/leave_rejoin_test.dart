import 'package:call_my_word/models/player.dart';
import 'package:call_my_word/services/game_presence_service.dart';
import 'package:call_my_word/widgets/player_score_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> pumpCard(
    WidgetTester tester, {
    DateTime? rejoinDeadline,
    bool isEliminated = false,
  }) {
    return tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: 170, // Narrow phone, two boxes per row
            child: PlayerScoreCard(
              player: Player(
                id: 'k',
                displayName: 'Kostas',
                score: 1,
                isEliminated: isEliminated,
              ),
              label: 'Kostas',
              targetScore: 5, // The test font is too wide for longer scores
              rejoinDeadline: rejoinDeadline,
            ),
          ),
        ),
      ),
    ));
  }

  testWidgets('a present player has a normal box', (tester) async {
    await pumpCard(tester);
    expect(find.byType(ImageFiltered), findsNothing);
    expect(find.text('Waiting for player'), findsNothing);
  });

  testWidgets('an away player has a blurred box with a countdown',
      (tester) async {
    await pumpCard(
      tester,
      rejoinDeadline: DateTime.now().add(const Duration(seconds: 30)),
    );
    expect(find.byType(ImageFiltered), findsOneWidget);
    expect(find.byType(ColorFiltered), findsOneWidget);
    expect(find.text('Waiting for player'), findsOneWidget);
    expect(find.text('30'), findsOneWidget);

    // Back in the game
    await pumpCard(tester);
    expect(find.byType(ImageFiltered), findsNothing);
  });

  testWidgets('a player who is out has no countdown', (tester) async {
    await pumpCard(tester, isEliminated: true);
    expect(find.text('Kostas is out'), findsOneWidget);
    expect(find.text('Waiting for player'), findsNothing);
  });

  test('only players whose heartbeat stopped are missing', () {
    final start = DateTime(2026);
    DateTime at(int s) => start.add(Duration(seconds: s));
    final tracker = SilenceTracker()
      ..seen('gone', 1, at(0))
      ..seen('here', 1, at(0))
      ..seen('gone', 1, at(12)) // Same value again is not a heartbeat
      ..seen('here', 2, at(12));

    expect(tracker.missing(at(14)), isEmpty);
    expect(tracker.missing(at(15)), ['gone']);
  });
}
