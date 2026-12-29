/**
 * The language of a game: it follows the player who starts it.
 * Run with: npm test
 */
const { test, beforeEach } = require("node:test");
const assert = require("node:assert/strict");
const { docs, matchmaking, party, reset } = require("./fake-firebase");

const PLAYERS = ["petros", "giannis", "kostas"];

beforeEach(() => {
  reset();
  for (const id of PLAYERS) {
    docs()[`users/${id}`] = { displayName: id, isOnline: true };
    for (const friend of PLAYERS) {
      if (friend !== id) docs()[`users/${id}/friends/${friend}`] = { status: "accepted" };
    }
  }
});

const run = (name, uid, data) => party[name].run({ auth: { uid }, data });
const search = (uid, dictionary) =>
  matchmaking.joinOrCreateLobby.run({
    auth: { uid },
    data: { playerName: uid, ...(dictionary && { dictionary }) },
  });
const languageOf = (gameId) => docs()[`games/${gameId}`].settings.dictionary;
const unknown = { code: "invalid-argument" };

const challenge = async (dictionary) => {
  const { challengeId } = await run("challengeFriend", "petros", {
    friendUserId: "giannis",
    ...(dictionary && { dictionary }),
  });
  const { gameId } = await run("acceptFriendChallenge", "giannis", { challengeId });
  return { invitation: docs()[`friendChallenges/${challengeId}`], gameId };
};

test("a Greek challenge starts a Greek game, and says so", async () => {
  const { invitation, gameId } = await challenge("greek");
  assert.equal(invitation.dictionary, "greek");
  assert.equal(languageOf(gameId), "greek");
});

test("a challenge without a language is English", async () => {
  const { gameId } = await challenge();
  assert.equal(languageOf(gameId), "english");
});

test("party invitations say the language", async () => {
  await run("createPartyLobby", "petros", {
    invitedFriendIds: ["giannis", "kostas"],
    dictionary: "greek",
  });
  const invitations = Object.entries(docs())
    .filter(([path]) => path.startsWith("friendChallenges/"))
    .map(([, data]) => data.dictionary);
  assert.deepEqual(invitations, ["greek", "greek"]);
});

test("an unknown language is refused", async () => {
  await assert.rejects(search("petros", "klingon"), unknown);
  await assert.rejects(
    run("challengeFriend", "petros", { friendUserId: "giannis", dictionary: "klingon" }), unknown);
  await assert.rejects(
    run("createPartyLobby", "petros", {
      invitedFriendIds: ["giannis", "kostas"], dictionary: "klingon",
    }), unknown);
});

test("players are matched by language", async () => {
  const english = await search("petros", "english");
  const greek = await search("giannis", "greek");
  assert.notEqual(greek.lobbyId, english.lobbyId);
  assert.equal(greek.gameId ?? null, null);

  const match = await search("kostas", "greek");
  assert.equal(match.lobbyId, greek.lobbyId);
  assert.equal(languageOf(match.gameId), "greek");
});

test("switching language cancels a leftover search", async () => {
  const english = await search("petros", "english");
  const greek = await search("petros", "greek");
  assert.notEqual(greek.lobbyId, english.lobbyId);
  assert.equal(docs()[`lobbies/${english.lobbyId}`].status, "cancelled");
  assert.equal(docs()[`lobbies/${greek.lobbyId}`].dictionary, "greek");
});

test("searching again in the same language keeps the search", async () => {
  const first = await search("petros", "greek");
  const again = await search("petros", "greek");
  assert.equal(again.lobbyId, first.lobbyId);
  assert.equal(again.alreadyJoined, true);
});
