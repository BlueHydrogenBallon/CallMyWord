const { test } = require("node:test");
const assert = require("node:assert/strict");
const { createGameFromLobby } = require("../lib/utils/game-helpers");

test("the player list starts with whoever plays first", (t) => {
  const names = { a: "A", b: "B", c: "C" };
  const start = (random) => {
    t.mock.method(Math, "random", () => random);
    const game = createGameFromLobby("l1", ["a", "b", "c"], names);
    assert.equal(game.currentPlayerIndex, 0);
    assert.equal(game.players.b.joinOrder, 1);
    return game.playerIds;
  };

  assert.deepEqual(start(0), ["a", "b", "c"]);
  assert.deepEqual(start(0.5), ["b", "c", "a"]);
  assert.deepEqual(start(0.99), ["c", "a", "b"]);
});
