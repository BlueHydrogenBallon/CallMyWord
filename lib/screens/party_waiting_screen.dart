import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/app_strings.dart';
import '../models/lobby.dart';
import '../providers/party_provider.dart';
import '../services/party_service.dart';
import 'game_screen.dart';

/// Waiting room screen for a multiplayer party lobby
class PartyWaitingScreen extends ConsumerStatefulWidget {
  final String lobbyId;
  final bool isHost;

  const PartyWaitingScreen({
    super.key,
    required this.lobbyId,
    required this.isHost,
  });

  @override
  ConsumerState<PartyWaitingScreen> createState() => _PartyWaitingScreenState();
}

class _PartyWaitingScreenState extends ConsumerState<PartyWaitingScreen> {
  bool _isStarting = false;
  bool _isLeaving = false;
  bool _isEnding = false;
  bool _navigatedToGame = false;
  bool _isClosing = false; // Leaving this screen; never pop it twice

  @override
  Widget build(BuildContext context) {
    final lobbyAsync = ref.watch(partyLobbyProvider(widget.lobbyId));

    return PopScope(
      canPop: false,
      onPopInvoked: (didPop) {
        if (!didPop) {
          _onLeave();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(S.partyLobby),
          automaticallyImplyLeading: false,
        ),
        body: lobbyAsync.when(
          data: (lobby) {
            // Navigate to game when started
            if (lobby.hasStarted && lobby.gameId != null && !_navigatedToGame) {
              _navigatedToGame = true;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                Navigator.of(context).pushReplacement(
                  MaterialPageRoute(
                    builder: (context) => GameScreen(gameId: lobby.gameId!),
                  ),
                );
              });
              return Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const CircularProgressIndicator(),
                    const SizedBox(height: 16),
                    Text(S.gameStarting),
                  ],
                ),
              );
            }

            // Lobby was cancelled, by the host or for lack of players
            if (lobby.status == LobbyStatus.cancelled) {
              _closeCancelled(lobby);
              return Center(child: Text(S.partyCancelledTitle));
            }

