import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/game.dart';

/// Result of a challenge response
class ChallengeResult {
  final bool wasWordValid;
  final String? failureReason;
  final String? winnerId;
  final String? winnerName;
  final int totalAwarded;

  const ChallengeResult({
    required this.wasWordValid,
    this.failureReason,
    this.winnerId,
    this.winnerName,
    this.totalAwarded = 0,
  });
}

/// Result of a word call response
class WordCallResult {
  final String responseType;
  final bool wasCalledWordValid;
  final bool? wasContinuationValid;
  final String? winnerId;
  final String? winnerName;
  final int pointsAwarded;

  const WordCallResult({
    required this.responseType,
    required this.wasCalledWordValid,
    this.wasContinuationValid,
    this.winnerId,
    this.winnerName,
    this.pointsAwarded = 0,
  });
}

/// Game service provider
final gameServiceProvider = Provider<GameService>((ref) {
  return GameService(
    FirebaseFirestore.instance,
    FirebaseFunctions.instance,
  );
});

/// Service for game operations
class GameService {
  final FirebaseFirestore _firestore;
  final FirebaseFunctions _functions;

  GameService(this._firestore, this._functions);

  /// Collection reference
  CollectionReference<Map<String, dynamic>> get _gamesCollection =>
      _firestore.collection('games');

  /// Watch a game for real-time updates
  Stream<Game?> watchGame(String gameId) {
    return _gamesCollection.doc(gameId).snapshots().map((doc) {
      if (!doc.exists) return null;
      return Game.fromFirestore(doc);
    });
  }

  /// Get a game by ID
  Future<Game?> getGame(String gameId) async {
    final doc = await _gamesCollection.doc(gameId).get();
    if (!doc.exists) return null;
    return Game.fromFirestore(doc);
  }

  /// Submit a move (add a letter)
  Future<void> submitMove(String gameId, String letter) async {
    final callable = _functions.httpsCallable('submitMove');
    await callable.call<void>({
      'gameId': gameId,
      'letter': letter.toUpperCase(),
    });
  }

  /// Initiate a challenge
  Future<void> initiateChallenge(String gameId) async {
    final callable = _functions.httpsCallable('initiateChallenge');
    await callable.call<void>({
      'gameId': gameId,
    });
  }

  /// Respond to a challenge with a claimed word
  /// Returns the validation result for debugging
  Future<ChallengeResult> respondToChallenge(String gameId, String claimedWord) async {
    final callable = _functions.httpsCallable('respondToChallenge');
    final result = await callable.call<Map<String, dynamic>>({
      'gameId': gameId,
      'claimedWord': claimedWord.toUpperCase(),
    });

    final data = result.data;
    final validationResult = data['validationResult'] as Map<String, dynamic>?;
    final scoringResult = data['scoringResult'] as Map<String, dynamic>?;

    return ChallengeResult(
      wasWordValid: validationResult?['isValid'] as bool? ?? false,
      failureReason: validationResult?['failureReason'] as String?,
      winnerId: scoringResult?['winnerId'] as String?,
      winnerName: scoringResult?['winnerName'] as String?,
      totalAwarded: scoringResult?['totalAwarded'] as int? ?? 0,
    );
  }

  /// Get player's active games
  Stream<List<Game>> watchPlayerGames(String playerId) {
    return _gamesCollection
        .where('playerIds', arrayContains: playerId)
        .where('status', isEqualTo: 'in_progress')
        .snapshots()
        .map((snapshot) {
      return snapshot.docs.map((doc) => Game.fromFirestore(doc)).toList();
    });
  }

  /// Get player's completed games (history)
  Future<List<Game>> getPlayerGameHistory(String playerId, {int limit = 10}) async {
    final snapshot = await _gamesCollection
        .where('playerIds', arrayContains: playerId)
        .where('status', isEqualTo: 'completed')
        .orderBy('updatedAt', descending: true)
        .limit(limit)
        .get();

    return snapshot.docs.map((doc) => Game.fromFirestore(doc)).toList();
  }

