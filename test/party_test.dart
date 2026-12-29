import 'dart:async';

import 'package:call_my_word/models/friend_challenge.dart';
import 'package:call_my_word/models/lobby.dart';
import 'package:call_my_word/providers/party_provider.dart';
import 'package:call_my_word/screens/party_waiting_screen.dart';
import 'package:call_my_word/services/friend_challenge_service.dart';
import 'package:call_my_word/services/party_service.dart';
import 'package:call_my_word/widgets/incoming_challenge_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

Lobby _lobby(
  Map<String, PartyInviteStatus> answers, {
  LobbyStatus status = LobbyStatus.waiting,
  PartyCancelReason? cancelReason,
  String? guestOut,
}) {
  final joined = [
    for (final e in answers.entries)
      if (e.value == PartyInviteStatus.accepted) e.key,
  ];
  return Lobby(
    id: 'l1',
    hostId: 'petros',
    hostDisplayName: 'Petros',
    playerIds: ['petros', ...joined],
    playerNames: {'petros': 'Petros', for (final id in joined) id: id},
    playerCount: 1 + joined.length,
    minPlayers: guestOut == null ? 3 : 2,
    guestOut: guestOut == null
        ? null
        : PartyGuestOut(playerId: guestOut, deadline: DateTime(2026)),
    maxPlayers: 1 + answers.length,
    status: status,
    cancelReason: cancelReason,
    invites: [
      for (final e in answers.entries)
        PartyInvite(playerId: e.key, name: e.key, status: e.value),
    ],
    createdAt: DateTime.now(),
    updatedAt: DateTime.now(),
  );
}

class _FakePartyService implements PartyService {
  final calls = <String>[];

  @override
  Future<String> startPartyGame(String lobbyId) async {
    calls.add('start');
    return 'g1';
  }

  @override
  Future<void> continueParty(String lobbyId) async => calls.add('continue');

  @override
  Future<void> endUndecidedParty(String lobbyId) async => calls.add('end');

