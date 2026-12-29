import { onCall, HttpsError } from "firebase-functions/v2/https";
import { getFirestore, FieldValue, Timestamp } from "firebase-admin/firestore";
import {
  CreatePartyLobbyRequest,
  CreatePartyLobbyResponse,
  JoinPartyLobbyRequest,
  JoinPartyLobbyResponse,
  StartPartyGameRequest,
  StartPartyGameResponse,
  LeavePartyLobbyRequest,
  ContinuePartyRequest,
  EndUndecidedPartyRequest,
  FriendChallenge,
  Friend,
  Lobby,
  PartyCancelReason,
  PartyInvite,
  PartyInviteStatus,
} from "./types";
import { createGameFromLobby, getDefaultGameSettings, parseDictionary } from "./utils";

const db = getFirestore();

// Party invites expire after 5 minutes (longer than 1v1 challenges)
const PARTY_INVITE_EXPIRY_SECONDS = 300;

/** A party is for the host and at least two invited friends. */
export const MIN_PARTY_PLAYERS = 3;

/** Once a guest is out, the host may play with whoever is left. */
const MIN_PLAYERS_WITHOUT_GUEST = 2;

/** How long the host has to decide whether to go on without a guest. */
const GUEST_OUT_DECISION_SECONDS = 15;

// ═══════════════════════════════════════════════════════════════
// CREATE PARTY LOBBY
// ═══════════════════════════════════════════════════════════════

export const createPartyLobby = onCall<CreatePartyLobbyRequest>(
  async (request): Promise<CreatePartyLobbyResponse> => {
    if (!request.auth) {
      throw new HttpsError("unauthenticated", "Must be signed in");
    }

    const hostId = request.auth.uid;
    const invitedFriendIds = request.data.invitedFriendIds;
    const dictionary = parseDictionary(request.data.dictionary);

    if (!invitedFriendIds || invitedFriendIds.length < MIN_PARTY_PLAYERS - 1) {
      throw new HttpsError(
        "invalid-argument",
        `Must invite at least ${MIN_PARTY_PLAYERS - 1} friends`
      );
    }

    if (invitedFriendIds.length > 3) {
      throw new HttpsError("invalid-argument", "Cannot invite more than 3 friends");
    }

    // Get host's profile
    const hostDoc = await db.collection("users").doc(hostId).get();
    if (!hostDoc.exists) {
      throw new HttpsError("not-found", "Your profile not found");
    }
    const hostData = hostDoc.data()!;
    const hostName = hostData.displayName || "Player";

    // Verify all invited users are accepted friends and online
    const invitedNames: Record<string, string> = {};
    for (const friendId of invitedFriendIds) {
      // Check friendship
      const friendDoc = await db
        .collection("users")
        .doc(hostId)
        .collection("friends")
        .doc(friendId)
        .get();

      if (!friendDoc.exists || (friendDoc.data() as Friend).status !== "accepted") {
        throw new HttpsError("failed-precondition", `User ${friendId} is not your friend`);
      }

      // Get friend's profile
      const userDoc = await db.collection("users").doc(friendId).get();
      if (!userDoc.exists) {
        throw new HttpsError("not-found", "Friend profile not found");
      }
      const userData = userDoc.data()!;

      if (!userData.isOnline) {
        throw new HttpsError(
          "failed-precondition",
          `${userData.displayName || "Friend"} is not online`
        );
      }

      invitedNames[friendId] = userData.displayName || "Player";
    }

    const now = Timestamp.now();
    const expiresAt = Timestamp.fromMillis(
      now.toMillis() + PARTY_INVITE_EXPIRY_SECONDS * 1000
    );

    // Create the party lobby
    const lobbyRef = db.collection("lobbies").doc();
    const lobbyData: Omit<Lobby, "createdAt" | "updatedAt"> = {
      hostId,
      hostDisplayName: hostName,
      playerIds: [hostId],
      playerNames: { [hostId]: hostName },
      playerCount: 1,
      minPlayers: MIN_PARTY_PLAYERS,
      maxPlayers: invitedFriendIds.length + 1, // host + invited friends
      status: "waiting",
      gameId: null,
      isParty: true,
      dictionary,
      invitedIds: invitedFriendIds,
      invites: Object.fromEntries(
        invitedFriendIds.map((id): [string, PartyInvite] => [
          id,
          { name: invitedNames[id], status: "pending" },
        ])
      ),
      guestOut: null,
      cancelReason: null,
    };

    const batch = db.batch();

    // Create lobby
    batch.set(lobbyRef, {
      ...lobbyData,
      isPrivate: true,
      createdAt: FieldValue.serverTimestamp(),
      updatedAt: FieldValue.serverTimestamp(),
    });

    // Create one FriendChallenge per invited friend
    const challengeIds: string[] = [];
    for (const friendId of invitedFriendIds) {
      const challengeRef = db.collection("friendChallenges").doc();
      challengeIds.push(challengeRef.id);

      const challengeData: FriendChallenge = {
        challengerId: hostId,
        challengerName: hostName,
        challengedId: friendId,
        challengedName: invitedNames[friendId],
        status: "pending",
        gameId: null,
        lobbyId: lobbyRef.id,
        isParty: true,
        dictionary,
        createdAt: now,
        expiresAt,
      };

      batch.set(challengeRef, challengeData);
    }

    await batch.commit();

    console.log(
      `Party lobby ${lobbyRef.id} created by ${hostName}, invited ${invitedFriendIds.length} friends`
    );

    return {
      lobbyId: lobbyRef.id,
      challengeIds,
    };
  }
);