            return _buildLobbyContent(lobby);
          },
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.error_outline, size: 48, color: Colors.red),
                const SizedBox(height: 16),
                Text(S.errorMsg(error.toString())),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(S.goBack),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLobbyContent(Lobby lobby) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            // Player count header
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.primaryContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.people),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      S.playersJoined(lobby.playerCount, lobby.minPlayers),
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 24),

            // The host, then everyone invited and their answer
            Expanded(
              child: ListView(
                children: [
                  _buildPlayerCard(
                    name: lobby.hostDisplayName,
                    status: PartyInviteStatus.accepted,
                    isHost: true,
                  ),
                  if (lobby.invites.isNotEmpty)
                    for (final invite in lobby.invites)
                      _buildPlayerCard(name: invite.name, status: invite.status)
                  else
                    // Lobbies created before invitations were tracked
                    for (final id in lobby.playerIds.where((id) => id != lobby.hostId))
                      _buildPlayerCard(
                        name: lobby.playerNames[id] ?? 'Player',
                        status: PartyInviteStatus.accepted,
                      ),
                ],
              ),
            ),

            const SizedBox(height: 16),

            // Action buttons
            if (lobby.guestOut case final guestOut?) ...[
              _GuestOutPanel(
                key: ValueKey(guestOut.deadline), // Restart for each guest
                lobby: lobby,
                guestOut: guestOut,
                isHost: widget.isHost,
                isBusy: _isStarting || _isLeaving,
                onPlay: lobby.canStart && !lobby.hasPendingInvites
                    ? _onStart
                    : _onContinue,
                onReturnHome: _onLeave,
                onTimeUp: _onDecisionTimeUp,
              ),
            ] else if (widget.isHost) ...[
              // Host: Start Game button
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: lobby.canStart && !_isStarting ? _onStart : null,
                  child: _isStarting
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(lobby.canStart
                          ? S.startGame(lobby.playerCount)
                          : S.needPlayersToStart(lobby.minPlayers)),
                ),
              ),
            ] else ...[
              // Guest: waiting message
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    const SizedBox(width: 12),
                    Text(S.waitingForHostToStart),
                  ],
                ),
              ),
            ],

            // Leave button. While deciding, the host has "Return to Home".
            if (!widget.isHost || lobby.guestOut == null) ...[
              const SizedBox(height: 12),
              TextButton(
                onPressed: _isLeaving ? null : _onLeave,
                child: Text(
                  widget.isHost ? S.cancelParty : S.leaveParty,
                  style: const TextStyle(color: Colors.red),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildPlayerCard({
    required String name,
    required PartyInviteStatus status,
    bool isHost = false,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    final hasJoined = status == PartyInviteStatus.accepted;
    final isOut = !hasJoined && status != PartyInviteStatus.pending;

    final (label, color, Widget trailing) = switch (status) {
      _ when isHost => (
          S.host,
          colorScheme.primary,
          const Icon(Icons.check_circle, color: Colors.green),
        ),
      PartyInviteStatus.accepted => (
          S.inviteAccepted,
          Colors.green,
          const Icon(Icons.check_circle, color: Colors.green),
        ),
      PartyInviteStatus.pending => (
          S.invitePending,
          Colors.grey,
          const SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      PartyInviteStatus.declined => (
          S.inviteDeclined,
          Colors.red,
          const Icon(Icons.cancel, color: Colors.red),
        ),
      PartyInviteStatus.expired => (
          S.inviteExpired,
          Colors.grey,
          const Icon(Icons.timer_off, color: Colors.grey),
        ),
      PartyInviteStatus.left => (
          S.inviteLeft,
          Colors.grey,
          const Icon(Icons.logout, color: Colors.grey),
        ),
    };

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor:
              hasJoined ? colorScheme.primaryContainer : Colors.grey.shade200,
          child: Text(
            name.isNotEmpty ? name[0].toUpperCase() : '?',
            style: TextStyle(
              color: hasJoined ? colorScheme.onPrimaryContainer : Colors.grey,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        title: Text(
          name,
          style: TextStyle(
            fontWeight: FontWeight.w500,
            color: isOut ? Colors.grey : null,
            decoration: isOut ? TextDecoration.lineThrough : null,
          ),
        ),
        subtitle: Text(label, style: TextStyle(color: color, fontSize: 12)),
        trailing: trailing,
      ),
    );
  }

  /// Go back and say why the party ended, once. Not after cancelling it ourselves.
  void _closeCancelled(Lobby lobby) {
    if (_isClosing) return;
    _isClosing = true;
    final message = switch (lobby.cancelReason) {
      PartyCancelReason.notEnoughPlayers => S.partyNotEnoughPlayers,
      PartyCancelReason.noDecision => S.partyNoDecision,
      _ when widget.isHost => S.partyCancelled,
      _ => S.partyCancelledByHost(lobby.hostDisplayName),
    };
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      Navigator.of(context).pop();
      messenger.showSnackBar(SnackBar(content: Text(message)));
    });
  }

  Future<void> _onStart() async {
    if (_isStarting) return;

    setState(() => _isStarting = true);

    try {
      final partyService = ref.read(partyServiceProvider);
      await partyService.startPartyGame(widget.lobbyId);
      // Navigation will happen via the lobby watcher when status changes to 'started'
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(S.errorMsg(e.toString()))),
        );
        setState(() => _isStarting = false);
      }
    }
  }

  /// Go on without the guest who is out, while others have yet to answer.
  Future<void> _onContinue() async {
    if (_isStarting) return;

    setState(() => _isStarting = true);

    try {
      await ref.read(partyServiceProvider).continueParty(widget.lobbyId);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(S.errorMsg(e.toString()))),
        );
      }
    } finally {
      if (mounted) setState(() => _isStarting = false);
    }
  }

  /// The host did not decide in time. The lobby watcher then takes everyone
  /// home. Called again every second until it does, so errors can be ignored.
  Future<void> _onDecisionTimeUp() async {
    if (_isEnding || _isStarting || _isClosing) return;
    _isEnding = true;
    try {
      await ref.read(partyServiceProvider).endUndecidedParty(widget.lobbyId);
    } catch (e) {
      debugPrint('Could not end the party: $e');
    } finally {
      _isEnding = false;
    }
  }

  Future<void> _onLeave() async {
    if (_isLeaving || _isClosing) return;

    setState(() => _isLeaving = true);
    _isClosing = true; // The lobby update this causes must not pop us again

    try {
      final partyService = ref.read(partyServiceProvider);
      await partyService.leavePartyLobby(widget.lobbyId);
      if (mounted) {
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(S.errorMsg(e.toString()))),
        );
        setState(() {
          _isLeaving = false;
          _isClosing = false;
        });
      }
    }
  }
}

