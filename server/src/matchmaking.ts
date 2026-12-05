// RPC "find_match": returns the id of a world match with room, creating one if needed.
var POINTER_COLLECTION = "world";
var POINTER_KEY = "current_match";
var SYSTEM_USER = "00000000-0000-0000-0000-000000000000";

function hasRoom(nk: nkruntime.Nakama, matchId: string, maxPlayers: number): boolean {
    var match = nk.matchGet(matchId);
    return match !== null && match !== undefined && match.size < maxPlayers;
}

function readPointer(nk: nkruntime.Nakama): { matchId: string; version: string } | null {
    var objects = nk.storageRead([{ collection: POINTER_COLLECTION, key: POINTER_KEY, userId: SYSTEM_USER }]);
    if (objects.length === 0) {
        return null;
    }
    return { matchId: String(objects[0].value["matchId"]), version: objects[0].version };
}

function rpcFindMatch(ctx: nkruntime.Context, logger: nkruntime.Logger, nk: nkruntime.Nakama,
        payload: string): string {
    if (!ctx.userId) {
        throw { message: "Sign in first.", code: 16 /* UNAUTHENTICATED */ } as nkruntime.Error;
    }
    var maxPlayers = maxPlayersFrom(ctx.env);

    // The stored pointer keeps players who connect at the same moment together:
    // the match listing is only refreshed about once a second.
    for (var attempt = 0; attempt < 3; attempt++) {
        var pointer = readPointer(nk);
        if (pointer !== null && hasRoom(nk, pointer.matchId, maxPlayers)) {
            return JSON.stringify({ matchId: pointer.matchId });
        }
        var listed = nk.matchList(1, true, null, 0, maxPlayers - 1, "+label.game:" + MATCH_NAME);
        var matchId = listed.length > 0 ? listed[0].matchId : nk.matchCreate(MATCH_NAME, {});
        try {
            nk.storageWrite([{
                collection: POINTER_COLLECTION, key: POINTER_KEY, userId: SYSTEM_USER,
                value: { matchId: matchId }, version: pointer === null ? "*" : pointer.version,
                permissionRead: 0, permissionWrite: 0,
            }]);
            return JSON.stringify({ matchId: matchId });
        } catch (error) {
            // Someone else updated the pointer first; use theirs on the next pass.
            logger.debug("find_match: pointer changed, retrying");
        }
    }
    throw { message: "Could not find a match. Try again.", code: 14 /* UNAVAILABLE */ } as nkruntime.Error;
}