// ═══════════════════════════════════════════════════════════════
// JOIN PARTY LOBBY
// ═══════════════════════════════════════════════════════════════

export const joinPartyLobby = onCall<JoinPartyLobbyRequest>(
  async (request): Promise<JoinPartyLobbyResponse> => {
    if (!request.auth) {
      throw new HttpsError("unauthenticated", "Must be signed in");
    }

    const userId = request.auth.uid;
    const { lobbyId, challengeId } = request.data;

    if (!lobbyId || !challengeId) {
      throw new HttpsError("invalid-argument", "Missing lobbyId or challengeId");
    }

    // Verify the challenge
    const challengeRef = db.collection("friendChallenges").doc(challengeId);
    const challengeDoc = await challengeRef.get();

    if (!challengeDoc.exists) {
      throw new HttpsError("not-found", "Invitation not found");
    }

    const challenge = challengeDoc.data() as FriendChallenge;

    if (challenge.challengedId !== userId) {
      throw new HttpsError("permission-denied", "This invitation is not for you");
    }

    if (challenge.status !== "pending") {
      throw new HttpsError("failed-precondition", `Invitation is ${challenge.status}`);
    }

    if (challenge.expiresAt.toMillis() < Date.now()) {
      await challengeRef.update({ status: "expired" });
      throw new HttpsError("failed-precondition", "Invitation has expired");
    }

    // Get user's profile for display name
    const userDoc = await db.collection("users").doc(userId).get();
    const userData = userDoc.data() || {};
    const userName = userData.displayName || "Player";

    // Join the lobby using a transaction
    const result = await db.runTransaction(async (transaction) => {
      const lobbyRef = db.collection("lobbies").doc(lobbyId);
      const lobbyDoc = await transaction.get(lobbyRef);

      if (!lobbyDoc.exists) {
        throw new HttpsError("not-found", "Lobby not found");
      }

      const lobby = lobbyDoc.data() as Lobby;

      if (lobby.status !== "waiting") {
        throw new HttpsError("failed-precondition", "Lobby is no longer accepting players");
      }

      if (lobby.playerIds.includes(userId)) {
        // Already in lobby - return current state
        return { lobbyId, playerCount: lobby.playerCount };
      }

      if (lobby.playerCount >= lobby.maxPlayers) {
        throw new HttpsError("failed-precondition", "Lobby is full");
      }

      // Add player to lobby
      const updatedPlayerIds = [...lobby.playerIds, userId];
      const updatedPlayerNames = { ...lobby.playerNames, [userId]: userName };
      const updatedPlayerCount = lobby.playerCount + 1;

      transaction.update(lobbyRef, {
        playerIds: updatedPlayerIds,
        playerNames: updatedPlayerNames,
        playerCount: updatedPlayerCount,
        ...(lobby.invites?.[userId] && { [`invites.${userId}.status`]: "accepted" }),
        updatedAt: FieldValue.serverTimestamp(),
      });

      // Update challenge status to accepted
      transaction.update(challengeRef, { status: "accepted" });

      return { lobbyId, playerCount: updatedPlayerCount };
    });

    console.log(`${userName} joined party lobby ${lobbyId} (${result.playerCount} players)`);

    return result;
  }
);

// ═══════════════════════════════════════════════════════════════
// START PARTY GAME
// ═══════════════════════════════════════════════════════════════

