/**
 * Leaving and rejoining: e2e/features/leave_game.feature and
 * rejoin_game.feature. Run with: npm test
 */
const { test, beforeEach } = require("node:test");
const assert = require("node:assert/strict");
const { Timestamp } = require("firebase-admin/firestore");
const {
  actions, call, game, inSeconds, letterBy, newGame, onTurn, reset, runOut,
  secondsLeft, setLastSeen, COMP, G, K, P,
} = require("./fake-firebase");

beforeEach(reset);

// ─── Leave game ─────────────────────────────────────────────────────────────

test("the countdown starts at once and the others keep playing", async () => {
  newGame([P, G, K], { currentWord: "CO", wordPot: 4 });
  await call("abandonGame", K);
  assert.equal(secondsLeft(game().awayPlayers[K].rejoinDeadline), 30);
  assert.equal(game().status, "in_progress");

  await call("submitMove", P, { letter: "M" });
  assert.equal(game().currentWord, "COM");
  assert.equal(game().wordPot, 7);
  assert.equal(onTurn(), G);
  assert.equal(secondsLeft(game().turnDeadline), 60);

  await call("submitMove", G, { letter: "P" });
  assert.equal(onTurn(), K);
  assert.equal(game().turnDeadline, null, "the game waits for Kostas");
  await assert.rejects(call("submitMove", K, { letter: "U" }), /You left/);
});

test("two away players have their own countdowns", async () => {
  newGame([P, G, K]);
  await call("abandonGame", G);
  game().awayPlayers[G].rejoinDeadline = inSeconds(20);
  await call("abandonGame", K);
  assert.equal(secondsLeft(game().awayPlayers[G].rejoinDeadline), 20);
  assert.equal(secondsLeft(game().awayPlayers[K].rejoinDeadline), 30);
  assert.equal(secondsLeft(game().nextAwayDeadline), 20);
  await call("submitMove", P, { letter: "C" });
});

test("nobody can be taken out before the countdown ends", async () => {
  newGame([P, G]);
  await call("abandonGame", P);
  await call("resolveAwayPlayers", G);
  assert.equal(game().status, "in_progress");
  assert.equal(game().players[P].isEliminated, false);
});

test("out before their turn: the current turn is not interrupted", async () => {
  newGame([P, G, K], { currentWord: "COM", wordPot: 7 });
  const deadline = game().turnDeadline;
  await call("abandonGame", K);
  await runOut(K, P);
  assert.equal(game().players[K].isEliminated, true);
  assert.deepEqual([game().currentWord, game().wordPot, onTurn()], ["COM", 7, P]);
  assert.equal(game().turnDeadline.toMillis(), deadline.toMillis());
  await call("submitMove", P, { letter: "P" });
  await call("submitMove", G, { letter: "U" });
  assert.equal(onTurn(), P, "Kostas is skipped");
});

test("out on their own turn: the next player gets the turn", async () => {
  newGame([P, G, K], { ...COMP, currentPlayerIndex: 2 });
  await call("abandonGame", K);
  assert.equal(secondsLeft(game().turnDeadline), 60, "the turn clock runs on");
  assert.equal(secondsLeft(game().awayPlayers[K].rejoinDeadline), 30);
  await runOut(K, P);
  assert.deepEqual([game().currentWord, game().wordPot, onTurn()], ["COMP", 10, P]);
  assert.equal(secondsLeft(game().turnDeadline), 60);
});

test("two players: the one who stays wins and takes the pot", async () => {
  newGame([P, G], { ...COMP, currentPlayerIndex: 1 });
  game().players[G].score = 20;
  await call("abandonGame", P);
  await runOut(P, G);
  assert.equal(game().status, "completed");
  assert.equal(game().winnerId, G);
  assert.equal(game().players[G].score, 30);
});

test("three players: the last one left wins", async () => {
  newGame([P, G, K], COMP);
  game().players[K].isEliminated = true;
  game().players[P].score = 15;
  await call("abandonGame", G);
  await runOut(G, P);
  assert.equal(game().winnerId, P);
  assert.equal(game().players[P].score, 25);
});

test("both countdowns ending together leaves one winner", async () => {
  newGame([P, G, K]);
  await call("abandonGame", G);
  await call("abandonGame", K);
  game().awayPlayers[G].rejoinDeadline = inSeconds(-2);
  await runOut(K, P);
  assert.equal(game().winnerId, P);
  assert.deepEqual(game().awayPlayers, {});
});

for (const ids of [[P, G], [P, G, K]]) {
  test(`${ids.length} players all leave: no winner`, async () => {
    newGame(ids);
    for (const id of ids) await call("abandonGame", id);
    assert.equal(game().status, "abandoned");
    assert.equal(game().winnerId, null);
  });
}