  @override
  Future<void> leavePartyLobby(String lobbyId) async => calls.add('leave');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeChallengeService implements FriendChallengeService {
  final challenges = StreamController<FriendChallenge?>.broadcast();

  @override
  Stream<FriendChallenge?> watchChallenge(String challengeId) =>
      challenges.stream;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

FriendChallenge _invite(ChallengeStatus status, {String? cancelReason}) =>
    FriendChallenge(
      id: 'c1',
      challengerId: 'petros',
      challengerName: 'Petros',
      challengedId: 'giannis',
      challengedName: 'Giannis',
      status: status,
      lobbyId: 'l1',
      isParty: true,
      cancelReason: cancelReason,
      createdAt: DateTime.now(),
      expiresAt: DateTime.now().add(const Duration(minutes: 5)),
    );

/// A home screen with a button that opens [screen], like the app's.
Widget _app(List<Override> overrides, Widget Function(BuildContext) screen) =>
    ProviderScope(
      overrides: overrides,
      child: MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(context)
                  .push(MaterialPageRoute(builder: screen)),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );

void main() {
  late _FakePartyService party;
  setUp(() => party = _FakePartyService());

  Future<StreamController<Lobby>> openLobby(
    WidgetTester tester, {
    required bool isHost,
  }) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final lobby = StreamController<Lobby>.broadcast();
    addTearDown(lobby.close);
    await tester.pumpWidget(_app(
      [
        partyLobbyProvider('l1').overrideWith((ref) => lobby.stream),
        partyServiceProvider.overrideWithValue(party),
      ],
      (_) => PartyWaitingScreen(lobbyId: 'l1', isHost: isHost),
    ));
    await tester.tap(find.text('open'));
    await tester.pump();
    return lobby;
  }

  testWidgets('the host sees who accepted and who declined', (tester) async {
    final lobby = await openLobby(tester, isHost: true);

    lobby.add(_lobby({
      'giannis': PartyInviteStatus.declined,
      'kostas': PartyInviteStatus.accepted,
      'maria': PartyInviteStatus.pending,
    }));
    await tester.pump();
    await tester.pump();

    expect(find.text('Declined'), findsOneWidget);
    expect(find.text('Accepted'), findsOneWidget);
    expect(find.text('Waiting for answer...'), findsOneWidget);
    final start = find.widgetWithText(ElevatedButton, 'Need 3 players to start');
    expect(tester.widget<ElevatedButton>(start).onPressed, isNull);

    // Maria accepts: enough to start without Giannis
    lobby.add(_lobby({
      'giannis': PartyInviteStatus.declined,
      'kostas': PartyInviteStatus.accepted,
      'maria': PartyInviteStatus.accepted,
    }));
    await tester.pump();
    await tester.pump();
    final ready = find.widgetWithText(ElevatedButton, 'Start Game (3 players)');
    expect(tester.widget<ElevatedButton>(ready).onPressed, isNotNull);
  });

  const oneLeft = {
    'giannis': PartyInviteStatus.declined,
    'kostas': PartyInviteStatus.accepted,
  };

  testWidgets('after a decline the host can play with the rest',
      (tester) async {
    final lobby = await openLobby(tester, isHost: true);
    lobby.add(_lobby(oneLeft, guestOut: 'giannis'));
    await tester.pump();
    await tester.pump();

    expect(find.text('giannis declined the invite'), findsOneWidget);
    expect(find.text('Return to Home'), findsOneWidget);
    expect(find.text('15'), findsOneWidget);
    await tester.tap(find.text('Play with the rest (2 players)'));
    await tester.pump();
    expect(party.calls, ['start']);
  });

  testWidgets('the host can go on while others have not answered',
      (tester) async {
    final lobby = await openLobby(tester, isHost: true);
    final answers = {...oneLeft, 'maria': PartyInviteStatus.pending};
    lobby.add(_lobby(answers, guestOut: 'giannis'));
    await tester.pump();
    await tester.pump();

    await tester.tap(find.text('Continue with the rest'));
    await tester.pump();
    expect(party.calls, ['continue']);

    lobby.add(_lobby(answers));
    await tester.pump();
    await tester.pump(const Duration(seconds: 20));
    expect(find.text('Return to Home'), findsNothing);
    expect(party.calls, ['continue'], reason: 'the countdown has stopped');
  });

  testWidgets('the host can return everyone home', (tester) async {
    final lobby = await openLobby(tester, isHost: true);
    lobby.add(_lobby(oneLeft, guestOut: 'giannis'));
    await tester.pump();
    await tester.pump();

    await tester.tap(find.text('Return to Home'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(party.calls, ['leave']);
    expect(find.byType(PartyWaitingScreen), findsNothing);
  });

  for (final isHost in [true, false]) {
    testWidgets(
        'the ${isHost ? 'host' : 'guest'} goes home when the time runs out',
        (tester) async {
      final lobby = await openLobby(tester, isHost: isHost);
      lobby.add(_lobby(oneLeft, guestOut: 'giannis'));
      await tester.pump();
      await tester.pump();
      expect(find.text('giannis declined the invite'), findsOneWidget);
      expect(find.text('Return to Home'), isHost ? findsOneWidget : findsNothing);

      for (var i = 0; i < 14; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      expect(find.text('1'), findsOneWidget);
      expect(party.calls, isEmpty);

      await tester.pump(const Duration(seconds: 1));
      expect(party.calls, isHost ? ['end'] : isEmpty);
      if (!isHost) {
        // The host's app did not end it
        for (var i = 0; i < 3; i++) {
          await tester.pump(const Duration(seconds: 1));
        }
        expect(party.calls, ['end']);
      }

      lobby.add(_lobby(
        oneLeft,
        status: LobbyStatus.cancelled,
        cancelReason: PartyCancelReason.noDecision,
      ));
      await tester.pump();
      await tester.pump();
      await tester.pump(); // Start the closing animation
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(PartyWaitingScreen), findsNothing);
      expect(
        find.text('Party cancelled: time to decide ran out'),
        findsOneWidget,
      );
    });
  }

  testWidgets('a guest is told when the host cancels', (tester) async {
    final lobby = await openLobby(tester, isHost: false);
    lobby.add(_lobby({'giannis': PartyInviteStatus.accepted}));
    await tester.pump();
    await tester.pump();

    Lobby cancelled() => _lobby(
          {'giannis': PartyInviteStatus.accepted},
          status: LobbyStatus.cancelled,
          cancelReason: PartyCancelReason.hostCancelled,
        );
    lobby.add(cancelled());
    await tester.pump();
    lobby.add(cancelled()); // A second update must not close the home screen too
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(find.byType(PartyWaitingScreen), findsNothing);
    expect(find.text('open'), findsOneWidget);
    expect(find.text('Petros cancelled the party'), findsOneWidget);
  });

  testWidgets('everyone is told when too few players accepted', (tester) async {
    final lobby = await openLobby(tester, isHost: true);
    lobby.add(_lobby(
      {'giannis': PartyInviteStatus.declined, 'kostas': PartyInviteStatus.accepted},
      status: LobbyStatus.cancelled,
      cancelReason: PartyCancelReason.notEnoughPlayers,
    ));
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(find.byType(PartyWaitingScreen), findsNothing);
    expect(
      find.text('Party cancelled: not enough players accepted'),
      findsOneWidget,
    );
  });

  testWidgets('an open invitation closes when the host cancels',
      (tester) async {
    final service = _FakeChallengeService();
    addTearDown(service.challenges.close);
    await tester.pumpWidget(_app(
      [friendChallengeServiceProvider.overrideWithValue(service)],
      (_) => const Scaffold(body: SizedBox()),
    ));
    final context = tester.element(find.text('open'));
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) =>
          IncomingChallengeDialog(challenge: _invite(ChallengeStatus.pending)),
    );
    await tester.pump();
    expect(find.byType(IncomingChallengeDialog), findsOneWidget);

    service.challenges.add(_invite(ChallengeStatus.pending));
    await tester.pump();
    expect(find.byType(IncomingChallengeDialog), findsOneWidget);

    service.challenges.add(
      _invite(ChallengeStatus.cancelled, cancelReason: 'host_cancelled'),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(IncomingChallengeDialog), findsNothing);
    expect(find.text('Petros cancelled the party'), findsOneWidget);
  });
}
