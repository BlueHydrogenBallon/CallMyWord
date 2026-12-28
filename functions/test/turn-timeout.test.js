/**
 * Turn timeouts and reaching 50 points: e2e/features/play_a_round.feature.
 * Run with: npm test
 */
const { test, beforeEach } = require("node:test");
const assert = require("node:assert/strict");
const {
  actions, call, game, inSeconds, letterBy, newGame, onTurn, reset, runOut,
  secondsLeft, COMP, G, K, P,
} = require("./fake-firebase");

beforeEach(reset);

const scores = () => game().playerIds.map((id) => game().players[id].score);
const setScores = (...values) =>
  game().playerIds.forEach((id, i) => (game().players[id].score = values[i]));
/** Let the turn clock run out, and have a player settle it. */
const timeOut = async (by = G) => {
  game().turnDeadline = inSeconds(-1.1);
  return call("claimTurnTimeout", by);
};

/** What is left of a player's time to come back, in seconds. */
const allowance = (id) => Math.round(game().rejoinMsLeft[id] / 1000);

const word = () => [game().currentWord, game().wordPot, onTurn()];

test("two players: the opponent plays on, then waits", async () => {
  newGame([P, G], { ...COMP, lastAction: letterBy(G) });
  await timeOut();
  assert.deepEqual(scores(), [0, 0]);
  assert.deepEqual(word(), ["COMP", 10, G]);
  assert.equal(secondsLeft(game().turnDeadline), 60);
  assert.equal(game().awayPlayers[P].timedOut, true);
  assert.equal(secondsLeft(game().awayPlayers[P].rejoinDeadline), 30);
  await assert.rejects(call("initiateChallenge", G), /challenge yourself/);

  await call("submitMove", G, { letter: "U" });
  assert.equal(onTurn(), P);
  assert.equal(game().turnDeadline, null, "the game waits for Petros");
  await call("rejoinGame", P);
  assert.equal(onTurn(), P);
  assert.equal(secondsLeft(game().turnDeadline), 60);
  await call("submitMove", P, { letter: "T" });
  assert.equal(onTurn(), G);
});

test("two players: not coming back loses the game", async () => {
  newGame([P, G], COMP);
  await timeOut();
  await runOut(P, G);
  assert.equal(game().status, "completed");
  assert.equal(game().winnerId, G);
  assert.equal(game().players[G].score, 10, "the last player left takes the pot");
});

test("three players: skipped until back, then on the same word again", async () => {
  newGame([P, G, K], { ...COMP, lastAction: letterBy(K) });
  await timeOut();
  assert.deepEqual(scores(), [0, 0, 0]);
  assert.deepEqual(word(), ["COMP", 10, G]);
  assert.equal(secondsLeft(game().turnDeadline), 60);

  await call("submitMove", G, { letter: "U" });
  await call("submitMove", K, { letter: "T" });
  assert.equal(onTurn(), G, "Petros is not there");
  assert.equal(secondsLeft(game().turnDeadline), 60, "nobody waits");

  game().turnDeadline = inSeconds(25);
  await call("rejoinGame", P);
  assert.equal(onTurn(), G);
  assert.equal(secondsLeft(game().turnDeadline), 25);
  await call("submitMove", G, { letter: "E" });
  await call("submitMove", K, { letter: "R" });
  assert.equal(onTurn(), P);
  assert.equal(game().currentWord, "COMPUTER");
});

/** Petros and Giannis are away, and Kostas has just added a letter. */
const kostasAlone = async () => {
  newGame([P, G, K], { ...COMP, lastAction: letterBy(K) });
  await timeOut();
  await timeOut(K);
  assert.deepEqual(word(), ["COMP", 10, K]);
  await call("submitMove", K, { letter: "U" });
  assert.equal(onTurn(), P);
  assert.equal(game().turnDeadline, null);
};

test("two of three away: the first one back gets the turn", async () => {
  await kostasAlone();
  await call("rejoinGame", G);
  assert.equal(onTurn(), G);
  assert.equal(secondsLeft(game().turnDeadline), 60);
  await call("submitMove", G, { letter: "T" });
  assert.equal(onTurn(), K);
});

test("two of three away: one going out keeps the game waiting", async () => {
  await kostasAlone();
  await runOut(P, K);
  assert.equal(game().status, "in_progress");
  assert.equal(onTurn(), G);
  assert.equal(game().turnDeadline, null);
  await call("rejoinGame", G);
  assert.equal(secondsLeft(game().turnDeadline), 60);
});

