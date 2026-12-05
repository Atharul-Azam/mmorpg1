// Two or more real clients against a running Nakama server (see README).
// Uses only Node 22 built-ins. NAKAMA_URL and NAKAMA_SERVER_KEY override the defaults.
const test = require("node:test");
const assert = require("node:assert");

const URL_BASE = process.env.NAKAMA_URL || "http://127.0.0.1:7350";
const SERVER_KEY = process.env.NAKAMA_SERVER_KEY || "defaultkey";
const MAX_PLAYERS = Number(process.env.MAX_PLAYERS || 10);
const OP = { INPUT: 1, CHAT: 2, HELLO: 3, RESPAWN: 4, WELCOME: 101, SNAPSHOT: 102, JOIN: 103, LEAVE: 104, CHAT_MSG: 105, ERROR: 106 };
const run = Date.now().toString(36).slice(-6);
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

async function http(path, body, auth) {
    const response = await fetch(URL_BASE + path, {
        method: "POST",
        headers: { Authorization: auth || "Basic " + Buffer.from(SERVER_KEY + ":").toString("base64"), "Content-Type": "application/json" },
        body: JSON.stringify(body),
    });
    return { status: response.status, body: await response.json() };
}

const email = (name) => `${name}@example.test`;
const authenticate = (name, { create, password = "correct-horse-1", username = name, mail = email(name) }) =>
    http(`/v2/account/authenticate/email?create=${create}${create ? `&username=${encodeURIComponent(username)}` : ""}`,
        { email: mail, password });

class Client {
    constructor(session) {
        this.session = session;
        this.messages = [];
        this.waiting = new Map();
        this.cid = 0;
    }

    static async create(name) {
        let auth = await authenticate(name, { create: true });
        assert.strictEqual(auth.status, 200, JSON.stringify(auth.body));
        const client = new Client(auth.body);
        client.name = name;
        await client.connect();
        return client;
    }

    async connect() {
        this.messages = [];
        this.socket = new WebSocket(`${URL_BASE.replace("http", "ws")}/ws?token=${this.session.token}`);
        this.socket.onmessage = (event) => {
            const data = JSON.parse(event.data);
            if (data.cid && this.waiting.has(data.cid)) {
                this.waiting.get(data.cid)(data);
                this.waiting.delete(data.cid);
            } else if (data.match_data) {
                const text = Buffer.from(data.match_data.data || "", "base64").toString();
                this.messages.push({ op: Number(data.match_data.op_code), body: JSON.parse(text) });
            }
        };
        await new Promise((resolve, reject) => {
            this.socket.onopen = resolve;
            this.socket.onerror = () => reject(new Error("socket failed"));
        });
    }

    request(message) {
        const cid = String(++this.cid);
        return new Promise((resolve) => {
            this.waiting.set(cid, resolve);
            this.socket.send(JSON.stringify({ cid, ...message }));
        });
    }

    async findMatch() {
        const result = await http("/v2/rpc/find_match", "", "Bearer " + this.session.token);
        assert.strictEqual(result.status, 200, JSON.stringify(result.body));
        return JSON.parse(result.body.payload).matchId;
    }

    async join(matchId, version = "1") {
        const reply = await this.request({ match_join: { match_id: matchId, metadata: { v: version } } });
        if (reply.match) {
            this.matchId = matchId;
            this.sid = reply.match.self.session_id;
        }
        return reply;
    }

    async enter() {
        const reply = await this.join(await this.findMatch());
        assert.ok(reply.match, JSON.stringify(reply));
        this.send(OP.HELLO, {});
        this.welcome = await this.next(OP.WELCOME);
        return this.welcome;
    }

    sendRaw(op, text) {
        this.socket.send(JSON.stringify({ match_data_send: { match_id: this.matchId, op_code: String(op), data: Buffer.from(text).toString("base64") } }));
    }

    send(op, body) {
        this.sendRaw(op, JSON.stringify({ v: 1, ...body }));
    }

    async next(op, predicate = () => true, timeout = 3000) {
        const end = Date.now() + timeout;
        while (Date.now() < end) {
            const index = this.messages.findIndex((m) => m.op === op && predicate(m.body));
            if (index >= 0) return this.messages.splice(index, 1)[0].body;
            await sleep(10);
        }
        throw new Error(`timed out waiting for op ${op}`);
    }

    // Where this client currently sees a player, from the newest snapshot.
    async see(sid) {
        this.messages = this.messages.filter((m) => m.op !== OP.SNAPSHOT);
        const snapshot = await this.next(OP.SNAPSHOT);
        const row = snapshot.players.find((p) => p[0] === sid);
        return row && { x: row[1], y: row[2], facing: row[3], moving: row[4] };
    }

