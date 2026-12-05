// The authoritative world match. The server owns every position.
var MATCH_NAME = "world";
var TICK_RATE = 15;
var DEFAULT_MAX_PLAYERS = 10;
var INPUT_STALE_TICKS = 8; // stop a player whose client has gone quiet
var JOIN_RESERVE_TICKS = TICK_RATE * 5;
var EMPTY_MATCH_TICKS = TICK_RATE * 60;
var MESSAGES_PER_SECOND = 40;
var RESPAWN_INTERVAL_MS = 2500;

interface Player {
    presence: nkruntime.Presence;
    x: number;
    y: number;
    facing: number;
    moving: boolean;
    inputX: number;
    inputY: number;
    seq: number;
    inputTick: number;
    messages: number[];
    chats: number[];
    lastRespawnMs: number;
}

interface WorldState {
    players: { [sessionId: string]: Player };
    pending: { [userId: string]: number }; // userId -> tick the join was accepted
    maxPlayers: number;
    emptyTicks: number;
}

function maxPlayersFrom(env: { [key: string]: string }): number {
    var value = parseInt((env && env["MAX_PLAYERS"]) || "", 10);
    return value >= 1 && value <= 100 ? value : DEFAULT_MAX_PLAYERS;
}

function matchLabel(): string {
    return JSON.stringify({ game: MATCH_NAME });
}

function playerList(state: WorldState): Player[] {
    var result: Player[] = [];
    for (var sessionId in state.players) {
        result.push(state.players[sessionId]);
    }
    return result;
}

// Identity comes only from the authenticated presence, never from a payload.
function publicPlayer(player: Player): object {
    return {
        sid: player.presence.sessionId,
        uid: player.presence.userId,
        name: player.presence.username,
        x: player.x,
        y: player.y,
        facing: player.facing,
    };
}

function send(dispatcher: nkruntime.MatchDispatcher, op: number, body: { [key: string]: any },
        to?: nkruntime.Presence[] | null): void {
    body.v = PROTOCOL_VERSION;
    dispatcher.broadcastMessage(op, JSON.stringify(body), to || null, null, true);
}

function sendError(dispatcher: nkruntime.MatchDispatcher, to: nkruntime.Presence, code: string, message: string): void {
    send(dispatcher, OP_ERROR, { code: code, message: message }, [to]);
}

function removePlayer(state: WorldState, dispatcher: nkruntime.MatchDispatcher, sessionId: string): void {
    if (!state.players[sessionId]) {
        return;
    }
    delete state.players[sessionId];
    send(dispatcher, OP_PLAYER_LEAVE, { sid: sessionId });
}

function matchInit(ctx: nkruntime.Context, logger: nkruntime.Logger, nk: nkruntime.Nakama,
        params: { [key: string]: string }): { state: WorldState; tickRate: number; label: string } {
    var state: WorldState = { players: {}, pending: {}, maxPlayers: maxPlayersFrom(ctx.env), emptyTicks: 0 };
    return { state: state, tickRate: TICK_RATE, label: matchLabel() };
}

function matchJoinAttempt(ctx: nkruntime.Context, logger: nkruntime.Logger, nk: nkruntime.Nakama,
        dispatcher: nkruntime.MatchDispatcher, tick: number, state: WorldState, presence: nkruntime.Presence,
        metadata: { [key: string]: any }): { state: WorldState; accept: boolean; rejectMessage?: string } {
    if (!metadata || metadata["v"] !== String(PROTOCOL_VERSION)) {
        return { state: state, accept: false, rejectMessage: "version_mismatch" };
    }
    // Count everyone else; a returning account replaces its own old session.
    var occupied = 0;
    var list = playerList(state);
    for (var i = 0; i < list.length; i++) {
        if (list[i].presence.userId !== presence.userId) {
            occupied++;
        }
    }
    for (var userId in state.pending) {
        if (userId !== presence.userId) {
            occupied++;
        }
    }
    if (occupied >= state.maxPlayers) {
        return { state: state, accept: false, rejectMessage: "match_full" };
    }
    state.pending[presence.userId] = tick;
    return { state: state, accept: true };
}

function matchJoin(ctx: nkruntime.Context, logger: nkruntime.Logger, nk: nkruntime.Nakama,
        dispatcher: nkruntime.MatchDispatcher, tick: number, state: WorldState,
        presences: nkruntime.Presence[]): { state: WorldState } {
    for (var i = 0; i < presences.length; i++) {
        var presence = presences[i];
        delete state.pending[presence.userId];

        var list = playerList(state);
        for (var j = 0; j < list.length; j++) {
            var old = list[j].presence;
            if (old.userId === presence.userId && old.sessionId !== presence.sessionId) {
                sendError(dispatcher, old, "replaced", "This account joined from somewhere else.");
                dispatcher.matchKick([old]);
                removePlayer(state, dispatcher, old.sessionId);
            }
        }

        var spawn = findSpawn(playerList(state));
        var player: Player = {
            presence: presence, x: spawn.x, y: spawn.y, facing: 0, moving: false,
            inputX: 0, inputY: 0, seq: 0, inputTick: tick, messages: [], chats: [], lastRespawnMs: 0,
        };
        var others: nkruntime.Presence[] = [];
        var present = playerList(state);
        for (var k = 0; k < present.length; k++) {
            others.push(present[k].presence);
        }
        state.players[presence.sessionId] = player;
        if (others.length > 0) {
            send(dispatcher, OP_PLAYER_JOIN, { player: publicPlayer(player) }, others);
        }
    }
    return { state: state };
}

