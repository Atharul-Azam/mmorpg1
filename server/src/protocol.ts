// Network protocol, version 1. Keep in step with client/scripts/net/protocol.gd.
var PROTOCOL_VERSION = 1;

// client -> server
var OP_INPUT = 1;
var OP_CHAT = 2;
var OP_HELLO = 3;
var OP_RESPAWN = 4;

// server -> client
var OP_WELCOME = 101;
var OP_SNAPSHOT = 102;
var OP_PLAYER_JOIN = 103;
var OP_PLAYER_LEAVE = 104;
var OP_CHAT_MESSAGE = 105;
var OP_ERROR = 106;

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
