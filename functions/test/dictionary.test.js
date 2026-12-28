/**
 * The generated word lists. Run with: npm test
 */
const { test } = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const { isValidWord, isValidGreekWord, validateClaimedWord } = require("../lib/utils/dictionary");
const { ENGLISH_WORDS } = require("../lib/utils/words");
const { GREEK_WORDS } = require("../lib/utils/words_greek");
const overrides = require("../src/scripts/word-overrides.json");

const definitions = (file) =>
  fs.readFileSync(path.join(__dirname, "../src/utils", file), "utf-8")
    .trim().split("\n").map((line) => line.split(" - ")[0]);

test("English accepts base words", () => {
  for (const w of ["qualify", "qualification", "scissors", "with", "butter", "running"]) {
    assert.ok(isValidWord(w), w);
  }
  assert.ok(validateClaimedWord("QUALIFICATION", "QUALIF", 4).isValid);
});

test("English rejects plurals, verb forms and offensive words", () => {
  for (const w of ["qualifications", "cats", "children", "walked", ...overrides.english.block]) {
    assert.ok(!isValidWord(w), w);
  }
});

test("Greek accepts base words", () => {
  for (const w of ["ΣΠΙΤΙ", "ΠΡΟΣΟΝ", "ΔΕΙΛΙΑ", "ΓΥΑΛΙΚΑ", "ΩΡΟΛΟΓΙΑ"]) {
    assert.ok(isValidGreekWord(w), w);
  }
  assert.ok(validateClaimedWord("ΠΡΟΣΟΝ", "ΠΡΟΣ", 4, "greek").isValid);
});

test("Greek rejects plurals, verb forms and blocked words", () => {
  for (const w of ["ΣΠΙΤΙΑ", "ΓΑΤΕΣ", "ΠΕΡΠΑΤΗΣΑ", ...overrides.greek.block]) {
    assert.ok(!isValidGreekWord(w), w);
  }
});

test("words can be typed, and each definition belongs to one accepted word", () => {
  for (const w of ENGLISH_WORDS) assert.match(w, /^[a-z]+$/);
  for (const w of GREEK_WORDS) assert.match(w, /^[Α-Ω]+$/);
  const english = definitions("words_english.txt");
  const greek = definitions("words_greek.txt");
  assert.equal(new Set(english).size, english.length);
  assert.equal(new Set(greek).size, greek.length);
  assert.deepEqual(english.filter((w) => !isValidWord(w)), []);
  assert.deepEqual(greek.filter((w) => !isValidGreekWord(w)), []);
});
