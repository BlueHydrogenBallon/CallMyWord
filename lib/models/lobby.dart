import 'package:cloud_firestore/cloud_firestore.dart';

/// Lobby status enum
enum LobbyStatus {
  waiting,
  starting,
  started,
  cancelled;

  static LobbyStatus fromString(String value) {
    return LobbyStatus.values.firstWhere(
      (e) => e.name == value,
      orElse: () => LobbyStatus.waiting,
    );
  }
}

/// A friend's answer to a party invitation
enum PartyInviteStatus {
  pending,
  accepted,
  declined,
  expired, // Did not answer in time
  left; // Accepted, then left before the game started

  static PartyInviteStatus fromString(String? value) =>
      PartyInviteStatus.values.firstWhere(
        (e) => e.name == value,
        orElse: () => PartyInviteStatus.pending,
      );
}

/// A friend invited to a party
class PartyInvite {
  final String playerId;
  final String name;
  final PartyInviteStatus status;

  const PartyInvite({
    required this.playerId,
    required this.name,
    required this.status,
  });
}

/// Why a party was cancelled
enum PartyCancelReason {
  hostCancelled,
  notEnoughPlayers;

  static PartyCancelReason? fromString(String? value) => switch (value) {
        'host_cancelled' => PartyCancelReason.hostCancelled,
        'not_enough_players' => PartyCancelReason.notEnoughPlayers,
        _ => null,
      };
}

/// Lobby model stored in Firestore /lobbies/{lobbyId}
class Lobby {
  final String id;
  final String hostId;
  final String hostDisplayName;
  final List<String> playerIds;
  final Map<String, String> playerNames;
  final int playerCount;
  final int minPlayers;
  final int maxPlayers;
  final LobbyStatus status;
  final String? gameId;
  // Party only: everyone invited, in the order they were invited
  final List<PartyInvite> invites;
  final PartyCancelReason? cancelReason;
  final DateTime createdAt;
  final DateTime updatedAt;

  const Lobby({
    required this.id,
    required this.hostId,
    required this.hostDisplayName,
    required this.playerIds,
    required this.playerNames,
    required this.playerCount,
    this.minPlayers = 2,
    this.maxPlayers = 2,
    this.status = LobbyStatus.waiting,
    this.gameId,
    this.invites = const [],
    this.cancelReason,
    required this.createdAt,
    required this.updatedAt,
  });

  factory Lobby.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    final invites = data['invites'] as Map<String, dynamic>? ?? {};
    return Lobby(
      id: doc.id,
      hostId: data['hostId'] ?? '',
      hostDisplayName: data['hostDisplayName'] ?? 'Unknown',
      playerIds: List<String>.from(data['playerIds'] ?? []),
      playerNames: Map<String, String>.from(data['playerNames'] ?? {}),
      playerCount: data['playerCount'] ?? 0,
      minPlayers: data['minPlayers'] ?? 2,
      maxPlayers: data['maxPlayers'] ?? 2,
      status: LobbyStatus.fromString(data['status'] ?? 'waiting'),
      gameId: data['gameId'],
      invites: [
        for (final id in List<String>.from(data['invitedIds'] ?? []))
          if (invites[id] case final Map<String, dynamic> invite)
            PartyInvite(
              playerId: id,
              name: invite['name'] as String? ?? 'Player',
              status: PartyInviteStatus.fromString(invite['status'] as String?),
            ),
      ],
      cancelReason: PartyCancelReason.fromString(data['cancelReason'] as String?),
      createdAt: (data['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      updatedAt: (data['updatedAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }

  /// Check if lobby is full
  bool get isFull => playerCount >= maxPlayers;

  /// Check if lobby can start
  bool get canStart => playerCount >= minPlayers;

  /// Check if lobby is waiting for players
  bool get isWaiting => status == LobbyStatus.waiting;

  /// Check if game has started
  bool get hasStarted => status == LobbyStatus.started && gameId != null;
}
