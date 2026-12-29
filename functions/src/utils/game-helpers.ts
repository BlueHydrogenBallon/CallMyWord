import { Timestamp } from "firebase-admin/firestore";
import { Game, GameSettings, Player } from "../types";

/**
 * Get the previous player index (who made the last move), skipping eliminated players
 */
export function getPreviousPlayerIndex(
  playerIds: string[],
  players: Record<string, Player>,
  currentIndex: number
): number {
  const playerCount = playerIds.length;
  let prevIndex = (currentIndex - 1 + playerCount) % playerCount;

  // Skip eliminated players going backwards
  let attempts = 0;
  while (players[playerIds[prevIndex]].isEliminated && attempts < playerCount) {
    prevIndex = (prevIndex - 1 + playerCount) % playerCount;
    attempts++;
  }

  return prevIndex;
}

/**
 * Calculate the turn deadline based on settings
 */
export function calculateTurnDeadline(
  settings: GameSettings,
  extraMs = 0
): Timestamp | null {
  if (!settings.turnTimeoutSeconds) {
    return null;
  }

  return Timestamp.fromMillis(
    Date.now() + settings.turnTimeoutSeconds * 1000 + extraMs
  );
}

/**
 * Calculate the challenge response deadline
 */
export function calculateChallengeDeadline(settings: GameSettings): Timestamp {
  const deadline = new Date();
  deadline.setSeconds(deadline.getSeconds() + settings.challengeResponseSeconds);
  return Timestamp.fromDate(deadline);
}

/**
 * Count remaining (non-eliminated) players
 */
export function countRemainingPlayers(
  playerIds: string[],
  players: Record<string, Player>
): number {
  return playerIds.filter((id) => !players[id].isEliminated).length;
}

/**
 * Get the ID of the remaining player (for game over scenarios)
 */
export function getRemainingPlayerId(
  playerIds: string[],
  players: Record<string, Player>
): string | null {
  const remaining = playerIds.filter((id) => !players[id].isEliminated);
  return remaining.length === 1 ? remaining[0] : null;
}

/**
 * Default game settings
 */
export function getDefaultGameSettings(dictionary = "english"): GameSettings {
  return {
    dictionary,
    startingLives: 3,
    turnTimeoutSeconds: 60,
    challengeResponseSeconds: 30,
    minWordLength: 4,
    minFragmentToChallenge: 2,
    targetScore: 50,
  };
}

/**
 * Create initial player state
 */
export function createPlayerState(
  displayName: string,
  joinOrder: number,
  startingLives: number
): Player {
  return {
    displayName,
    score: 0,
    lives: startingLives,
    isEliminated: false,
    joinOrder,
  };
}

/**
 * Create a new game from lobby data
 */
export function createGameFromLobby(
  lobbyId: string,
  joinedPlayerIds: string[],
  playerNames: Record<string, string>,
  settings: GameSettings = getDefaultGameSettings()
): Omit<Game, "createdAt" | "updatedAt"> {
  // Build players map
  const players: Record<string, Player> = {};
  joinedPlayerIds.forEach((playerId, index) => {
    players[playerId] = createPlayerState(
      playerNames[playerId],
      index,
      settings.startingLives
    );
  });

  // Randomly select who goes first. The list starts with them, so that the app
  // can show the players in the order they play.
  const first = Math.floor(Math.random() * joinedPlayerIds.length);
  const playerIds = [
    ...joinedPlayerIds.slice(first),
    ...joinedPlayerIds.slice(0, first),
  ];

  return {
    lobbyId,
    playerIds,
    players,
    currentWord: "",
    wordPot: 0,
    currentPlayerIndex: 0,
    turnNumber: 0,
    wordTurnNumber: 1,
    turnDeadline: calculateTurnDeadline(settings),
    status: "in_progress",
    pendingChallenge: null,
    lastAction: null,
    challengeHistory: [],
    pendingWordCall: null,
    wordCallHistory: [],
    winnerId: null,
    winnerName: null,
    endReason: null,
    settings,
  };
}
