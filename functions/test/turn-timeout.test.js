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

test("the opponent gets the bonus and the same turn goes on", async () => {
  newGame([P, G], COMP);
  await timeOut();
  assert.deepEqual(scores(), [0, 3]);
  assert.deepEqual([game().currentWord, game().wordPot, onTurn()], ["COMP", 10, P]);
  assert.equal(secondsLeft(game().turnDeadline), 60);
  await call("submitMove", P, { letter: "U" });
  assert.equal(onTurn(), G);
});

test("every opponent gets the full bonus, players who are out get none", async () => {
  newGame([P, G, K], COMP);
  await timeOut();
  assert.deepEqual(scores(), [0, 3, 3]);
  game().players[K].isEliminated = true;
  await call("submitMove", P, { letter: "U" });
  await timeOut(P);
  assert.deepEqual(scores(), [3, 3, 3]);
});

test("before the first letter the bonus is 2", async () => {
  newGame([P, G]);
  await timeOut();
  assert.deepEqual(scores(), [0, 2]);
});

test("only the server's clock counts, and each timeout counts once", async () => {
  newGame([P, G, K], COMP);
  await call("claimTurnTimeout", G);
  assert.deepEqual(scores(), [0, 0, 0]);
  game().turnDeadline = inSeconds(-0.5);
  await call("claimTurnTimeout", G);
  assert.deepEqual(scores(), [0, 0, 0], "a last-moment letter may be on its way");
  await timeOut(G);
  await call("claimTurnTimeout", K);
  assert.deepEqual(scores(), [0, 3, 3]);
});

test("the bonus can win the game", async () => {
  newGame([P, G], COMP);
  setScores(0, 48);
  await timeOut();
  assert.equal(game().status, "completed");
  assert.equal(game().winnerId, G);
  assert.equal(game().players[G].score, 51);
  assert.equal(game().turnDeadline, null);
});

test("a second timeout on the same turn counts as leaving", async () => {
  newGame([P, G], COMP);
  await timeOut();
  assert.equal(game().awayPlayers, undefined);
  await timeOut();
  assert.deepEqual(scores(), [0, 6]);
  assert.equal(secondsLeft(game().awayPlayers[P].rejoinDeadline), 30);
  assert.equal(game().awayPlayers[P].timedOut, true);
  assert.equal(secondsLeft(game().turnDeadline), 60, "a new turn, already running");

  await call("rejoinGame", P);
  assert.equal(secondsLeft(game().turnDeadline), 60);
  await timeOut();
  assert.equal(secondsLeft(game().awayPlayers[P].rejoinDeadline), 30, "again at once");
  await runOut(P, G);
  assert.equal(game().winnerId, G);
});

test("timeouts on different turns do not add up", async () => {
  newGame([P, G], COMP);
  await timeOut();
  await call("submitMove", P, { letter: "U" });
  await timeOut(P);
  assert.equal(game().awayPlayers, undefined);
  await call("submitMove", G, { letter: "T" });
  await timeOut();
  assert.equal(game().awayPlayers, undefined);
});

test("timing out twice while everyone else is away: no winner", async () => {
  newGame([P, G]);
  await call("abandonGame", G);
  await timeOut();
  await timeOut();
  assert.equal(game().status, "abandoned");
  assert.equal(game().winnerId, null);
});

test("a timeout does not change who can be challenged", async () => {
  newGame([P, G, K], { ...COMP, currentPlayerIndex: 2, lastAction: letterBy(G) });
  await timeOut();
  await call("initiateChallenge", K);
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
  assert.deepEqual(scores(), [0, 0]);
  game().turnDeadline = inSeconds(-5);
  await actions.checkTurnTimeouts.run({});
  assert.deepEqual(scores(), [0, 3]);
  game().status = "completed";
  game().turnDeadline = inSeconds(-5);
  await actions.checkTurnTimeouts.run({});
  assert.deepEqual(scores(), [0, 3]);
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

test("a tie after a timeout goes to the next in turn order", async () => {
  newGame([P, G, K], { ...COMP, currentPlayerIndex: 1 });
  setScores(48, 0, 48);
  await timeOut(P);
  assert.equal(game().winnerId, K);
});