function matchLeave(ctx: nkruntime.Context, logger: nkruntime.Logger, nk: nkruntime.Nakama,
        dispatcher: nkruntime.MatchDispatcher, tick: number, state: WorldState,
        presences: nkruntime.Presence[]): { state: WorldState } {
    for (var i = 0; i < presences.length; i++) {
        removePlayer(state, dispatcher, presences[i].sessionId);
    }
    return { state: state };
}

function handleMessage(nk: nkruntime.Nakama, logger: nkruntime.Logger, dispatcher: nkruntime.MatchDispatcher,
        tick: number, state: WorldState, message: nkruntime.MatchMessage): void {
    var player = state.players[message.sender.sessionId];
    if (!player) {
        return; // not a member, or already gone
    }
    var now = Date.now();
    if (!allowEvent(player.messages, now, MESSAGES_PER_SECOND, 1000)) {
        return;
    }
    var payload: { [key: string]: any } | null = null;
    if (message.data && message.data.byteLength <= MAX_PAYLOAD_BYTES) {
        payload = parsePayload(nk.binaryToString(message.data));
    }
    if (payload === null) {
        sendError(dispatcher, player.presence, "bad_message", "Message rejected.");
        return;
    }

    if (message.opCode === OP_INPUT) {
        var input = parseInput(payload);
        if (input === null) {
            sendError(dispatcher, player.presence, "bad_input", "Movement rejected.");
        } else if (input.seq >= player.seq) {
            player.inputX = input.x;
            player.inputY = input.y;
            player.seq = input.seq;
            player.inputTick = tick;
        }
    } else if (message.opCode === OP_CHAT) {
        var text = cleanChat(payload.text);
        if (text === null) {
            sendError(dispatcher, player.presence, "chat_invalid",
                "Messages must be 1 to " + CHAT_MAX_LENGTH + " characters.");
        } else if (!allowEvent(player.chats, now, CHAT_LIMIT, CHAT_WINDOW_MS)) {
            sendError(dispatcher, player.presence, "chat_rate_limited", "You are chatting too fast.");
        } else {
            send(dispatcher, OP_CHAT_MESSAGE, {
                sid: player.presence.sessionId, name: player.presence.username, text: text, ts: now,
            });
        }
    } else if (message.opCode === OP_HELLO) {
        var players: object[] = [];
        var list = playerList(state);
        for (var i = 0; i < list.length; i++) {
            players.push(publicPlayer(list[i]));
        }
        send(dispatcher, OP_WELCOME, {
            sid: player.presence.sessionId, max: state.maxPlayers, players: players,
        }, [player.presence]);
    } else if (message.opCode === OP_RESPAWN) {
        // The client may ask to return to spawn; the server chooses where.
        if (now - player.lastRespawnMs >= RESPAWN_INTERVAL_MS) {
            player.lastRespawnMs = now;
            var others: Vec[] = [];
            var all = playerList(state);
            for (var j = 0; j < all.length; j++) {
                if (all[j] !== player) {
                    others.push(all[j]);
                }
            }
            var spawn = findSpawn(others);
            player.x = spawn.x;
            player.y = spawn.y;
            player.inputX = 0;
            player.inputY = 0;
        }
    } else {
        sendError(dispatcher, player.presence, "unknown_op", "Message rejected.");
    }
}

function matchLoop(ctx: nkruntime.Context, logger: nkruntime.Logger, nk: nkruntime.Nakama,
        dispatcher: nkruntime.MatchDispatcher, tick: number, state: WorldState,
        messages: nkruntime.MatchMessage[]): { state: WorldState } | null {
    for (var i = 0; i < messages.length; i++) {
        handleMessage(nk, logger, dispatcher, tick, state, messages[i]);
    }
    for (var userId in state.pending) {
        if (tick - state.pending[userId] > JOIN_RESERVE_TICKS) {
            delete state.pending[userId];
        }
    }

    var list = playerList(state);
    if (list.length === 0) {
        state.emptyTicks++;
        return state.emptyTicks > EMPTY_MATCH_TICKS ? null : { state: state };
    }
    state.emptyTicks = 0;

    var snapshot: any[] = [];
    for (var j = 0; j < list.length; j++) {
        var player = list[j];
        if (tick - player.inputTick > INPUT_STALE_TICKS) {
            player.inputX = 0;
            player.inputY = 0;
        }
        var direction = { x: player.inputX, y: player.inputY };
        var next = stepPosition(player, direction, 1 / TICK_RATE);
        player.moving = next.x !== player.x || next.y !== player.y;
        player.facing = facingFor(direction, player.facing);
        player.x = next.x;
        player.y = next.y;
        snapshot.push([player.presence.sessionId, Math.round(player.x * 100) / 100,
            Math.round(player.y * 100) / 100, player.facing, player.moving ? 1 : 0]);
    }
    send(dispatcher, OP_SNAPSHOT, { tick: tick, players: snapshot });
    return { state: state };
}

function matchTerminate(ctx: nkruntime.Context, logger: nkruntime.Logger, nk: nkruntime.Nakama,
        dispatcher: nkruntime.MatchDispatcher, tick: number, state: WorldState,
        graceSeconds: number): { state: WorldState } {
    send(dispatcher, OP_ERROR, { code: "server_shutdown", message: "The server is shutting down." });
    return { state: state };
}

function matchSignal(ctx: nkruntime.Context, logger: nkruntime.Logger, nk: nkruntime.Nakama,
        dispatcher: nkruntime.MatchDispatcher, tick: number, state: WorldState,
        data: string): { state: WorldState; data?: string } {
    return { state: state };
}