export const startPartyGame = onCall<StartPartyGameRequest>(
  async (request): Promise<StartPartyGameResponse> => {
    if (!request.auth) {
      throw new HttpsError("unauthenticated", "Must be signed in");
    }

    const userId = request.auth.uid;
    const { lobbyId } = request.data;

    if (!lobbyId) {
      throw new HttpsError("invalid-argument", "Missing lobbyId");
    }

    const result = await db.runTransaction(async (transaction) => {
      const lobbyRef = db.collection("lobbies").doc(lobbyId);
      const lobbyDoc = await transaction.get(lobbyRef);

      if (!lobbyDoc.exists) {
        throw new HttpsError("not-found", "Lobby not found");
      }

      const lobby = lobbyDoc.data() as Lobby;

      // Only host can start
      if (lobby.hostId !== userId) {
        throw new HttpsError("permission-denied", "Only the host can start the game");
      }

      if (lobby.status !== "waiting") {
        throw new HttpsError("failed-precondition", "Lobby is no longer in waiting state");
      }

      if (lobby.playerCount < lobby.minPlayers) {
        throw new HttpsError(
          "failed-precondition",
          `Need at least ${lobby.minPlayers} players to start`
        );
      }

      // Create the game using existing helper
      const gameRef = db.collection("games").doc();
      const gameData = createGameFromLobby(
        lobbyId,
        lobby.playerIds,
        lobby.playerNames,
        getDefaultGameSettings(lobby.dictionary || "english")
      );

      transaction.set(gameRef, {
        ...gameData,
        isPartyGame: true,
        createdAt: FieldValue.serverTimestamp(),
        updatedAt: FieldValue.serverTimestamp(),
      });

      // Update lobby to started
      transaction.update(lobbyRef, {
        status: "started",
        gameId: gameRef.id,
        updatedAt: FieldValue.serverTimestamp(),
      });

      return { gameId: gameRef.id };
    });

    // Cancel remaining pending challenges for this lobby (outside transaction)
    const pendingChallenges = await db
      .collection("friendChallenges")
      .where("lobbyId", "==", lobbyId)
      .where("status", "==", "pending")
      .get();

    if (!pendingChallenges.empty) {
      const batch = db.batch();
      for (const doc of pendingChallenges.docs) {
        batch.update(doc.ref, { status: "expired" });
      }
      await batch.commit();
      console.log(`Cancelled ${pendingChallenges.size} pending invites for lobby ${lobbyId}`);
    }

    console.log(`Party game started in lobby ${lobbyId}, gameId: ${result.gameId}`);

    return result;
  }
);

// ═══════════════════════════════════════════════════════════════
// LEAVE PARTY LOBBY
// ═══════════════════════════════════════════════════════════════

export const leavePartyLobby = onCall<LeavePartyLobbyRequest>(
  async (request) => {
    if (!request.auth) {
      throw new HttpsError("unauthenticated", "Must be signed in");
    }

    const userId = request.auth.uid;
    const { lobbyId } = request.data;

    if (!lobbyId) {
      throw new HttpsError("invalid-argument", "Missing lobbyId");
    }

    const lobbyDoc = await db.collection("lobbies").doc(lobbyId).get();

    if (!lobbyDoc.exists) {
      throw new HttpsError("not-found", "Lobby not found");
    }

    const lobby = lobbyDoc.data() as Lobby;

    if (lobby.status !== "waiting") {
      throw new HttpsError("failed-precondition", "Cannot leave - game already started");
    }

    if (!lobby.playerIds.includes(userId)) {
      throw new HttpsError("failed-precondition", "You are not in this lobby");
    }

    if (lobby.hostId === userId) {
      await cancelParty(lobbyId, "host_cancelled");
    } else {
      await updatePartyGuest(lobbyId, userId, "left");
    }

    console.log(`User ${userId} left party lobby ${lobbyId} (host: ${lobby.hostId === userId})`);

    return { success: true };
  }
);

// ═══════════════════════════════════════════════════════════════
// GOING ON WITHOUT A GUEST
// The host starts the game (startPartyGame), keeps waiting for the friends
// who have not answered (continueParty), or ends the party (leavePartyLobby).
// ═══════════════════════════════════════════════════════════════

export const continueParty = onCall<ContinuePartyRequest>(async (request) => {
  if (!request.auth) {
    throw new HttpsError("unauthenticated", "Must be signed in");
  }

  const userId = request.auth.uid;
  const { lobbyId } = request.data;

  if (!lobbyId) {
    throw new HttpsError("invalid-argument", "Missing lobbyId");
  }

  await db.runTransaction(async (transaction) => {
    const lobbyRef = db.collection("lobbies").doc(lobbyId);
    const lobbyDoc = await transaction.get(lobbyRef);

    if (!lobbyDoc.exists) {
      throw new HttpsError("not-found", "Lobby not found");
    }

    const lobby = lobbyDoc.data() as Lobby;

    if (lobby.hostId !== userId) {
      throw new HttpsError("permission-denied", "Only the host can continue the party");
    }

    if (lobby.status !== "waiting") {
      throw new HttpsError("failed-precondition", "Lobby is no longer in waiting state");
    }

    transaction.update(lobbyRef, {
      guestOut: null,
      updatedAt: FieldValue.serverTimestamp(),
    });
  });

  return { success: true };
});