test("coming back at once still costs 10 seconds, until there are none", async () => {
  newGame([P, G], COMP);
  for (const left of [20, 10, 0]) {
    await timeOut();
    assert.equal(secondsLeft(game().awayPlayers[P].rejoinDeadline), left + 10);
    await call("rejoinGame", P);
    assert.equal(allowance(P), left);
    await call("submitMove", G, { letter: "U" });
    assert.equal(onTurn(), P);
  }
  await timeOut();
  assert.equal(game().status, "completed", "out at once");
  assert.equal(game().winnerId, G);
});

test("three players: out at once without time left, and the word goes on", async () => {
  newGame([P, G, K], { ...COMP, rejoinMsLeft: { [P]: 0 } });
  await timeOut();
  assert.equal(game().players[P].isEliminated, true);
  assert.deepEqual([game().currentWord, game().wordPot, onTurn()], ["COMP", 10, G]);
  assert.equal(secondsLeft(game().turnDeadline), 60);
});

test("only the server's clock counts, and each timeout counts once", async () => {
  newGame([P, G, K], COMP);
  await call("claimTurnTimeout", G);
  assert.equal(onTurn(), P);
  game().turnDeadline = inSeconds(-0.5);
  await call("claimTurnTimeout", G);
  assert.equal(onTurn(), P, "a last-moment letter may be on its way");
  await timeOut(G);
  await call("claimTurnTimeout", K);
  assert.equal(onTurn(), G);
  assert.deepEqual(Object.keys(game().awayPlayers), [P]);
});

test("running out of time while everyone else is away: no winner", async () => {
  newGame([P, G]);
  await call("abandonGame", G);
  await timeOut();
  assert.equal(game().status, "abandoned");
  assert.equal(game().winnerId, null);
});

test("a timeout does not change who can be challenged", async () => {
  newGame([P, G, K], { ...COMP, currentPlayerIndex: 2, lastAction: letterBy(G) });
  await timeOut();
  assert.equal(onTurn(), P);
  await call("initiateChallenge", P);
  assert.equal(game().pendingChallenge.challengedPlayerId, G);
});

test("the turn clock stops during challenges and word calls", async () => {
  newGame([P, G], COMP);
  await call("callWord", P, { calledWord: "COMPARE" });
  assert.equal(game().turnDeadline, null);
  newGame([P, G], { ...COMP, lastAction: letterBy(G) });
  await call("initiateChallenge", P);
  assert.equal(game().turnDeadline, null);
  await call("claimTurnTimeout", P);
  assert.deepEqual(scores(), [0, 0]);
});

test("a new round's first turn starts counting after the result screen", async () => {
  newGame([P, G], COMP);
  await call("callWord", P, { calledWord: "COMPARE" });
  await call("respondToWordCall", G, { responseType: "accept" });
  assert.equal(onTurn(), G);
  assert.equal(secondsLeft(game().turnDeadline), 75);
});

test("the scheduler times out turns nobody is watching", async () => {
  newGame([P, G], COMP);
  await actions.checkTurnTimeouts.run({});
  assert.equal(onTurn(), P);
  game().turnDeadline = inSeconds(-5);
  await actions.checkTurnTimeouts.run({});
  assert.equal(onTurn(), G);
  const { turnNumber } = game();
  game().status = "completed";
  game().turnDeadline = inSeconds(-5);
  await actions.checkTurnTimeouts.run({});
  assert.equal(game().turnNumber, turnNumber);
  assert.equal(game().turnDeadline, null);
});

test("only players in the game can settle a turn", async () => {
  newGame([P, G]);
  await assert.rejects(timeOut(K), /Not a player/);
});

// Kostas challenged Giannis, and Petros joined
const loseChallenge = async (petros, kostas) => {
  newGame([P, G, K], { ...COMP, currentPlayerIndex: 2, lastAction: letterBy(G) });
  setScores(petros, 0, kostas);
  await call("initiateChallenge", K);
  await call("voteOnChallenge", P, { vote: "join" });
  await call("respondToChallenge", G, { claimedWord: "COMPARY" });
};

test("two players reach 50 together: the highest score wins", async () => {
  await loseChallenge(47, 49);
  assert.deepEqual(scores(), [50, 0, 52]);
  assert.equal(game().winnerId, K);
  await loseChallenge(49, 47);
  assert.equal(game().winnerId, P);
});

test("a tie goes to the next in turn order after the round's loser", async () => {
  await loseChallenge(48, 48);
  assert.equal(game().winnerId, K);
});
