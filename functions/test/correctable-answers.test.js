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

for (const [called, word, points] of [
  ["COMPARE", "COMPETE", 13], // same length
  ["COMPUTER", "COMPARE", 13], // shorter
]) {
  test(`${word} beats ${called} without being longer`, async () => {
    newGame([P, G], COMP);
    await call("callWord", P, { calledWord: called });
    await continueWith(G, word);
    assert.equal(game().players[G].score, points);
    assert.equal(game().players[P].score, 0);
    assert.equal(onTurn(), P);
  });
}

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
