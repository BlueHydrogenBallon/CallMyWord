import { Timestamp } from "firebase-admin/firestore";
import { AwayPlayer, Game, Player } from "../types";
import { calculateTurnDeadline, getNextPlayerIndex } from "./game-helpers";

/**
 * How long a player who left has to come back. Less if they left on their own
 * turn with less than this on the turn clock.
 */
export const REJOIN_WINDOW_MS = 30 * 1000;

/**
 * How long without a heartbeat before a player counts as having left. Matches
 * kHeartbeatTimeout in game_presence_service.dart, which sends one every 2s.
 */
export const HEARTBEAT_TIMEOUT_MS = 15 * 1000;

/**
 * The result of a round covers the screen for this long, so the first turn of
 * the next round starts counting after it (_potCountdown in game_screen.dart).
 */
export const ROUND_RESULT_MS = 15 * 1000;

/** Whether the game is still being played. */
export function isActiveGame(game: Game): boolean {
  return (
    game.status === "in_progress" ||
    game.status === "challenge_pending" ||
    game.status === "word_call_pending"
  );
}

/** Whether a player has left and can still come back. */
export function isAway(game: Game, playerId: string): boolean {
  return Boolean(game.awayPlayers?.[playerId]);
}

/** Players who are not out of the game (they may be away). */
export function getRemainingPlayerIds(game: Game): string[] {
  return game.playerIds.filter((id) => !game.players[id].isEliminated);
}

/** Awards no win to players who are out, whatever their score. */
export function withoutEliminated(
  players: Record<string, Player>
): Record<string, Player> {
  return Object.fromEntries(
    Object.entries(players).filter(([, player]) => !player.isEliminated)
  );
}

/**
 * Give the turn to the player at `index`, or to the next one still in the game.
 * The turn clock does not run while that player is away.
 */
export function turnFields(
  game: Game,
  index: number,
  { newRound = false } = {}
): {
  currentPlayerIndex: number;
  turnDeadline: Timestamp | null;
  turnTimeouts: number;
} {
  const currentPlayerIndex = game.players[game.playerIds[index]].isEliminated
    ? getNextPlayerIndex(game.playerIds, game.players, index)
    : index;

  return {
    currentPlayerIndex,
    turnDeadline: isAway(game, game.playerIds[currentPlayerIndex])
      ? null
      : calculateTurnDeadline(game.settings, newRound ? ROUND_RESULT_MS : 0),
    turnTimeouts: 0,
  };
}

/** Whether a pending challenge or word call still needs something from a player. */
export function owesResponse(game: Game, playerId: string): boolean {
  if (game.status === "word_call_pending" && game.pendingWordCall) {
    const { allResponderIds, responderId, responderVotes } = game.pendingWordCall;
    return (
      (allResponderIds ?? [responderId]).includes(playerId) &&
      !responderVotes?.[playerId]
    );
  }
  if (game.status === "challenge_pending" && game.pendingChallenge) {
    const { challengedPlayerId, otherPlayerIds, otherPlayerVotes } =
      game.pendingChallenge;
    return (
      challengedPlayerId === playerId ||
      (Boolean(otherPlayerIds?.includes(playerId)) &&
        !otherPlayerVotes?.[playerId])
    );
  }
  return false;
}

/**
 * When a player's time to respond runs out, or null while it is on hold
 * because they are away.
 */
export function getResponseDeadline(
  game: Game,
  playerId: string
): Timestamp | null {
  const pending = game.pendingWordCall ?? game.pendingChallenge;
  if (!pending) return null;

  const away = game.awayPlayers?.[playerId];
  // 0 means their time had already run out when they left.
  if (away && away.responseMsLeft !== 0) return null;

  return pending.playerDeadlines?.[playerId] ?? pending.responseDeadline;
}

/** Whether a player's time to respond has run out. */
export function hasResponseExpired(
  game: Game,
  playerId: string,
  nowMs: number,
  graceMs = 0
): boolean {
  const deadline = getResponseDeadline(game, playerId);
  return deadline !== null && deadline.toMillis() + graceMs < nowMs;
}

/** Fields that describe who is away, including the one the scheduler queries. */
export function awayFields(awayPlayers: Record<string, AwayPlayer>): {
  awayPlayers: Record<string, AwayPlayer>;
  nextAwayDeadline: Timestamp | null;
} {
  const deadlines = Object.values(awayPlayers).map((a) => a.rejoinDeadline);
  deadlines.sort((a, b) => a.toMillis() - b.toMillis());
  return { awayPlayers, nextAwayDeadline: deadlines[0] ?? null };
}

/**
 * A new challenge or word call gives everyone their full time to respond,
 * so forget what away players had left on an earlier one.
 */
export function resetAwayResponses(
  game: Game
): Record<string, AwayPlayer> {
  return Object.fromEntries(
    Object.entries(game.awayPlayers ?? {}).map(([id, away]) => [
      id,
      { ...away, responseMsLeft: null },
    ])
  );
}

/** Game changes for a player leaving. The others play on. */
export function buildLeaveUpdate(
  game: Game,
  playerId: string,
  nowMs: number,
  { timedOut = false } = {}
): Partial<Game> {
  const isOnTurn =
    game.status === "in_progress" &&
    game.playerIds[game.currentPlayerIndex] === playerId;

  const msLeft = (deadline: Timestamp | null) =>
    deadline ? Math.max(0, deadline.toMillis() - nowMs) : null;

  // The turn clock keeps running, so they can't have longer to come back
  // than is left on it
  const turnMsLeft = isOnTurn ? msLeft(game.turnDeadline) : null;
  const rejoinMs = Math.min(REJOIN_WINDOW_MS, turnMsLeft ?? REJOIN_WINDOW_MS);

  const away: AwayPlayer = {
    rejoinDeadline: Timestamp.fromMillis(nowMs + rejoinMs),
    responseMsLeft: owesResponse(game, playerId)
      ? msLeft(getResponseDeadline(game, playerId))
      : null,
    timedOut,
  };

  return awayFields({ ...game.awayPlayers, [playerId]: away });
}

/** Game changes for a player coming back in time. */
export function buildRejoinUpdate(
  game: Game,
  playerId: string,
  nowMs: number
): Partial<Game> {
  const { [playerId]: away, ...others } = game.awayPlayers ?? {};
  const update: Partial<Game> = awayFields(others);
  if (!away) return update;

  // On turn: whatever is left on the clock, which ran on while they were away.
  // A turn that reached them while they were away starts now.
  if (
    game.status === "in_progress" &&
    game.playerIds[game.currentPlayerIndex] === playerId &&
    !game.turnDeadline
  ) {
    update.turnDeadline = calculateTurnDeadline(game.settings);
  }

  // Still has to respond: the time they had, or all of it if it started without them.
  if (owesResponse(game, playerId) && away.responseMsLeft !== 0) {
    const responseMs =
      away.responseMsLeft ?? game.settings.challengeResponseSeconds * 1000;
    const extend = <T extends { playerDeadlines?: Record<string, Timestamp> }>(
      pending: T
    ): T => ({
      ...pending,
      playerDeadlines: {
        ...pending.playerDeadlines,
        [playerId]: Timestamp.fromMillis(nowMs + responseMs),
      },
    });
    if (game.status === "word_call_pending" && game.pendingWordCall) {
      update.pendingWordCall = extend(game.pendingWordCall);
    } else if (game.pendingChallenge) {
      update.pendingChallenge = extend(game.pendingChallenge);
    }
  }

  return update;
}
