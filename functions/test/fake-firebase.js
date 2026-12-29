/**
 * Runs the real game functions against a small in-memory database, so the
 * tests need no Firebase emulator. Load this before anything from ../lib.
 */
const assert = require("node:assert/strict");
const Module = require("node:module");
const { Timestamp } = require("firebase-admin/firestore");

// ─── In-memory Firestore and Realtime Database ──────────────────────────────

const DELETE = Symbol("delete");
const FieldValue = {
  serverTimestamp: () => Timestamp.now(),
  delete: () => DELETE,
  arrayUnion: (...items) => ({ union: items }),
  increment: (by) => ({ increment: by }),
};
let docs = {};
let rtdb = {};
let nextId = 1;

const clone = (v) => {
  if (v === undefined) throw new Error("Firestore does not accept undefined");
  if (v === null || typeof v !== "object" || v instanceof Timestamp) return v;
  if (Array.isArray(v)) return v.map(clone);
  return Object.fromEntries(Object.entries(v).map(([k, x]) => [k, clone(x)]));
};
const applyUpdate = (path, data) => {
  assert.ok(docs[path], `${path} exists`);
  for (const [key, value] of Object.entries(data)) {
    const parts = key.split(".");
    const last = parts.pop();
    const target = parts.reduce((o, p) => (o[p] ??= {}), docs[path]);
    if (value === DELETE) delete target[last];
    else if (value?.union) target[last] = [...(target[last] ?? []), ...clone(value.union)];
    else target[last] = clone(value);
  }
};
const ref = (path) => ({
  path,
  id: path.split("/").pop(),
  collection: (name) => collection(`${path}/${name}`),
  get: async () => snapshot(path),
  set: async (data) => void (docs[path] = clone(data)),
  update: async (data) => applyUpdate(path, data),
});
const snapshot = (path) => ({
  id: path.split("/").pop(),
  ref: ref(path),
  exists: Boolean(docs[path]),
  data: () => (docs[path] ? clone(docs[path]) : undefined),
});
const millis = (v) => (v instanceof Timestamp ? v.toMillis() : v);
const collection = (name, filters = []) => ({
  doc: (id = `auto${nextId++}`) => ref(`${name}/${id}`),
  where: (field, op, value) => collection(name, [...filters, { field, op, value }]),
  limit: () => collection(name, filters),
  orderBy: () => collection(name, filters),
  get: async () => {
    const matches = Object.keys(docs)
      .filter((p) => p.startsWith(`${name}/`) && p.split("/").length === 2)
      .filter((p) =>
        filters.every(({ field, op, value }) => {
          const actual = docs[p][field];
          if (op === "==") return actual === value;
          if (actual == null) return false;
          if (op === "array-contains") return actual.includes(value);
          const diff = millis(actual) - millis(value);
          return op === "<" ? diff < 0 : diff <= 0;
        })
      )
      .map(snapshot);
    return { docs: matches, empty: matches.length === 0 };
  },
});
const db = {
  collection,
  batch: () => {
    const writes = [];
    return {
      set: (r, data) => void writes.push(() => (docs[r.path] = clone(data))),
      update: (r, data) => void writes.push(() => applyUpdate(r.path, data)),
      commit: async () => writes.forEach((write) => write()),
    };
  },
  runTransaction: (fn) =>
    fn({
      get: (r) => r.get(),
      set: (r, data) => void (docs[r.path] = clone(data)),
      update: (r, data) => applyUpdate(r.path, data),
    }),
};
const getDatabase = () => ({
  ref: (path) => ({
    get: async () => ({ val: () => rtdb[path] ?? null }),
    set: async (value) => void (rtdb[path] = value),
  }),
});

const load = Module._load;
Module._load = function (request, ...rest) {
  if (request === "firebase-admin/firestore") {
    return { getFirestore: () => db, FieldValue, Timestamp };
  }
  if (request === "firebase-admin/database") return { getDatabase };
  return load.call(this, request, ...rest);
};
console.log = () => {};
const actions = require("../lib/game-actions");
const matchmaking = require("../lib/matchmaking");
const party = {
  ...require("../lib/party"),
  ...require("../lib/friend-challenges"),
};

// ─── Helpers ────────────────────────────────────────────────────────────────

const [P, G, K] = ["petros", "giannis", "kostas"];
const inSeconds = (s) => Timestamp.fromMillis(Date.now() + s * 1000);
const secondsLeft = (t) => Math.round((t.toMillis() - Date.now()) / 1000);
const game = () => docs["games/g1"];
const onTurn = () => game().playerIds[game().currentPlayerIndex];
const call = (name, uid, data = {}) =>
  actions[name].run({ auth: { uid }, data: { gameId: "g1", ...data } });
const letterBy = (playerId) => ({ type: "add_letter", playerId });

const newGame = (ids, overrides = {}) => {
  docs["games/g1"] = {
    playerIds: ids,
    players: Object.fromEntries(
      ids.map((id) => [id, { displayName: id, score: 0, isEliminated: false }])
    ),
    currentWord: "",
    wordPot: 0,
    currentPlayerIndex: 0,
    turnNumber: 5,
    wordTurnNumber: 5,
    turnDeadline: inSeconds(60),
    status: "in_progress",
    pendingChallenge: null,
    pendingWordCall: null,
    lastAction: null,
    challengeHistory: [],
    wordCallHistory: [],
    winnerId: null,
    settings: {
      dictionary: "english",
      turnTimeoutSeconds: 60,
      challengeResponseSeconds: 30,
      minWordLength: 4,
      minFragmentToChallenge: 2,
      targetScore: 50,
    },
    updatedAt: Timestamp.now(),
    ...overrides,
  };
};
/** Let a player's countdown run out, and have another player settle it. */
const runOut = async (id, by) => {
  game().awayPlayers[id].rejoinDeadline = inSeconds(-1);
  game().nextAwayDeadline = inSeconds(-1);
  await call("resolveAwayPlayers", by);
};
const COMP = { currentWord: "COMP", wordPot: 10 };

const reset = () => {
  docs = {};
  rtdb = {};
  nextId = 1;
};

module.exports = {
  actions, matchmaking, party, docs: () => docs, call, game, inSeconds, letterBy, newGame, onTurn, reset, runOut,
  secondsLeft, COMP, G, K, P,
  setLastSeen: (id, value) => void (rtdb[`gamePresence/g1/${id}/lastSeen`] = value),
};
