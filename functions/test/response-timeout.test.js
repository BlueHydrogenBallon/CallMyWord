/**
 * Running out of time to respond: e2e/features/challenge_a_word.feature and
 * call_a_word.feature. Run with: npm test
 */
const { test, beforeEach } = require("node:test");
const assert = require("node:assert/strict");
const {
  call, game, inSeconds, letterBy, newGame, onTurn, reset, COMP, G, K, P,
} = require("./fake-firebase");

beforeEach(reset);

const score = (id) => game().players[id].score;

test("any player can settle an unanswered challenge, once", async () => {
  newGame([P, G, K], { ...COMP, lastAction: letterBy(K) });
  await call("initiateChallenge", P);
  await call("claimResponseTimeout", G);
  assert.equal(game().status, "challenge_pending", "there is time left");

  game().pendingChallenge.responseDeadline = inSeconds(-1);
  await call("claimResponseTimeout", G);
  await call("claimResponseTimeout", P);
  assert.equal(game().status, "in_progress");
  assert.deepEqual([score(P), score(G), score(K)], [3, 0, 0]);
  assert.equal(onTurn(), K);
});

test("an unanswered challenge waits for a challenged player who is away", async () => {
  newGame([P, G, K], { ...COMP, lastAction: letterBy(K) });
  await call("initiateChallenge", P);
  await call("abandonGame", K);
  game().pendingChallenge.responseDeadline = inSeconds(-1);
  await call("claimResponseTimeout", P);
  assert.equal(game().status, "challenge_pending");
});

test("an unanswered word call can be settled too", async () => {
  newGame([P, G, K], COMP);
  await call("callWord", P, { calledWord: "COMPARE" });
  game().pendingWordCall.responseDeadline = inSeconds(-1);
  await call("claimResponseTimeout", P);
  assert.equal(game().status, "in_progress");
  assert.ok(score(P) > 0);
});

test("only players in the game can settle a response", async () => {
  newGame([P, G], COMP);
  await assert.rejects(call("claimResponseTimeout", K), { code: "permission-denied" });
});
