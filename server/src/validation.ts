// Pure input checks and rate limiting.
var CHAT_MAX_LENGTH = 200;
var CHAT_LIMIT = 5;
var CHAT_WINDOW_MS = 10000;
var USERNAME_PATTERN = /^[a-z0-9_]{3,16}$/;

function isFiniteNumber(value: any): boolean {
    return typeof value === "number" && isFinite(value);
}

// Returns {seq, x, y} or null. Components outside [-1, 1] are rejected outright.
function parseInput(payload: { [key: string]: any }): { seq: number; x: number; y: number } | null {
    var seq = payload.seq;
    var x = payload.x;
    var y = payload.y;
    if (!isFiniteNumber(seq) || Math.floor(seq) !== seq || seq < 0) {
        return null;
    }
    if (!isFiniteNumber(x) || !isFiniteNumber(y) || Math.abs(x) > 1 || Math.abs(y) > 1) {
        return null;
    }
    return { seq: seq, x: x, y: y };
}

// Returns the cleaned chat text, or null if it is empty, too long or not text.
function cleanChat(value: any): string | null {
    if (typeof value !== "string") {
        return null;
    }
    // Strip control characters and text-direction overrides.
    var text = value.replace(/[\u0000-\u001f\u007f-\u009f\u2028-\u202e\u2066-\u2069]/g, " ").trim();
    if (text.length === 0 || text.length > CHAT_MAX_LENGTH) {
        return null;
    }
    return text;
}

// Sliding window. Records the event and returns true if it is within the limit.
function allowEvent(history: number[], nowMs: number, limit: number, windowMs: number): boolean {
    while (history.length > 0 && nowMs - history[0] >= windowMs) {
        history.shift();
    }
    if (history.length >= limit) {
        return false;
    }
    history.push(nowMs);
    return true;
}