/// Says which guest is out. The host chooses to play with the rest or return
/// everyone home, which happens by itself when the countdown reaches zero.
class _GuestOutPanel extends StatefulWidget {
  final Lobby lobby;
  final PartyGuestOut guestOut;
  final bool isHost;
  final bool isBusy;
  final VoidCallback onPlay;
  final VoidCallback onReturnHome;
  final VoidCallback onTimeUp;

  const _GuestOutPanel({
    super.key,
    required this.lobby,
    required this.guestOut,
    required this.isHost,
    required this.isBusy,
    required this.onPlay,
    required this.onReturnHome,
    required this.onTimeUp,
  });

  @override
  State<_GuestOutPanel> createState() => _GuestOutPanelState();
}

class _GuestOutPanelState extends State<_GuestOutPanel> {
  static const _seconds = 15; // Same as the server's

  // Guests' apps only end the party if the host's app has not done it
  static const _guestDelaySeconds = 3;

  // Counted from when we heard of it, as this device's clock may be wrong
  late final Timer _timer;
  int _secondsPassed = 0;

  int get _secondsLeft => (_seconds - _secondsPassed).clamp(0, _seconds);

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      // timer.tick also counts seconds missed while the app was suspended
      setState(() => _secondsPassed = timer.tick);
      if (_secondsPassed >= _seconds + (widget.isHost ? 0 : _guestDelaySeconds)) {
        widget.onTimeUp();
      }
    });
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lobby = widget.lobby;
    final guest = lobby.invites
        .where((invite) => invite.playerId == widget.guestOut.playerId)
        .firstOrNull;
    final name = guest?.name ?? 'Player';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          switch (guest?.status) {
            PartyInviteStatus.declined => S.guestDeclined(name),
            PartyInviteStatus.expired => S.guestDidNotAnswer(name),
            _ => S.guestLeft(name),
          },
          textAlign: TextAlign.center,
          style: Theme.of(context)
              .textTheme
              .titleMedium
              ?.copyWith(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 12),
        if (widget.isHost) ...[
          ElevatedButton(
            onPressed: widget.isBusy ? null : widget.onPlay,
            child: Text(
              lobby.canStart && !lobby.hasPendingInvites
                  ? S.playWithTheRest(lobby.playerCount)
                  : S.waitForTheRest,
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: widget.isBusy ? null : widget.onReturnHome,
                  child: Text(S.returnToHome, textAlign: TextAlign.center),
                ),
              ),
              const SizedBox(width: 12),
              _buildCountdown(),
            ],
          ),
        ] else
          Row(
            children: [
              Expanded(child: Text(S.hostIsDeciding(lobby.hostDisplayName))),
              const SizedBox(width: 12),
              _buildCountdown(),
            ],
          ),
      ],
    );
  }

  Widget _buildCountdown() => SizedBox.square(
        dimension: 44,
        child: Stack(
          fit: StackFit.expand,
          children: [
            CircularProgressIndicator(
              value: _secondsLeft / _seconds,
              strokeWidth: 3,
              color: Colors.red,
              backgroundColor: Colors.grey.shade300,
            ),
            Center(
              child: Text(
                '$_secondsLeft',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      );
}