  /// Leave a game. The player can rejoin for 30 seconds (less if that is all
  /// that is left on their turn clock), unless they
  /// [decline] to give up their place at once.
  Future<void> abandonGame(String gameId, {bool decline = false}) async {
    final callable = _functions.httpsCallable('abandonGame');
    await callable.call<void>({'gameId': gameId, 'decline': decline});
  }

  /// Come back to a game within the 30 seconds
  Future<void> rejoinGame(String gameId) async {
    final callable = _functions.httpsCallable('rejoinGame');
    await callable.call<void>({'gameId': gameId});
  }

  /// Take out players whose time to come back has run out
  Future<void> resolveAwayPlayers(String gameId) async {
    final callable = _functions.httpsCallable('resolveAwayPlayers');
    await callable.call<void>({'gameId': gameId});
  }

  /// Settle a turn whose time has run out
  Future<void> claimTurnTimeout(String gameId) async {
    final callable = _functions.httpsCallable('claimTurnTimeout');
    await callable.call<void>({'gameId': gameId});
  }

  /// Settle a challenge or word call whose time to respond has run out
  Future<void> claimResponseTimeout(String gameId) async {
    final callable = _functions.httpsCallable('claimResponseTimeout');
    await callable.call<void>({'gameId': gameId});
  }

  /// Report a player whose heartbeat stopped. The server checks it.
  Future<void> reportMissingPlayer(String gameId, String playerId) async {
    final callable = _functions.httpsCallable('reportMissingPlayer');
    await callable.call<void>({'gameId': gameId, 'playerId': playerId});
  }

  /// Watch for a game the current user left but can still rejoin.
  /// Uses playerIds + status query (covered by existing composite index)
  /// to satisfy Firestore security rules, then filters in code.
  Stream<Game?> watchRejoinableGame(String userId) {
    return _gamesCollection
        .where('playerIds', arrayContains: userId)
        .where('status',
            whereIn: ['in_progress', 'challenge_pending', 'word_call_pending'])
        .snapshots()
        .map((snap) {
      for (final doc in snap.docs) {
        final game = Game.fromFirestore(doc);
        final deadline = game.awayPlayers[userId];
        if (deadline != null && deadline.isAfter(DateTime.now())) return game;
      }
      return null;
    });
  }

  /// Vote on an active challenge (multi-player: join or pass)
  Future<void> voteOnChallenge(String gameId, String vote) async {
    final callable = _functions.httpsCallable('voteOnChallenge');
    await callable.call<void>({
      'gameId': gameId,
      'vote': vote,
    });
  }

  /// Call a word (declare the word is complete)
  Future<void> callWord(String gameId, String calledWord) async {
    final callable = _functions.httpsCallable('callWord');
    await callable.call<void>({
      'gameId': gameId,
      'calledWord': calledWord.toUpperCase(),
    });
  }

  /// Respond to a word call
  /// responseType: 'continue', 'challenge', or 'accept'
  Future<WordCallResult> respondToWordCall(
    String gameId,
    String responseType, {
    String? continuationWord,
  }) async {
    final callable = _functions.httpsCallable('respondToWordCall');
    final result = await callable.call<Map<String, dynamic>>({
      'gameId': gameId,
      'responseType': responseType,
      if (continuationWord != null) 'continuationWord': continuationWord.toUpperCase(),
    });

    final data = result.data;

    return WordCallResult(
      responseType: data['responseType'] as String? ?? responseType,
      wasCalledWordValid: data['wasCalledWordValid'] as bool? ?? false,
      wasContinuationValid: data['wasContinuationValid'] as bool?,
      winnerId: data['winnerId'] as String?,
      winnerName: data['winnerName'] as String?,
      pointsAwarded: data['pointsAwarded'] as int? ?? 0,
    );
  }
}