    async walk(dx, dy, ms) {
        const end = Date.now() + ms;
        let seq = this.seq || 0;
        while (Date.now() < end) {
            this.send(OP.INPUT, { seq: ++seq, x: dx, y: dy });
            await sleep(100);
        }
        this.send(OP.INPUT, { seq: ++seq, x: 0, y: 0 });
        this.seq = seq;
        await sleep(200);
    }

    close() {
        this.socket.close();
    }
}

let alice;
let bob;
const everyone = [];
const make = async (name) => {
    const client = await Client.create(`${name}_${run}`);
    everyone.push(client);
    return client;
};
test.after(() => everyone.forEach((c) => c.close()));

test("registration, login and rejected credentials", async () => {
    const name = `reg_${run}`;
    const first = await authenticate(name, { create: true });
    assert.strictEqual(first.status, 200);
    assert.strictEqual(first.body.created, true);
    assert.strictEqual((await authenticate(name, { create: false })).status, 200);
    assert.strictEqual((await authenticate(name, { create: false, password: "wrong-password" })).status, 401);
    assert.strictEqual((await authenticate(`nobody_${run}`, { create: false })).status, 404);
    // Registering the same email again is not a new account.
    const again = await authenticate(name, { create: true });
    assert.ok(!again.body.created);
    // Same username, different email.
    assert.strictEqual((await authenticate(name, { create: true, mail: `other_${run}@example.test` })).status, 409);
    for (const bad of ["ab", "Has Space", "UPPER", ""]) {
        const result = await authenticate(`bad_${run}`, { create: true, username: bad });
        assert.strictEqual(result.status, 400, `username "${bad}" gave ${result.status}`);
    }
});

test("other sign-in methods, renaming and anonymous matchmaking are refused", async () => {
    assert.strictEqual((await http("/v2/account/authenticate/device?create=true", { id: `device-${run}-123456` })).status, 403);
    assert.strictEqual((await http("/v2/account/authenticate/custom?create=true", { id: `custom-${run}-123456` })).status, 403);
    const session = (await authenticate(`ren_${run}`, { create: true })).body;
    const rename = await fetch(URL_BASE + "/v2/account", {
        method: "PUT",
        headers: { Authorization: "Bearer " + session.token, "Content-Type": "application/json" },
        body: JSON.stringify({ username: `stolen_${run}` }),
    });
    assert.strictEqual(rename.status, 403);
    assert.strictEqual((await http("/v2/rpc/find_match", "", "Bearer nonsense")).status, 401);
    // The Godot SDK calls this RPC with GET and no payload.
    const viaGet = await fetch(URL_BASE + "/v2/rpc/find_match", { headers: { Authorization: "Bearer " + session.token } });
    assert.strictEqual(viaGet.status, 200);
    assert.ok(JSON.parse((await viaGet.json()).payload).matchId);
});

test("two players share a match, see each other and have names", async () => {
    alice = await make("alice");
    bob = await make("bob");
    const [idA, idB] = await Promise.all([alice.findMatch(), bob.findMatch()]);
    assert.strictEqual(idA, idB, "simultaneous players must get the same match");
    await alice.enter();
    const welcomeB = await bob.enter();
    const joined = await alice.next(OP.JOIN, (b) => b.player.sid === bob.sid);
    assert.strictEqual(joined.player.name, bob.name);
    const names = welcomeB.players.map((p) => p.name).sort();
    assert.ok(names.includes(alice.name) && names.includes(bob.name));
    const a = welcomeB.players.find((p) => p.sid === alice.sid);
    const b = welcomeB.players.find((p) => p.sid === bob.sid);
    assert.ok(Math.hypot(a.x - b.x, a.y - b.y) >= 16, "spawned on top of each other");
});

test("movement is server-driven, synchronised and speed limited", async () => {
    const before = await bob.see(alice.sid);
    const started = Date.now();
    await alice.walk(-1, 0, 700);
    const elapsed = (Date.now() - started) / 1000;
    const after = await bob.see(alice.sid);
    const moved = before.x - after.x;
    assert.ok(moved > 25, `moved only ${moved}`);
    assert.ok(moved <= 80 * elapsed + 6, `moved ${moved} in ${elapsed}s`);
    assert.strictEqual(after.facing, 1);
    assert.strictEqual(after.moving, 0);
    assert.deepStrictEqual(await alice.see(alice.sid), after);
});

test("input without follow-ups stops, and flooding gains no speed", async () => {
    const start = await bob.see(alice.sid);
    alice.send(OP.INPUT, { seq: ++alice.seq, x: 1, y: 0 });
    await sleep(1500);
    const stopped = await bob.see(alice.sid);
    assert.ok(stopped.x - start.x <= 55, `kept walking: ${stopped.x - start.x}`);
    const before = await bob.see(alice.sid);
    for (let i = 0; i < 300; i++) alice.send(OP.INPUT, { seq: ++alice.seq, x: -1, y: 0 });
    await sleep(300);
    const after = await bob.see(alice.sid);
    assert.ok(before.x - after.x <= 80 * 0.45, `flooding moved ${before.x - after.x}`);
    await sleep(1200);
});

