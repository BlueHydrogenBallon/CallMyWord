import { Timestamp } from "firebase-admin/firestore";
import { AwayPlayer, Game, Player } from "../types";
import { calculateTurnDeadline } from "./game-helpers";

/**
 * How long a player can be away in total, over the whole game. Leaving, losing
 * contact and running out of time all use it up. Matches kRejoinAllowance in
 * game.dart.
 */
export const REJOIN_ALLOWANCE_MS = 30 * 1000;

/**
 * Losing a turn uses up at least this much of it, so that coming back at once
 * is not a way to stall the game, or to dodge a turn, for free.
 */
export const MIN_LOST_TURN_COST_MS = 10 * 1000;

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

/** What is left of a player's time to come back. */
export function getRejoinMsLeft(game: Game, playerId: string): number {
  return game.rejoinMsLeft?.[playerId] ?? REJOIN_ALLOWANCE_MS;
}

/** Awards no win to players who are out, whatever their score. */
export function withoutEliminated(
  players: Record<string, Player>
): Record<string, Player> {
  return Object.fromEntries(
    Object.entries(players).filter(([, player]) => !player.isEliminated)
  );
}

/** Whether the game waits for a player to come back and take their turn. */
export function isWaiting(game: Game): boolean {
  return (
    game.status === "in_progress" &&
    !game.turnDeadline &&
    isAway(game, game.playerIds[game.currentPlayerIndex])
  );
}

/** Whoever played last before the game had to wait. They don't play twice. */
export function getPlayerBeforeWait(game: Game): string | undefined {
  return isWaiting(game) && game.lastAction?.type === "add_letter"
    ? game.lastAction.playerId
    : undefined;
}

/**
 * Give the turn to the player at `index`, or to the next one who is there:
 * players who are away lose their turn. If that leaves only `justPlayed`, the
 * game waits for the next player who is away, with the turn clock stopped.
 */
export function turnFields(
  game: Game,
  index: number,
  {
    newRound = false,
    justPlayed,
  }: { newRound?: boolean; justPlayed?: string } = {}
): Pick<Game, "currentPlayerIndex" | "turnDeadline"> &
  Pick<Partial<Game>, "awayPlayers"> {
  const candidates = [
    ...game.playerIds.slice(index),
    ...game.playerIds.slice(0, index),
  ].filter((id) => !game.players[id].isEliminated && id !== justPlayed);
  const present = candidates.find((id) => !isAway(game, id));

  if (!present) {
    return {
      currentPlayerIndex: game.playerIds.indexOf(candidates[0]),
      turnDeadline: null,
    };
  }

  const skipped = candidates.slice(0, candidates.indexOf(present));
  return {
    currentPlayerIndex: game.playerIds.indexOf(present),
    turnDeadline: calculateTurnDeadline(
      game.settings,
      newRound ? ROUND_RESULT_MS : 0
    ),
    ...(skipped.length > 0 && {
      awayPlayers: Object.fromEntries(
        Object.entries(game.awayPlayers ?? {}).map(([id, away]) => [
          id,
          skipped.includes(id) ? { ...away, lostTurn: true } : away,
        ])
      ),
    }),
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

/** Game changes for a player leaving, on their turn or not. The others play on. */
export function buildLeaveUpdate(
  game: Game,
  playerId: string,
  nowMs: number,
  { timedOut = false } = {}
): Partial<Game> {
  const msLeft = (deadline: Timestamp | null) =>
    deadline ? Math.max(0, deadline.toMillis() - nowMs) : null;

  const away: AwayPlayer = {
    awaySince: Timestamp.fromMillis(nowMs),
    rejoinDeadline: Timestamp.fromMillis(
      nowMs + getRejoinMsLeft(game, playerId)
    ),
    responseMsLeft: owesResponse(game, playerId)
      ? msLeft(getResponseDeadline(game, playerId))
      : null,
    timedOut,
  };

  const update: Partial<Game> = awayFields({
    ...game.awayPlayers,
    [playerId]: away,
  });
  if (
    game.status === "in_progress" &&
    game.playerIds[game.currentPlayerIndex] === playerId
  ) {
    Object.assign(
      update,
      turnFields({ ...game, ...update }, game.currentPlayerIndex)
    );
  }
  return update;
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

  // The time they were away comes off their allowance
  const allowanceMs = getRejoinMsLeft(game, playerId);
  const awaySinceMs =
    away.awaySince?.toMillis() ?? away.rejoinDeadline.toMillis() - allowanceMs;
  const usedMs = Math.max(
    nowMs - awaySinceMs,
    away.timedOut || away.lostTurn ? MIN_LOST_TURN_COST_MS : 0
  );
  update.rejoinMsLeft = {
    ...game.rejoinMsLeft,
    [playerId]: Math.max(0, allowanceMs - usedMs),
  };

  // The game waited for someone to come back: it is their turn, even if it
  // was waiting for another player
  if (isWaiting(game)) {
    Object.assign(
      update,
      turnFields({ ...game, ...update }, game.currentPlayerIndex, {
        justPlayed: getPlayerBeforeWait(game),
      })
    );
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
