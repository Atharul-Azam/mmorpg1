// The authoritative world match. The server owns every position.
var MATCH_NAME = "world";
var DEFAULT_MAX_PLAYERS = 10;
var INPUT_STALE_TICKS = 8; // stop a player whose client has gone quiet
var JOIN_RESERVE_TICKS = TICK_RATE * 5;
var EMPTY_MATCH_TICKS = TICK_RATE * 60;
var MESSAGES_PER_SECOND = 40;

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
    userId: string;
    lastAction: number; // highest action number handled, to ignore repeats
}

interface WorldState {
    players: { [sessionId: string]: Player };
    pending: { [userId: string]: number }; // userId -> tick the join was accepted
    maxPlayers: number;
    emptyTicks: number;
    world: World;
    lastChangeTick: number;
    lastSnapshot: string;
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
    var state: WorldState = {
        players: {}, pending: {}, maxPlayers: maxPlayersFrom(ctx.env), emptyTicks: 0,
        world: createWorld(Math.random), lastChangeTick: 0, lastSnapshot: "",
    };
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
            inputX: 0, inputY: 0, seq: 0, inputTick: tick, messages: [], chats: [],
            userId: presence.userId, lastAction: 0,
        };
        var others: nkruntime.Presence[] = [];
        var present = playerList(state);
        for (var k = 0; k < present.length; k++) {
            others.push(present[k].presence);
        }
        state.players[presence.sessionId] = player;
        if (!state.world.characters[presence.userId]) {
            state.world.characters[presence.userId] = createCharacter();
        }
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
        var contents = worldContents(state.world);
        send(dispatcher, OP_WELCOME, {
            sid: player.presence.sessionId, max: state.maxPlayers, players: players,
            monsters: contents.monsters, drops: contents.drops,
        }, [player.presence]);
        state.world.characters[player.userId].dirty = true;
        state.lastChangeTick = tick;
    } else if (message.opCode === OP_ATTACK || message.opCode === OP_PICKUP || message.opCode === OP_ITEM_ACTION) {
        handleAction(dispatcher, tick, state, player, message.opCode, payload);
    } else {
        sendError(dispatcher, player.presence, "unknown_op", "Message rejected.");
    }
}

// Requests that change the world. Each carries an increasing number "n".
function handleAction(dispatcher: nkruntime.MatchDispatcher, tick: number, state: WorldState, player: Player,
        op: number, payload: { [key: string]: any }): void {
    var n = payload.n;
    if (!isFiniteNumber(n) || Math.floor(n) !== n) {
        sendError(dispatcher, player.presence, "bad_action", "Request rejected.");
        return;
    }
    if (n <= player.lastAction) {
        return; // repeated or out of date
    }
    player.lastAction = n;
    var world = state.world;
    var sessionId = player.presence.sessionId;
    var character = world.characters[player.userId];
    var now = tick * TICK_MS;

    if (op === OP_ATTACK) {
        if (payload.facing !== 0 && payload.facing !== 1 && payload.facing !== 2 && payload.facing !== 3) {
            sendError(dispatcher, player.presence, "bad_action", "Attack rejected.");
            return;
        }
        playerAttack(world, state.players, sessionId, payload.facing, now, Math.random);
        return;
    }
    if (op === OP_PICKUP) {
        var problem = collectDrop(world, sessionId, player, payload.id);
        if (problem === "inventory_full") {
            sendError(dispatcher, player.presence, problem, "Inventory full.");
        } else if (problem === "too_far") {
            sendError(dispatcher, player.presence, problem, "Too far away.");
        }
        return;
    }
    var done = false;
    if (payload.action === "equip") {
        done = equipItem(character, payload.index, payload.item);
    } else if (payload.action === "unequip") {
        done = unequipItem(character, payload.slot);
    } else if (payload.action === "use") {
        done = useItem(character, payload.index, payload.item);
    } else if (payload.action === "drop") {
        var stack = takeStack(character, payload.index, payload.item);
        if (stack) {
            addDrop(world, stack.id, stack.count, player.x, player.y, now);
            done = true;
        }
    }
    if (!done) {
        sendError(dispatcher, player.presence, "action_refused", "That is not possible right now.");
        character.dirty = true; // resend, in case the client's view is stale
    }
}

// Delivers queued world events, then each changed character to its owner only.
function flushWorld(dispatcher: nkruntime.MatchDispatcher, state: WorldState): void {
    var events = state.world.events;
    for (var i = 0; i < events.length; i++) {
        var to = events[i].to;
        if (to === null) {
            send(dispatcher, events[i].op, events[i].body);
        } else if (state.players[to]) {
            send(dispatcher, events[i].op, events[i].body, [state.players[to].presence]);
        }
    }
    state.world.events = [];
    var list = playerList(state);
    for (var j = 0; j < list.length; j++) {
        var character = state.world.characters[list[j].userId];
        if (character.dirty) {
            character.dirty = false;
            send(dispatcher, OP_CHARACTER, publicCharacter(character), [list[j].presence]);
        }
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
        var dead = isDead(state.world.characters[player.userId]);
        if (dead || tick - player.inputTick > INPUT_STALE_TICKS) {
            player.inputX = 0;
            player.inputY = 0;
        }
        var direction = { x: player.inputX, y: player.inputY };
        var next = stepPosition(player, direction, 1 / TICK_RATE);
        player.moving = next.x !== player.x || next.y !== player.y;
        player.facing = facingFor(direction, player.facing);
        player.x = next.x;
        player.y = next.y;
    }

    updateWorld(state.world, state.players, tick, Math.random);

    for (var k = 0; k < list.length; k++) {
        var p = list[k];
        snapshot.push([p.presence.sessionId, Math.round(p.x * 100) / 100, Math.round(p.y * 100) / 100,
            p.facing, p.moving ? 1 : 0, isDead(state.world.characters[p.userId]) ? 1 : 0]);
    }
    // Every tick while things change (and for a second after), then once a second.
    var encoded = JSON.stringify(snapshot);
    if (encoded !== state.lastSnapshot) {
        state.lastSnapshot = encoded;
        state.lastChangeTick = tick;
    }
    flushWorld(dispatcher, state);
    if (tick - state.lastChangeTick <= TICK_RATE || tick % IDLE_SNAPSHOT_TICKS === 0) {
        send(dispatcher, OP_SNAPSHOT, { tick: tick, players: snapshot });
    }
    if (tick % MONSTER_SYNC_TICKS === 0) {
        var changed = changedMonsters(state.world);
        if (changed.length > 0) {
            send(dispatcher, OP_MONSTER_STATE, { monsters: changed });
        }
    }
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
