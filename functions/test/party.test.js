/**
 * Party invites: e2e/features/party_invites.feature. Run with: npm test
 */
const { test, beforeEach } = require("node:test");
const assert = require("node:assert/strict");
const { Timestamp } = require("firebase-admin/firestore");
const { docs, inSeconds, party, reset, secondsLeft } = require("./fake-firebase");

const HOST = "petros";
const FRIENDS = ["giannis", "kostas", "maria"];

beforeEach(() => {
  reset();
  for (const id of [HOST, ...FRIENDS]) {
    docs()[`users/${id}`] = { displayName: id, isOnline: true };
  }
  for (const id of FRIENDS) {
    docs()[`users/${HOST}/friends/${id}`] = { status: "accepted" };
  }
});

const run = (name, uid, data) => party[name].run({ auth: { uid }, data });
const lobby = () =>
  Object.entries(docs()).find(([path]) => path.startsWith("lobbies/"))[1];
const invites = () =>
  Object.entries(docs())
    .filter(([path]) => path.startsWith("friendChallenges/"))
    .map(([path, data]) => ({ id: path.split("/")[1], ...data }));
const inviteOf = (id) => invites().find((i) => i.challengedId === id);
const answers = () =>
  Object.fromEntries(Object.entries(lobby().invites).map(([id, i]) => [id, i.status]));

const create = async (friends = FRIENDS) => {
  const { lobbyId } = await run("createPartyLobby", HOST, { invitedFriendIds: friends });
  return lobbyId;
};
const accept = (lobbyId, id) =>
  run("joinPartyLobby", id, { lobbyId, challengeId: inviteOf(id).id });
const decline = (id) => run("declineFriendChallenge", id, { challengeId: inviteOf(id).id });

test("a party needs at least two invited friends", async () => {
  await assert.rejects(create(["giannis"]), /at least 2 friends/);
  await create(["giannis", "kostas"]);
  assert.equal(lobby().minPlayers, 3);
  assert.deepEqual(lobby().invitedIds, ["giannis", "kostas"]);
  assert.deepEqual(answers(), { giannis: "pending", kostas: "pending" });
});

test("a decline does not stop the others from joining", async () => {
  const lobbyId = await create();
  await decline("giannis");
  await accept(lobbyId, "kostas");
  await accept(lobbyId, "maria");

  assert.equal(lobby().status, "waiting");
  assert.deepEqual(answers(), { giannis: "declined", kostas: "accepted", maria: "accepted" });
  assert.equal(inviteOf("giannis").status, "declined");

  await run("startPartyGame", HOST, { lobbyId });
  assert.equal(lobby().status, "started");
});

test("the game does not start with fewer than 3 players", async () => {
  const lobbyId = await create();
  await accept(lobbyId, "kostas");
  await assert.rejects(run("startPartyGame", HOST, { lobbyId }), /at least 3 players/);
  assert.equal(lobby().status, "waiting");

  await accept(lobbyId, "maria");
  await run("startPartyGame", HOST, { lobbyId });
  assert.equal(lobby().status, "started");
  assert.equal(inviteOf("giannis").status, "expired", "no longer waited for");
});

test("after a decline the host can play with the one friend left", async () => {
  const lobbyId = await create(["giannis", "kostas"]);
  await accept(lobbyId, "kostas");
  await decline("giannis");
  assert.equal(lobby().status, "waiting");
  assert.equal(lobby().guestOut.playerId, "giannis");
  assert.equal(secondsLeft(lobby().guestOut.deadline), 15);

  await run("startPartyGame", HOST, { lobbyId });
  assert.equal(lobby().status, "started");
  assert.deepEqual(docs()[`games/${lobby().gameId}`].playerIds.sort(), ["kostas", HOST]);
});

test("the host can go on waiting for friends who have not answered", async () => {
  const lobbyId = await create();
  await accept(lobbyId, "kostas");
  await decline("giannis");
  await assert.rejects(run("continueParty", "kostas", { lobbyId }), /Only the host/);
  await run("continueParty", HOST, { lobbyId });
  assert.equal(lobby().guestOut, null);

  await run("endUndecidedParty", HOST, { lobbyId });
  assert.equal(lobby().status, "waiting", "the host has decided");

  await decline("maria");
  assert.equal(lobby().guestOut.playerId, "maria", "asked again");
});

test("the party ends if the host does not decide in 15 seconds", async () => {
  const lobbyId = await create();
  await accept(lobbyId, "kostas");
  await decline("giannis");
  await run("endUndecidedParty", "kostas", { lobbyId });
  assert.equal(lobby().status, "waiting", "there is time left");

  lobby().guestOut.deadline = inSeconds(-1);
  await run("endUndecidedParty", "giannis", { lobbyId });
  assert.equal(lobby().status, "waiting", "giannis is not in the party");

  await run("endUndecidedParty", "kostas", { lobbyId });
  assert.equal(lobby().status, "cancelled");
  assert.equal(lobby().cancelReason, "no_decision");
  assert.equal(inviteOf("maria").status, "cancelled");
  assert.equal(inviteOf("maria").cancelReason, "no_decision");
});

test("the party is cancelled once everyone has declined", async () => {
  await create(["giannis", "kostas"]);
  await decline("giannis");
  assert.equal(lobby().status, "waiting", "kostas can still play");

  await decline("kostas");
  assert.equal(lobby().status, "cancelled");
  assert.equal(lobby().cancelReason, "not_enough_players");
});

test("an invite that runs out counts as declined", async () => {
  const lobbyId = await create();
  await accept(lobbyId, "kostas");
  await accept(lobbyId, "maria");
  docs()[`friendChallenges/${inviteOf("giannis").id}`].expiresAt =
    Timestamp.fromMillis(Date.now() - 1000);

  await party.cleanupExpiredChallenges.run({});
  assert.equal(lobby().status, "waiting");
  assert.deepEqual(answers(), { giannis: "expired", kostas: "accepted", maria: "accepted" });
});

test("a guest who leaves frees their place, and the host decides", async () => {
  const lobbyId = await create(["giannis", "kostas"]);
  await accept(lobbyId, "giannis");
  await accept(lobbyId, "kostas");
  await run("leavePartyLobby", "kostas", { lobbyId });

  assert.deepEqual(lobby().playerIds, [HOST, "giannis"]);
  assert.equal(lobby().invites.kostas.status, "left");
  assert.equal(lobby().status, "waiting");
  assert.equal(lobby().guestOut.playerId, "kostas");
});

test("the host cancelling tells every invited friend", async () => {
  const lobbyId = await create();
  await accept(lobbyId, "kostas");
  await run("leavePartyLobby", HOST, { lobbyId });

  assert.equal(lobby().status, "cancelled");
  assert.equal(lobby().cancelReason, "host_cancelled");
  assert.equal(inviteOf("giannis").status, "cancelled");
  assert.equal(inviteOf("giannis").cancelReason, "host_cancelled");
  assert.equal(inviteOf("maria").status, "cancelled");
  await assert.rejects(accept(lobbyId, "giannis"), /cancelled/);
});

test("an answer can only be given once", async () => {
  const lobbyId = await create();
  await decline("giannis");
  await assert.rejects(accept(lobbyId, "giannis"), /declined/);
  await assert.rejects(decline("giannis"), /already declined/);
});