/**
 * End a party whose host did not decide in time. Any player's app may call
 * this, in case the host's is closed. Does nothing if there is time left or
 * the host has decided.
 */
export const endUndecidedParty = onCall<EndUndecidedPartyRequest>(async (request) => {
  if (!request.auth) {
    throw new HttpsError("unauthenticated", "Must be signed in");
  }

  const userId = request.auth.uid;
  const { lobbyId } = request.data;

  if (!lobbyId) {
    throw new HttpsError("invalid-argument", "Missing lobbyId");
  }

  await cancelParty(
    lobbyId,
    "no_decision",
    (lobby) =>
      lobby.playerIds.includes(userId) &&
      !!lobby.guestOut &&
      lobby.guestOut.deadline.toMillis() <= Date.now()
  );

  return { success: true };
});

// ═══════════════════════════════════════════════════════════════
// GUESTS ANSWERING OR LEAVING
// When a guest declines, doesn't answer in time or leaves, the host decides
// whether to go on. The party is cancelled if nobody else is left.
// ═══════════════════════════════════════════════════════════════

/** Cancel a party that is still waiting, and every invite not yet answered. */
async function cancelParty(
  lobbyId: string,
  reason: PartyCancelReason,
  condition: (lobby: Lobby) => boolean = () => true
): Promise<void> {
  await db.runTransaction(async (transaction) => {
    const lobbyRef = db.collection("lobbies").doc(lobbyId);
    const lobbyDoc = await transaction.get(lobbyRef);
    const pending = await transaction.get(
      db.collection("friendChallenges")
        .where("lobbyId", "==", lobbyId)
        .where("status", "==", "pending")
    );
    if (!lobbyDoc.exists) return;
    const lobby = lobbyDoc.data() as Lobby;
    if (lobby.status !== "waiting" || !condition(lobby)) return;

    transaction.update(lobbyRef, {
      status: "cancelled",
      cancelReason: reason,
      updatedAt: FieldValue.serverTimestamp(),
    });
    for (const doc of pending.docs) {
      transaction.update(doc.ref, { status: "cancelled", cancelReason: reason });
    }
  });
}

/**
 * Record that a guest declined, did not answer in time, or left after
 * accepting. Returns false if their invite was not in the expected state.
 */
export async function updatePartyGuest(
  lobbyId: string,
  playerId: string,
  status: Extract<PartyInviteStatus, "declined" | "expired" | "left">
): Promise<boolean> {
  return db.runTransaction(async (transaction) => {
    const lobbyRef = db.collection("lobbies").doc(lobbyId);
    const lobbyDoc = await transaction.get(lobbyRef);
    const invites = await transaction.get(
      db.collection("friendChallenges").where("lobbyId", "==", lobbyId)
    );

    const own = invites.docs.find(
      (doc) => (doc.data() as FriendChallenge).challengedId === playerId
    );
    const expected = status === "left" ? "accepted" : "pending";
    if (own && (own.data() as FriendChallenge).status !== expected) return false;
    if (!own && status !== "left") return false;
    if (own) {
      transaction.update(own.ref, { status: status === "left" ? "declined" : status });
    }

    if (!lobbyDoc.exists) return true;
    const lobby = lobbyDoc.data() as Lobby;
    if (lobby.status !== "waiting") return true;

    const playerIds =
      status === "left"
        ? lobby.playerIds.filter((id) => id !== playerId)
        : lobby.playerIds;
    const unanswered = invites.docs.filter(
      (doc) =>
        doc.id !== own?.id && (doc.data() as FriendChallenge).status === "pending"
    );
    const canStillStart =
      playerIds.length + unanswered.length >= MIN_PLAYERS_WITHOUT_GUEST;

    const playerNames = { ...lobby.playerNames };
    delete playerNames[playerId];
    transaction.update(lobbyRef, {
      ...(status === "left" && {
        playerIds,
        playerNames,
        playerCount: playerIds.length,
      }),
      ...(lobby.invites?.[playerId] && { [`invites.${playerId}.status`]: status }),
      ...(canStillStart
        ? {
            minPlayers: MIN_PLAYERS_WITHOUT_GUEST,
            guestOut: {
              playerId,
              deadline: Timestamp.fromMillis(
                Date.now() + GUEST_OUT_DECISION_SECONDS * 1000
              ),
            },
          }
        : { status: "cancelled", cancelReason: "not_enough_players" }),
      updatedAt: FieldValue.serverTimestamp(),
    });
    if (!canStillStart) {
      for (const doc of unanswered) {
        transaction.update(doc.ref, {
          status: "cancelled",
          cancelReason: "not_enough_players",
        });
      }
    }
    return true;
  });
}
