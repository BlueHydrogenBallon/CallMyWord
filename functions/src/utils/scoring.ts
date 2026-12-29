/**
 * Scrabble-style letter point values
 */
const LETTER_POINTS: Record<string, number> = {
  A: 1, B: 3, C: 3, D: 2, E: 1,
  F: 4, G: 2, H: 4, I: 1, J: 8,
  K: 5, L: 1, M: 3, N: 1, O: 1,
  P: 3, Q: 10, R: 1, S: 1, T: 1,
  U: 1, V: 4, W: 4, X: 8, Y: 4,
  Z: 10,
};

/**
 * Greek Scrabble-style letter point values
 */
const GREEK_LETTER_POINTS: Record<string, number> = {
  "Α": 1, "Β": 8, "Γ": 4, "Δ": 4, "Ε": 1,
  "Ζ": 10, "Η": 1, "Θ": 10, "Ι": 1, "Κ": 2,
  "Λ": 3, "Μ": 3, "Ν": 1, "Ξ": 10, "Ο": 1,
  "Π": 2, "Ρ": 2, "Σ": 1, "Τ": 1, "Υ": 2,
  "Φ": 8, "Χ": 8, "Ψ": 10, "Ω": 3,
};

/**
 * Get the point value for a single letter
 */
export function getLetterPoints(letter: string, dictionary = "english"): number {
  if (dictionary === "greek") {
    return GREEK_LETTER_POINTS[letter.toUpperCase()] || 0;
  }
  return LETTER_POINTS[letter.toUpperCase()] || 0;
}

/**
 * Calculate the word pot (sum of all letter points)
 */
export function calculateWordPot(word: string, dictionary = "english"): number {
  let total = 0;
  for (const letter of word.toUpperCase()) {
    total += getLetterPoints(letter, dictionary);
  }
  return total;
}

/**
 * Bluff bonus: 30% of the word pot, rounded down, with a minimum of 2.
 * Also what each opponent gets when a player's turn runs out.
 */
export function calculateBluffBonus(wordPot: number): number {
  return Math.max(2, Math.floor(wordPot * 0.3));
}

export interface ScoringResult {
  winnerId: string;
  winnerName: string;
  wordPot: number;
  wordBonus: number | null;
  bluffBonus: number | null;
  totalAwarded: number;
  breakdown: string;
}

/**
 * Calculate scoring when defender successfully proves their word
 * Defender gets: Word Pot + Word Bonus
 */
export function calculateDefenderWinScore(
  wordFragment: string,
  claimedWord: string,
  defenderId: string,
  defenderName: string,
  dictionary = "english"
): ScoringResult {
  const wordPot = calculateWordPot(wordFragment, dictionary);
  const wordBonus = calculateWordPot(claimedWord, dictionary) - wordPot;
  const totalAwarded = wordPot + wordBonus;

  return {
    winnerId: defenderId,
    winnerName: defenderName,
    wordPot,
    wordBonus,
    bluffBonus: null,
    totalAwarded,
    breakdown: `Word Pot (${wordPot}) + Word Bonus (${wordBonus}) = ${totalAwarded}`,
  };
}

/**
 * Calculate scoring when challenger catches a bluff
 * Challenger gets: Bluff Bonus = max(2, floor(wordPot * 0.3))
 */
export function calculateChallengerWinScore(
  wordFragment: string,
  challengerId: string,
  challengerName: string,
  dictionary = "english"
): ScoringResult {
  const wordPot = calculateWordPot(wordFragment, dictionary);
  const bluffBonus = calculateBluffBonus(wordPot);

  return {
    winnerId: challengerId,
    winnerName: challengerName,
    wordPot,
    wordBonus: null,
    bluffBonus,
    totalAwarded: bluffBonus,
    breakdown: `Bluff Bonus = max(2, floor(${wordPot} × 0.3)) = ${bluffBonus}`,
  };
}

/**
 * Whether a valid continuation beats the called word: it has to be worth more
 * points, so a tie goes to the caller. An invalid called word always loses.
 */
export function continuationBeatsCall(
  continuationWord: string,
  calledWord: string,
  isCalledWordValid: boolean,
  dictionary = "english"
): boolean {
  return (
    !isCalledWordValid ||
    calculateWordPot(continuationWord, dictionary) >
      calculateWordPot(calledWord, dictionary)
  );
}

/**
 * Check if any player has reached the target score. If several did, the highest
 * score wins. A tie goes to whoever is next in turn order after `loserId`, the
 * player who lost the round or ran out of time.
 */
export function checkForWinner(
  players: Record<string, { score: number; displayName: string }>,
  targetScore: number,
  playerIds: string[],
  loserId: string
): { hasWinner: boolean; winnerId: string | null; winnerName: string | null } {
  const start = playerIds.indexOf(loserId) + 1;
  const inTurnOrder = [...playerIds.slice(start), ...playerIds.slice(0, start)];

  let winnerId: string | null = null;
  for (const id of inTurnOrder) {
    if (!players[id] || players[id].score < targetScore) continue;
    if (winnerId === null || players[id].score > players[winnerId].score) {
      winnerId = id;
    }
  }

  return {
    hasWinner: winnerId !== null,
    winnerId,
    winnerName: winnerId && players[winnerId].displayName,
  };
}