test("a player who is out cannot win on score", async () => {
  newGame([P, G, K], { ...COMP, currentPlayerIndex: 1, lastAction: letterBy(P) });
  game().players[K] = { displayName: K, score: 60, isEliminated: true };
  await call("initiateChallenge", G);
  await call("respondToChallenge", P, { claimedWord: "COMPUTER" });
  assert.equal(game().status, "in_progress");
});

// ─── Challenges and word calls ──────────────────────────────────────────────

const challenged = async () => {
  newGame([P, G, K], { ...COMP, currentPlayerIndex: 2, lastAction: letterBy(G) });
  await call("initiateChallenge", K);
};
const called = async (ids = [P, G, K]) => {
  newGame(ids, COMP);
  await call("callWord", P, { calledWord: "COMPARE" });
};

test("a challenged player who does not come back loses the challenge", async () => {
  await challenged();
  await call("abandonGame", G);
  game().pendingChallenge.responseDeadline = inSeconds(-1);
  await actions.checkChallengeTimeouts.run({});
  assert.equal(game().status, "challenge_pending", "on hold while away");
  await runOut(G, K);
  assert.equal(game().players[K].score, 3);
  assert.deepEqual([game().status, onTurn(), game().currentWord], ["in_progress", K, ""]);
});

test("nobody can prove the last letter of a player who is out", async () => {
  newGame([P, G, K], { ...COMP, currentPlayerIndex: 2, lastAction: letterBy(G) });
  game().players[G].isEliminated = true;
  await call("initiateChallenge", K);
  assert.equal(game().players[K].score, 3);
  assert.deepEqual([game().status, onTurn()], ["in_progress", K]);
});

test("a challenge carries on when the challenger leaves", async () => {
  await challenged();
  await call("abandonGame", K);
  await call("respondToChallenge", G, { claimedWord: "COMPUTER" });
  assert.equal(game().players[G].score, 14);
  assert.equal(onTurn(), K);
  assert.equal(game().turnDeadline, null);
});

test("a voter who does not come back passes", async () => {
  newGame([P, G, K], { ...COMP, currentPlayerIndex: 1, lastAction: letterBy(P) });
  await call("initiateChallenge", G);
  await call("abandonGame", K);
  await runOut(K, P);
  assert.equal(game().pendingChallenge.otherPlayerVotes[K].type, "pass");
  assert.equal(game().status, "challenge_pending");
});

test("a word call carries on when the caller leaves", async () => {
  await called();
  await call("abandonGame", P);
  await call("respondToWordCall", G, { responseType: "accept" });
  await call("respondToWordCall", K, { responseType: "accept" });
  assert.equal(game().players[P].score, 12);
});

test("a responder who does not come back accepts", async () => {
  await called();
  await call("abandonGame", K);
  await runOut(K, P);
  assert.equal(game().pendingWordCall.responderVotes[K].type, "accept");
  await call("respondToWordCall", G, { responseType: "accept" });
  assert.equal(game().players[P].score, 12);
  assert.equal(onTurn(), G);
});

test("a word call waits for an away responder, even after the timeout", async () => {
  await called();
  await call("abandonGame", K);
  game().pendingWordCall.responseDeadline = inSeconds(-1);
  await actions.checkChallengeTimeouts.run({});
  assert.equal(game().pendingWordCall.responderVotes[G].type, "accept");
  assert.equal(game().pendingWordCall.responderVotes[K], undefined);
  await runOut(K, P);
  assert.equal(game().players[P].score, 12);
  assert.equal(game().status, "in_progress");
});

// ─── Losing contact ─────────────────────────────────────────────────────────

test("a silent player is marked as away, a present one is not", async () => {
  newGame([P, G]);
  await call("reportMissingPlayer", G, { playerId: P });
  assert.equal(game().awayPlayers, undefined, "no heartbeat: older app");
  setLastSeen(P, Date.now() - 14_000);
  await call("reportMissingPlayer", G, { playerId: P });
  assert.equal(game().awayPlayers, undefined, "silent for less than 15 seconds");
  setLastSeen(P, Date.now() - 15_500);
  await call("reportMissingPlayer", G, { playerId: P });
  assert.equal(secondsLeft(game().awayPlayers[P].rejoinDeadline), 30);

  await call("rejoinGame", P);
  await call("reportMissingPlayer", G, { playerId: P });
  assert.deepEqual(game().awayPlayers, {}, "an old heartbeat does not count again");
});

test("the scheduler settles countdowns nobody is watching", async () => {
  newGame([P, G]);
  await call("abandonGame", P);
  game().awayPlayers[P].rejoinDeadline = inSeconds(-1);
  game().nextAwayDeadline = inSeconds(-1);
  await actions.checkAwayPlayers.run({});
  assert.equal(game().winnerId, G);
  assert.equal(game().nextAwayDeadline, null);
});

// ─── Rejoin game ────────────────────────────────────────────────────────────

