/**
 * Dictionary service for word validation
 * Supports English and Greek word lists
 */

import { HttpsError } from "firebase-functions/v2/https";
import { ENGLISH_WORDS } from "./words";
import { GREEK_WORDS } from "./words_greek";

const DICTIONARIES = ["english", "greek"];

/**
 * The game language a client asked for. Older app versions don't always send
 * one: those games are English.
 */
export function parseDictionary(value: unknown): string {
  if (value === undefined || value === null) return "english";
  if (typeof value !== "string" || !DICTIONARIES.includes(value)) {
    throw new HttpsError("invalid-argument", "Unknown dictionary");
  }
  return value;
}

/**
 * Check if a word exists in the English dictionary
 */
export function isValidWord(word: string): boolean {
  return ENGLISH_WORDS.has(word.toLowerCase());
}

/**
 * Check if a word exists in the Greek dictionary
 */
export function isValidGreekWord(word: string): boolean {
  return GREEK_WORDS.has(word.toUpperCase());
}

/**
 * Validation result for challenge response
 */
export interface WordValidationResult {
  isValid: boolean;
  failureReason: string | null;
  checks: {
    startsWithFragment: boolean;
    isInDictionary: boolean;
    meetsMinLength: boolean;
    isLongerThanFragment: boolean;
  };
}

/**
 * Validate a claimed word during challenge response
 */
export function validateClaimedWord(
  claimedWord: string,
  fragment: string,
  minWordLength: number,
  dictionary = "english"
): WordValidationResult {
  const word = claimedWord.toUpperCase();
  const frag = fragment.toUpperCase();

  const checks = {
    startsWithFragment: false,
    isInDictionary: false,
    meetsMinLength: false,
    isLongerThanFragment: false,
  };

  // Check 1: Starts with the fragment
  checks.startsWithFragment = word.startsWith(frag);
  if (!checks.startsWithFragment) {
    return {
      isValid: false,
      failureReason: `Word must start with "${fragment}"`,
      checks,
    };
  }

  // Check 2: Longer than fragment
  checks.isLongerThanFragment = word.length > frag.length;
  if (!checks.isLongerThanFragment) {
    return {
      isValid: false,
      failureReason: "Word must be longer than the current letters",
      checks,
    };
  }

  // Check 3: Meets minimum length
  checks.meetsMinLength = word.length >= minWordLength;
  if (!checks.meetsMinLength) {
    return {
      isValid: false,
      failureReason: `Word must be at least ${minWordLength} letters`,
      checks,
    };
  }

  // Check 4: Exists in dictionary
  checks.isInDictionary = dictionary === "greek"
    ? isValidGreekWord(word)
    : isValidWord(word);
  if (!checks.isInDictionary) {
    return {
      isValid: false,
      failureReason: `"${claimedWord}" is not in the dictionary`,
      checks,
    };
  }

  // All checks passed
  return {
    isValid: true,
    failureReason: null,
    checks,
  };
}
