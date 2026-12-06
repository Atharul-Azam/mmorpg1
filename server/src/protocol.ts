// Network protocol, version 2. Keep in step with client/scripts/net/protocol.gd.
var PROTOCOL_VERSION = 2;

// client -> server
var OP_INPUT = 1;
var OP_CHAT = 2;
var OP_HELLO = 3;
// 4 was the version 1 respawn request; the server now handles death itself.
var OP_ATTACK = 5;
var OP_PICKUP = 6;
var OP_ITEM_ACTION = 7;

// server -> client
var OP_WELCOME = 101;
var OP_SNAPSHOT = 102;
var OP_PLAYER_JOIN = 103;
var OP_PLAYER_LEAVE = 104;
var OP_CHAT_MESSAGE = 105;
var OP_ERROR = 106;
var OP_MONSTER_SPAWNED = 107;
var OP_MONSTER_STATE = 108;
var OP_MONSTER_DAMAGED = 109;
var OP_MONSTER_DIED = 110;
var OP_MONSTER_ATTACK = 111;
var OP_CHARACTER = 112;
var OP_PLAYER_ATTACK = 113;
var OP_LOOT_SPAWNED = 114;
var OP_LOOT_REMOVED = 115;
var OP_XP = 116;
var OP_PLAYER_RESPAWN = 117;

var MAX_PAYLOAD_BYTES = 1024;

// Returns the message object, or null if it is not a valid version-1 payload.
function parsePayload(text: string): { [key: string]: any } | null {
    var value: any;
    try {
        value = JSON.parse(text);
    } catch (error) {
        return null;
    }
    if (value === null || typeof value !== "object" || value instanceof Array) {
        return null;
    }
    return value.v === PROTOCOL_VERSION ? value : null;
}