/** Let `seconds` go by for the turn clock and a player's countdown. */
const timePasses = (seconds, id) => {
  const earlier = (t) => Timestamp.fromMillis(t.toMillis() - seconds * 1000);
  game().turnDeadline = earlier(game().turnDeadline);
  game().awayPlayers[id].rejoinDeadline = earlier(game().awayPlayers[id].rejoinDeadline);
};

test("the turn clock runs on while the player is away", async () => {
  newGame([P, G], { turnDeadline: inSeconds(45) });
  await call("abandonGame", P);
  assert.equal(secondsLeft(game().awayPlayers[P].rejoinDeadline), 30);
  timePasses(20, P);
  await call("rejoinGame", P);
  assert.equal(secondsLeft(game().turnDeadline), 25);
  assert.deepEqual(game().awayPlayers, {});
});

test("left with less than 30s on the turn: that long to come back", async () => {
  newGame([P, G, K], { turnDeadline: inSeconds(20) });
  await call("abandonGame", P);
  assert.equal(secondsLeft(game().awayPlayers[P].rejoinDeadline), 20);
  assert.equal(secondsLeft(game().turnDeadline), 20);

  // Both run out together: out of the game, not a turn timeout
  timePasses(21.5, P);
  game().nextAwayDeadline = game().awayPlayers[P].rejoinDeadline;
  await call("claimTurnTimeout", G);
  assert.deepEqual([game().players[G].score, game().players[K].score], [0, 0]);
  await assert.rejects(call("rejoinGame", P), /expired/);
  await call("resolveAwayPlayers", G);
  assert.equal(game().players[P].isEliminated, true);
  assert.equal(onTurn(), G);
  assert.equal(secondsLeft(game().turnDeadline), 60);
});

test("the turn arrived while away: a full turn on return", async () => {
  newGame([P, G, K], { currentPlayerIndex: 1 });
  await call("abandonGame", K);
  await call("submitMove", G, { letter: "C" });
  await call("rejoinGame", K);
  assert.equal(onTurn(), K);
  assert.equal(secondsLeft(game().turnDeadline), 60);
});

test("coming back does not touch someone else's turn clock", async () => {
  newGame([P, G, K], { turnDeadline: inSeconds(25) });
  await call("abandonGame", K);
  await call("rejoinGame", K);
  assert.equal(secondsLeft(game().turnDeadline), 25);
});

test("a challenged player gets back the time they had", async () => {
  await challenged();
  game().pendingChallenge.responseDeadline = inSeconds(18);
  await call("abandonGame", G);
  game().pendingChallenge.responseDeadline = inSeconds(-5);
  await call("rejoinGame", G);
  assert.equal(secondsLeft(game().pendingChallenge.playerDeadlines[G]), 18);
  await call("respondToChallenge", G, { claimedWord: "COMPUTER" });
  assert.equal(game().players[G].score, 14);
});

test("a responder gets back the time they had, other responses stay", async () => {
  await called();
  game().pendingWordCall.responseDeadline = inSeconds(12);
  await call("abandonGame", K);
  await call("respondToWordCall", G, { responseType: "accept" });
  await call("rejoinGame", K);
  assert.equal(secondsLeft(game().pendingWordCall.playerDeadlines[K]), 12);
  assert.equal(game().pendingWordCall.responderVotes[G].type, "accept");
});

test("a word called while away: full time to respond on return", async () => {
  newGame([P, G, K], COMP);
  await call("abandonGame", K);
  await call("callWord", P, { calledWord: "COMPARE" });
  await call("rejoinGame", K);
  assert.equal(secondsLeft(game().pendingWordCall.playerDeadlines[K]), 30);
});

test("one of two players comes back, the other countdown goes on", async () => {
  newGame([P, G, K]);
  await call("abandonGame", G);
  await call("abandonGame", K);
  await call("rejoinGame", G);
  assert.deepEqual(Object.keys(game().awayPlayers), [K]);
});

test("too late to rejoin", async () => {
  newGame([P, G, K]);
  await call("abandonGame", P);
  game().awayPlayers[P].rejoinDeadline = inSeconds(-1);
  await assert.rejects(call("rejoinGame", P), /expired/);
  await runOut(P, G);
  await assert.rejects(call("rejoinGame", P), /expired/);
});

test("declining takes the player out at once", async () => {
  newGame([P, G], COMP);
  await call("abandonGame", P);
  await call("abandonGame", P);
  assert.equal(game().status, "in_progress", "leaving twice is harmless");
  await call("abandonGame", P, { decline: true });
  assert.equal(game().winnerId, G);
});

test("only players in the game can act on it", async () => {
  newGame([P, G]);
  for (const name of ["abandonGame", "rejoinGame", "resolveAwayPlayers"]) {
    await assert.rejects(call(name, K), /Not a player/);
  }
  await assert.rejects(call("reportMissingPlayer", K, { playerId: P }), /Not a player/);
});
