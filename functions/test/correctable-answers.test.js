/**
 * Answers a player can correct: e2e/features/call_a_word.feature and
 * challenge_a_word.feature. Run with: npm test
 */
const { test, beforeEach } = require("node:test");
const assert = require("node:assert/strict");
const {
  call, game, letterBy, newGame, onTurn, reset, COMP, G, K, P,
} = require("./fake-firebase");

beforeEach(reset);

const continueWith = (id, continuationWord) =>
  call("respondToWordCall", id, { responseType: "continue", continuationWord });

for (const ids of [[P, G], [P, G, K]]) {
  test(`${ids.length} players: a continuation must be another word that extends the fragment`, async () => {
    newGame(ids, COMP);
    await call("callWord", P, { calledWord: "COMPARE" });
    for (const word of ["COMPARE", "compare "]) {
      await assert.rejects(continueWith(G, word), /different from "COMPARE"/);
    }
    await assert.rejects(continueWith(G, "COMP"), /longer than "COMP"/);
    await assert.rejects(continueWith(G, "PLANETARY"), /start with "COMP"/);
    assert.equal(game().status, "word_call_pending");
    assert.deepEqual(game().pendingWordCall.responderVotes, {});

    // Giannis can still respond
    await continueWith(G, "COMPUTER");
    if (ids.length === 3) await call("respondToWordCall", K, { responseType: "accept" });
    assert.equal(game().players[G].score, 14);
  });
}

const lastCall = () => game().wordCallHistory.at(-1);

for (const [called, word, points] of [
  ["COMPARE", "COMPETE", 13], // a tie goes to the caller
  ["COMPUTER", "COMPARE", 14],
]) {
  test(`${word} does not beat ${called}`, async () => {
    newGame([P, G], COMP);
    await call("callWord", P, { calledWord: called });
    await continueWith(G, word);
    assert.equal(game().players[P].score, points);
    assert.equal(game().players[G].score, 0);
    assert.equal(onTurn(), G);
    assert.equal(lastCall().wasContinuationValid, true);
    assert.equal(lastCall().didContinuationWin, false);
    assert.equal(game().lastAction.scoringDetails.wordBonus, points - 10);
  });
}

test("any valid continuation beats an invalid called word", async () => {
  newGame([P, G], COMP);
  // Worth more than COMPARE, but not a word
  await call("callWord", P, { calledWord: "COMPARY" });
  await continueWith(G, "COMPARE");
  assert.equal(game().players[G].score, 13);
  assert.equal(onTurn(), P);
  assert.equal(lastCall().didContinuationWin, true);
});

test("in Greek too, the word worth more wins", async () => {
  for (const [called, word, winner] of [
    ["ΑΡΙΣΤΟΚΡΑΤΙΚΟΣ", "ΑΡΙΣΤΟΚΡΑΤΙΑ", P],
    ["ΑΡΙΣΤΟΚΡΑΤΙΑ", "ΑΡΙΣΤΟΚΡΑΤΙΚΟΣ", G],
  ]) {
    reset();
    newGame([P, G], { currentWord: "ΑΡΙΣ", wordPot: 5 });
    game().settings.dictionary = "greek";
    await call("callWord", P, { calledWord: called });
    await continueWith(G, word);
    assert.equal(game().players[winner].score, 18);
    assert.equal(game().players[winner === P ? G : P].score, 0);
  }
});

test("3 players: no continuation scores unless it beats the called word", async () => {
  newGame([P, G, K], COMP);
  await call("callWord", P, { calledWord: "COMPUTER" });
  await call("respondToWordCall", G, { responseType: "accept" });
  await continueWith(K, "COMPARE");
  assert.deepEqual([P, G, K].map((id) => game().players[id].score), [14, 0, 0]);
  assert.equal(lastCall().didContinuationWin, false);
  assert.equal(lastCall().responderName, game().players[K].displayName);
});

test("3 players: the best continuation that beats the called word scores", async () => {
  newGame([P, G, K], COMP);
  await call("callWord", P, { calledWord: "COMPARE" });
  await continueWith(G, "COMPUTER");
  await continueWith(K, "COMPLICATED");
  assert.deepEqual([P, G, K].map((id) => game().players[id].score), [6, 0, 20]);
  assert.equal(lastCall().didContinuationWin, true);
});

test("a continuation that is not a word still loses", async () => {
  newGame([P, G], COMP);
  await call("callWord", P, { calledWord: "COMPARE" });
  await continueWith(G, "COMPARIST");
  assert.equal(game().players[P].score, 13);
  assert.equal(onTurn(), G);
});

test("an answer that does not start with the fragment can be corrected", async () => {
  newGame([P, G], { currentWord: "LAN", wordPot: 3, lastAction: letterBy(G) });
  await call("initiateChallenge", P);
  await assert.rejects(
    call("respondToChallenge", G, { claimedWord: "PLANET" }),
    /start with "LAN"/
  );
  assert.equal(game().status, "challenge_pending");
  assert.equal(game().players[P].score, 0);

  await call("respondToChallenge", G, { claimedWord: "LANGUAGE" });
  assert.ok(game().players[G].score > 0);
  assert.equal(onTurn(), P);
});

test("the fragment itself still does not count as proof", async () => {
  newGame([P, G], { currentWord: "PLAN", wordPot: 6, lastAction: letterBy(G) });
  await call("initiateChallenge", P);
  await call("respondToChallenge", G, { claimedWord: "PLAN" });
  assert.equal(game().players[P].score, 2);
  assert.equal(onTurn(), G);
});
