import 'dart:async';

import 'package:call_my_word/models/game.dart';
import 'package:call_my_word/models/player.dart';
import 'package:call_my_word/providers/audio_provider.dart';
import 'package:call_my_word/providers/auth_provider.dart';
import 'package:call_my_word/providers/game_state_provider.dart';
import 'package:call_my_word/screens/game_screen.dart';
import 'package:call_my_word/services/game_presence_service.dart';
import 'package:call_my_word/services/game_service.dart';
import 'package:call_my_word/widgets/player_score_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeGameService implements GameService {
  final games = StreamController<Game?>.broadcast();
  int responseTimeoutClaims = 0;

  @override
  Future<void> claimResponseTimeout(String gameId) async {
    responseTimeoutClaims++;
  }

  @override
  Stream<Game?> watchGame(String gameId) => games.stream;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeSounds implements SoundEffectsService {
  bool isTicking = false;

  @override
  Future<void> play(SoundEffect effect) async {}

  @override
  Future<void> startClockSound() async => isTicking = true;

  @override
  Future<void> stopClockSound() async => isTicking = false;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakePresenceService implements GamePresenceService {
  @override
  GameHeartbeat join(String gameId, String userId) => _FakeHeartbeat();
}

class _FakeHeartbeat implements GameHeartbeat {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      invocation.memberName == #missingPlayers ? const <String>[] : null;
}

/// It is Giannis's turn, after [rounds] rounds that Kostas won.
Game _game({
  int rounds = 0,
  PendingChallenge? challenge,
  Map<String, DateTime> away = const {},
  int turn = 0,
  int? secondsLeft,
  Map<String, int> rejoinMsLeft = const {},
  TurnTimeout? timeout,
  String currentWord = '',
  LastAction? lastAction,
}) =>
    Game(
      id: 'g1',
      lobbyId: 'l1',
      playerIds: const ['giannis', 'kostas', 'petros'],
      players: {
        for (final id in ['giannis', 'kostas', 'petros'])
          id: Player(id: id, displayName: id),
      },
      status: challenge == null
          ? GameStatus.inProgress
          : GameStatus.challengePending,
      pendingChallenge: challenge,
      awayPlayers: away,
      currentPlayerIndex: turn,
      turnDeadline: secondsLeft == null
          ? null
          : DateTime.now().add(Duration(seconds: secondsLeft)),
      rejoinMsLeft: rejoinMsLeft,
      lastTurnTimeout: timeout,
      currentWord: currentWord,
      lastAction: lastAction,
      settings: const GameSettings(),
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
      challengeHistory: [
        for (var i = 0; i < rounds; i++)
          ChallengeHistoryEntry(
            wordFragment: 'COMQ',
            wasWordValid: false,
            winnerId: 'kostas',
            winnerName: 'kostas',
            pointsAwarded: 3,
            timestamp: DateTime.now(),
          ),
      ],
    );

void main() {
  // The home screen only offers to rejoin once the game screen has closed
  testWidgets('closing the game screen cleans up after itself', (tester) async {
    final container = ProviderContainer(overrides: [
      gameServiceProvider.overrideWithValue(_FakeGameService()),
      currentUserIdProvider.overrideWithValue(null),
    ]);
    addTearDown(container.dispose);
    Widget app(Widget home) => UncontrolledProviderScope(
          container: container,
          child: MaterialApp(home: home),
        );

    await tester.pumpWidget(app(const GameScreen(gameId: 'g1')));
    await tester.pump();
    expect(container.read(isInActiveGameProvider), isTrue);

    await tester.pumpWidget(app(const SizedBox()));
    await tester.pump(const Duration(seconds: 3)); // No timer left running
    expect(tester.takeException(), isNull);
    expect(container.read(isInActiveGameProvider), isFalse);
  });

  testWidgets('rejoining does not show the result of an old round',
      (tester) async {
    // Tall enough for the test font
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final service = _FakeGameService();
    addTearDown(service.games.close);

    await tester.pumpWidget(ProviderScope(
      overrides: [
        gameServiceProvider.overrideWithValue(service),
        gamePresenceServiceProvider.overrideWithValue(_FakePresenceService()),
        currentUserIdProvider.overrideWithValue('petros'),
      ],
      child: const MaterialApp(home: GameScreen(gameId: 'g1')),
    ));

    service.games.add(_game(rounds: 1));
    await tester.pump();
    // The history list's scrollbar has no controller, which debug builds report
    expect('${tester.takeException()}', contains('ScrollController'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('POT LOST'), findsNothing);

    // A round that ends while we are here is shown
    service.games.add(_game(rounds: 2));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('POT LOST'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 20)); // No timer left running
  });

  testWidgets('a player who ran out of time is told, and plays on',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final service = _FakeGameService();
    addTearDown(service.games.close);

    await tester.pumpWidget(ProviderScope(
      overrides: [
        gameServiceProvider.overrideWithValue(service),
        gamePresenceServiceProvider.overrideWithValue(_FakePresenceService()),
        currentUserIdProvider.overrideWithValue('petros'),
      ],
      child: const MaterialApp(home: GameScreen(gameId: 'g1')),
    ));
    service.games.add(_game());
    await tester.pump();
    expect(find.text("Opponent's turn"), findsOneWidget);

    service.games.add(_game(
      rejoinMsLeft: {'petros': 20000},
      timeout: TurnTimeout(
        playerId: 'petros',
        playerName: 'petros',
        timestamp: DateTime.now(),
      ),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Time ran out! You lost your turn.'), findsOneWidget);

    // Leaving now: only what is left of the 30 seconds
    await tester.tap(find.byIcon(Icons.close));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.textContaining('You will have 20 seconds'), findsOneWidget);
    expect(find.textContaining('You will lose your turn'), findsNothing);

    // The dialog opened on your own turn
    await tester.tap(find.text('Stay'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    service.games.add(_game(turn: 2, rejoinMsLeft: {'petros': 20000}));
    await tester.pump();
    await tester.tap(find.byIcon(Icons.close));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.textContaining('You will lose your turn'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 20));
  });

  test('nobody can challenge their own letter', () {
    final game = _game(
      currentWord: 'COMP',
      lastAction: LastAction(
        playerId: 'giannis',
        playerName: 'giannis',
        type: 'add_letter',
        letter: 'P',
        previousWord: 'COM',
        resultingWord: 'COMP',
        timestamp: DateTime.now(),
      ),
    );
    expect(game.canChallenge('giannis'), isFalse);
    expect(game.canChallenge('kostas'), isTrue);
    expect(_game(currentWord: 'C').canChallenge('kostas'), isFalse);
  });

  testWidgets('an unanswered challenge is settled when its time is up',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final service = _FakeGameService();
    addTearDown(service.games.close);
    PendingChallenge challenge(int seconds) => PendingChallenge(
          challengerId: 'giannis',
          challengerName: 'giannis',
          challengedPlayerId: 'kostas',
          challengedPlayerName: 'kostas',
          wordFragment: 'COMQ',
          responseDeadline: DateTime.now().add(Duration(seconds: seconds)),
          createdAt: DateTime.now(),
          otherPlayerIds: const ['petros'],
        );

    await tester.pumpWidget(ProviderScope(
      overrides: [
        gameServiceProvider.overrideWithValue(service),
        gamePresenceServiceProvider.overrideWithValue(_FakePresenceService()),
        currentUserIdProvider.overrideWithValue('petros'),
      ],
      child: const MaterialApp(home: GameScreen(gameId: 'g1')),
    ));

    service.games.add(_game(challenge: challenge(10)));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(service.responseTimeoutClaims, 0);

    // On hold while the challenged player is away
    final later = DateTime.now().add(const Duration(seconds: 20));
    service.games.add(_game(challenge: challenge(-2), away: {'kostas': later}));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(service.responseTimeoutClaims, 0);

    service.games.add(_game(challenge: challenge(-2)));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(service.responseTimeoutClaims, 1);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('the clock ticks for the end of your own turn', (tester) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final service = _FakeGameService();
    addTearDown(service.games.close);
    final sounds = _FakeSounds();

    await tester.pumpWidget(ProviderScope(
      overrides: [
        gameServiceProvider.overrideWithValue(service),
        gamePresenceServiceProvider.overrideWithValue(_FakePresenceService()),
        soundEffectsProvider.overrideWithValue(sounds),
        currentUserIdProvider.overrideWithValue('giannis'),
      ],
      child: const MaterialApp(home: GameScreen(gameId: 'g1')),
    ));
    Future<bool> ticksWith(Game game) async {
      service.games.add(game);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      return sounds.isTicking;
    }

    expect(await ticksWith(_game(secondsLeft: 30)), isFalse);
    expect(await ticksWith(_game(secondsLeft: 10)), isTrue);
    expect(await ticksWith(_game(turn: 1, secondsLeft: 60)), isFalse);
    expect(await ticksWith(_game(turn: 1, secondsLeft: 10)), isFalse);

    // Closing the screen stops it
    expect(await ticksWith(_game(secondsLeft: 10)), isTrue);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 3));
    expect(sounds.isTicking, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('players are listed in the order they play', (tester) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final service = _FakeGameService();
    addTearDown(service.games.close);

    await tester.pumpWidget(ProviderScope(
      overrides: [
        gameServiceProvider.overrideWithValue(service),
        gamePresenceServiceProvider.overrideWithValue(_FakePresenceService()),
        currentUserIdProvider.overrideWithValue('petros'),
      ],
      child: const MaterialApp(home: GameScreen(gameId: 'g1')),
    ));

    // The same on every turn, wherever this player is in the order
    for (final turn in [0, 1]) {
      service.games.add(_game(turn: turn));
      await tester.pump();
      final bars = tester
          .widgetList<PlayerScoreCard>(find.byType(PlayerScoreCard))
          .toList();
      expect(bars.map((b) => b.label), ['giannis', 'kostas', 'petros']);
      expect(bars.map((b) => b.accentColor),
          [Colors.lightBlue, Colors.lightBlue, Colors.green]);
      expect(bars.indexWhere((b) => b.isCurrentTurn), turn);
    }

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 3));
  });
}
