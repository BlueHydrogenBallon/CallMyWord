import 'dart:async';

import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// How often a player tells the others they are still in the game.
const kHeartbeatInterval = Duration(seconds: 2);

/// Silence after which a player is reported as missing. The server decides.
/// Matches HEARTBEAT_TIMEOUT_MS in functions/src/utils/away.ts.
const kHeartbeatTimeout = Duration(seconds: 15);

final gamePresenceServiceProvider = Provider<GamePresenceService>((ref) {
  return GamePresenceService(FirebaseDatabase.instance);
});

/// Creates "still here" signals for players in a game.
class GamePresenceService {
  final FirebaseDatabase _database;

  GamePresenceService(this._database);

  GameHeartbeat join(String gameId, String userId) =>
      GameHeartbeat._(_database.ref('gamePresence/$gameId'), userId);
}

/// Sends this player's heartbeat and notices when others go silent.
class GameHeartbeat {
  final DatabaseReference _gameRef;
  final String _userId;
  Timer? _timer;
  StreamSubscription<DatabaseEvent>? _subscription;
  bool _disposed = false;

  final _silence = SilenceTracker();

  GameHeartbeat._(this._gameRef, this._userId);

  /// Start, or resume after [pause].
  void start() {
    if (_disposed || _timer != null) return;
    // Time spent in the background says nothing about the other players
    _silence.reset();
    _timer = Timer.periodic(kHeartbeatInterval, (_) => _beat());
    _beat();
  }

  /// Stop sending, so the others can tell this player is not looking.
  /// The last one goes out now, so the silence is counted from this moment.
  void pause() {
    if (_timer != null && !_disposed) _beat();
    _timer?.cancel();
    _timer = null;
  }

  /// Players whose heartbeat stopped long enough ago to report them.
  Iterable<String> get missingPlayers =>
      _timer == null ? const [] : _silence.missing(DateTime.now());

  Future<void> _beat() async {
    try {
      await _gameRef.child(_userId).set({'lastSeen': ServerValue.timestamp});
      // Reading the others is only allowed once our own heartbeat is there
      if (!_disposed) _subscription ??= _listen();
    } catch (e) {
      debugPrint('Game heartbeat failed: $e');
    }
  }

  StreamSubscription<DatabaseEvent> _listen() {
    return _gameRef.onValue.listen(
      (event) {
        final seen = event.snapshot.value;
        if (seen is! Map) return;
        seen.forEach((id, value) {
          if (id != _userId && value is Map) {
            _silence.seen('$id', value['lastSeen'], DateTime.now());
          }
        });
      },
      onError: (Object e) {
        debugPrint('Game heartbeat listener failed: $e');
        _subscription = null; // Try again on the next beat
      },
    );
  }

  /// Stop for good. [gameOver] also removes this player's heartbeat.
  void dispose({bool gameOver = false}) {
    _disposed = true;
    pause();
    _subscription?.cancel();
    _subscription = null;
    if (gameOver) {
      _gameRef.child(_userId).remove().catchError((_) {});
    }
  }
}

/// Tracks when each player's heartbeat last changed, by this device's clock,
/// so a difference between device and server clocks doesn't matter.
@visibleForTesting
class SilenceTracker {
  final _lastValue = <String, Object?>{};
  final _changedAt = <String, DateTime>{};

  void seen(String playerId, Object? lastSeen, DateTime now) {
    if (_lastValue.containsKey(playerId) && _lastValue[playerId] == lastSeen) {
      return;
    }
    _lastValue[playerId] = lastSeen;
    _changedAt[playerId] = now;
  }

  Iterable<String> missing(DateTime now) => _changedAt.entries
      .where((e) => now.difference(e.value) >= kHeartbeatTimeout)
      .map((e) => e.key)
      .toList();

  void reset() {
    final now = DateTime.now();
    _changedAt.updateAll((_, __) => now);
  }
}
