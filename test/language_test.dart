import 'dart:async';

import 'package:call_my_word/config/app_config.dart';
import 'package:call_my_word/config/app_strings.dart';
import 'package:call_my_word/models/friend_challenge.dart';
import 'package:call_my_word/models/game.dart';
import 'package:call_my_word/models/player.dart';
import 'package:call_my_word/models/user_profile.dart';
import 'package:call_my_word/providers/audio_provider.dart';
import 'package:call_my_word/providers/auth_provider.dart';
import 'package:call_my_word/providers/friend_challenge_provider.dart';
import 'package:call_my_word/providers/game_state_provider.dart';
import 'package:call_my_word/providers/language_provider.dart';
import 'package:call_my_word/screens/game_screen.dart';
import 'package:call_my_word/screens/home_screen.dart';
import 'package:call_my_word/services/friend_challenge_service.dart';
import 'package:call_my_word/services/game_presence_service.dart';
import 'package:call_my_word/services/game_service.dart';
import 'package:call_my_word/services/user_service.dart';
import 'package:call_my_word/widgets/game_keyboard.dart';
import 'package:call_my_word/widgets/incoming_challenge_dialog.dart';
import 'package:call_my_word/widgets/language_menu.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeUser implements User {
  @override
  String get uid => 'petros';
  @override
  bool get isAnonymous => false;
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _FakeGameService implements GameService {
  final games = StreamController<Game?>.broadcast();
  @override
  Stream<Game?> watchGame(String gameId) => games.stream;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeSounds implements SoundEffectsService {
  @override
  dynamic noSuchMethod(Invocation invocation) => Future<void>.value();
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

class _FakeChallengeService implements FriendChallengeService {
  @override
  Stream<FriendChallenge?> watchChallenge(String challengeId) =>
      const Stream.empty();
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Widget _home() => ProviderScope(
      overrides: [
        authStateProvider.overrideWith((ref) => Stream.value(_FakeUser())),
        currentUserProvider.overrideWithValue(null),
        currentUserIdProvider.overrideWithValue(null),
        currentUserProfileProvider
            .overrideWith((ref) => Stream.value(UserProfile(
                  id: 'petros',
                  displayName: 'A player with a very long name',
                  createdAt: DateTime.now(),
                  lastActiveAt: DateTime.now(),
                ))),
        incomingChallengesProvider.overrideWith((ref) => Stream.value([])),
        rejoinableGameProvider.overrideWith((ref) => Stream.value(null)),
      ],
      child: const MaterialApp(home: HomeScreen()),
    );

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    appLanguage = AppLanguage.english;
  });
  tearDown(() => appLanguage = AppLanguage.english);

  test('the first language: last choice, then build, then phone, then English',
      () {
    const greekPhone = Locale('el', 'GR');
    expect(initialLanguage(build: '', phoneLocale: greekPhone),
        AppLanguage.greek);
    expect(initialLanguage(build: '', phoneLocale: const Locale('fr')),
        AppLanguage.english);
    expect(initialLanguage(build: 'english', phoneLocale: greekPhone),
        AppLanguage.english);
    expect(
        initialLanguage(
            saved: 'greek', build: 'english', phoneLocale: const Locale('en')),
        AppLanguage.greek);
  });

  test('the choice is remembered', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    await container.read(languageProvider.notifier).select(AppLanguage.greek);

    appLanguage = AppLanguage.english; // As after a restart
    await loadLanguage();
    expect(appLanguage, AppLanguage.greek);
  });

  test('an invitation without a language is English', () {
    expect(_challenge().dictionary, 'english');
  });

  testWidgets('the flag offers the other languages, and switches at once',
      (tester) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_home());
    await tester.pump();
    await tester.pump();
    expect(tester.takeException(), isNull); // It all fits
    expect(find.text('A player with a very long name'), findsOneWidget);
    expect(find.text('New Game'), findsOneWidget);

    final flag = find.byType(LanguageFlag);
    expect(tester.widget<LanguageFlag>(flag).language, AppLanguage.english);
    expect(tester.getSize(flag).height, 15);
    final button = tester.getSize(find.byType(LanguageMenu));
    expect(button.width, greaterThanOrEqualTo(48));
    expect(button.height, greaterThanOrEqualTo(48));

    await tester.tap(find.byType(LanguageMenu));
    await tester.pumpAndSettle();
    expect(find.text('English'), findsNothing);
    await tester.tap(find.text('Ελληνικά'));
    await tester.pumpAndSettle();

    expect(find.text('Νέο Παιχνίδι'), findsOneWidget);
    expect(find.text('Σχετικά'), findsOneWidget);
    expect(find.text('New Game'), findsNothing);
    expect(tester.widget<LanguageFlag>(flag).language, AppLanguage.greek);
    expect(tester.takeException(), isNull);
  });

  testWidgets('an invitation says the language of the game', (tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [
        friendChallengeServiceProvider
            .overrideWithValue(_FakeChallengeService()),
      ],
      child: MaterialApp(
        home: IncomingChallengeDialog(challenge: _challenge('greek')),
      ),
    ));
    expect(find.text('Game in Greek'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  for (final (dictionary, letter, otherLetter) in [
    ('english', 'Q', 'Ψ'),
    ('greek', 'Ψ', 'Q'),
  ]) {
    testWidgets('a game in $dictionary keeps its keyboard in other menus',
        (tester) async {
      tester.view.physicalSize = const Size(1200, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      appLanguage = dictionary == 'english'
          ? AppLanguage.greek
          : AppLanguage.english;
      final service = _FakeGameService();
      addTearDown(service.games.close);
      await tester.pumpWidget(ProviderScope(
        overrides: [
          gameServiceProvider.overrideWithValue(service),
          currentUserIdProvider.overrideWithValue('petros'),
          soundEffectsProvider.overrideWithValue(_FakeSounds()),
          gamePresenceServiceProvider
              .overrideWithValue(_FakePresenceService()),
        ],
        child: const MaterialApp(home: GameScreen(gameId: 'g1')),
      ));
      service.games.add(Game(
        id: 'g1',
        lobbyId: 'l1',
        playerIds: const ['petros', 'giannis'],
        players: {
          for (final id in ['petros', 'giannis'])
            id: Player(id: id, displayName: id),
        },
        status: GameStatus.inProgress,
        settings: GameSettings(dictionary: dictionary),
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      ));
      await tester.pump();
      await tester.pump();

      Finder key(String text) => find.descendant(
          of: find.byType(GameKeyboard), matching: find.text(text));
      expect(key(letter), findsOneWidget);
      expect(key(otherLetter), findsNothing);
      expect(find.text(S.yourTurn), findsWidgets);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 3));
    });
  }

  test('points and example words follow the game, not the menus', () {
    expect(calculateWordPoints('ΨΑΡΙ', 'greek'), 14);
    expect(calculateWordPoints('QUIZ', 'english'), 22);
    expect(S.wordHintCallWord('greek'), 'e.g., ΑΛΟΓΟ');
  });
}

FriendChallenge _challenge([String? dictionary]) => FriendChallenge(
      id: 'c1',
      challengerId: 'giannis',
      challengerName: 'Giannis',
      challengedId: 'petros',
      challengedName: 'Petros',
      status: ChallengeStatus.pending,
      dictionary: dictionary ?? 'english',
      createdAt: DateTime.now(),
      expiresAt: DateTime.now().add(const Duration(minutes: 1)),
    );