test("invalid messages are refused and cannot teleport", async () => {
    const before = await bob.see(alice.sid);
    alice.messages = [];
    alice.send(OP.INPUT, { seq: ++alice.seq, x: 100, y: 0 });
    assert.strictEqual((await alice.next(OP.ERROR)).code, "bad_input");
    alice.sendRaw(OP.INPUT, "not json");
    assert.strictEqual((await alice.next(OP.ERROR)).code, "bad_message");
    alice.send(99, { x: 5, y: 5 });
    assert.strictEqual((await alice.next(OP.ERROR)).code, "unknown_op");
    alice.send(OP.INPUT, { seq: ++alice.seq, x: 0, y: 0, position: [500, 100] });
    await sleep(200);
    assert.deepStrictEqual(await bob.see(alice.sid), before);
});

test("a client cannot send server messages as another player", async () => {
    bob.messages = [];
    alice.send(OP.LEAVE, { sid: bob.sid });
    await assert.rejects(bob.next(OP.LEAVE, () => true, 500));
});

test("world chat: delivery, server identity, limits", async () => {
    await sleep(1100);
    alice.messages = [];
    bob.messages = [];
    alice.send(OP.CHAT, { text: "  hello meadow ", name: "someone_else" });
    const received = await bob.next(OP.CHAT_MSG);
    assert.strictEqual(received.text, "hello meadow");
    assert.strictEqual(received.name, alice.name);
    assert.ok(Math.abs(received.ts - Date.now()) < 60000);
    alice.send(OP.CHAT, { text: "x".repeat(201) });
    assert.strictEqual((await alice.next(OP.ERROR)).code, "chat_invalid");
    for (let i = 0; i < 8; i++) alice.send(OP.CHAT, { text: "spam " + i });
    assert.strictEqual((await alice.next(OP.ERROR)).code, "chat_rate_limited");
    await sleep(500);
    assert.strictEqual(bob.messages.filter((m) => m.op === OP.CHAT_MSG).length, 4);
});

test("disconnect removes the player, reconnect brings them back", async () => {
    bob.messages = [];
    const oldSid = alice.sid;
    alice.close();
    assert.strictEqual((await bob.next(OP.LEAVE)).sid, oldSid);
    assert.strictEqual(await bob.see(oldSid), undefined);
    const refreshed = await http("/v2/account/session/refresh", { token: alice.session.refresh_token });
    assert.strictEqual(refreshed.status, 200);
    alice.session = refreshed.body;
    await alice.connect();
    alice.seq = 0;
    const welcome = await alice.enter();
    assert.strictEqual(welcome.players.length, 2);
    await bob.next(OP.JOIN, (b) => b.player.sid === alice.sid);
});

test("a second login of one account replaces the first", async () => {
    const second = new Client(alice.session);
    everyone.push(second);
    await second.connect();
    bob.messages = [];
    const welcome = await second.enter();
    assert.strictEqual(welcome.players.filter((p) => p.name === alice.name).length, 1);
    await bob.next(OP.LEAVE, (b) => b.sid === alice.sid);
    assert.strictEqual((await alice.next(OP.ERROR, (b) => b.code === "replaced")).code, "replaced");
    alice.close();
    alice = second;
});

test("capacity is enforced and overflow gets a new match", async () => {
    const matchId = alice.matchId;
    const extra = [];
    for (let i = 2; i < MAX_PLAYERS; i++) {
        const client = await make(`cap${i}`);
        await client.enter();
        assert.strictEqual(client.matchId, matchId);
        extra.push(client);
    }
    const late = await make("late");
    const refused = await late.join(matchId);
    assert.ok(refused.error, "an 11th player joined a full match");
    const other = await late.findMatch();
    assert.notStrictEqual(other, matchId);
    assert.ok((await late.join(other)).match);
    extra.forEach((c) => c.close());
    late.close();
});

test("wrong protocol version cannot join; logout ends the session", async () => {
    const old = await make("old");
    assert.ok((await old.join(await old.findMatch(), "0")).error);
    const logout = await fetch(URL_BASE + "/v2/session/logout", {
        method: "POST",
        headers: { Authorization: "Bearer " + old.session.token, "Content-Type": "application/json" },
        body: JSON.stringify({ token: old.session.token, refresh_token: old.session.refresh_token }),
    });
    assert.strictEqual(logout.status, 200);
    assert.strictEqual((await http("/v2/rpc/find_match", "", "Bearer " + old.session.token)).status, 401);
    assert.strictEqual((await http("/v2/account/session/refresh", { token: old.session.refresh_token })).status, 401);
});
