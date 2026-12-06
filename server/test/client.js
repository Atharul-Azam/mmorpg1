// Test client shared by the integration tests. Uses only Node 22 built-ins.
const assert = require("node:assert");

const URL_BASE = process.env.NAKAMA_URL || "http://127.0.0.1:7350";
const SERVER_KEY = process.env.NAKAMA_SERVER_KEY || "defaultkey";
const MAX_PLAYERS = Number(process.env.MAX_PLAYERS || 10);
const OP = { INPUT: 1, CHAT: 2, HELLO: 3, ATTACK: 5, PICKUP: 6, ITEM: 7,
    WELCOME: 101, SNAPSHOT: 102, JOIN: 103, LEAVE: 104, CHAT_MSG: 105, ERROR: 106,
    SPAWNED: 107, MONSTERS: 108, DAMAGED: 109, DIED: 110, MONSTER_ATTACK: 111, CHARACTER: 112, SWING: 113,
    LOOT: 114, LOOT_REMOVED: 115, XP: 116, RESPAWNED: 117 };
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
        this.log = []; // every message since connecting; never consumed
        this.monsters = new Map();
        this.drops = new Map();
        this.positions = new Map();
        this.character = null;
        this.action = 0;
        this.seq = 0;
        this.socket = new WebSocket(`${URL_BASE.replace("http", "ws")}/ws?token=${this.session.token}`);
        this.socket.onmessage = (event) => {
            const data = JSON.parse(event.data);
            if (data.cid && this.waiting.has(data.cid)) {
                this.waiting.get(data.cid)(data);
                this.waiting.delete(data.cid);
            } else if (data.match_data) {
                const text = Buffer.from(data.match_data.data || "", "base64").toString();
                const message = { op: Number(data.match_data.op_code), body: JSON.parse(text) };
                this.messages.push(message);
                this.log.push(message);
                this.apply(message.op, message.body);
            }
        };
        await new Promise((resolve, reject) => {
            this.socket.onopen = resolve;
            this.socket.onerror = () => reject(new Error("socket failed"));
        });
    }

    apply(op, body) {
        if (op === OP.WELCOME) {
            this.monsters = new Map(body.monsters.map((m) => [m.id, { ...m }]));
            this.drops = new Map(body.drops.map((d) => [d.id, { ...d }]));
            body.players.forEach((p) => this.positions.set(p.sid, { x: p.x, y: p.y, facing: p.facing, dead: 0 }));
        } else if (op === OP.SNAPSHOT) {
            body.players.forEach((p) => this.positions.set(p[0], { x: p[1], y: p[2], facing: p[3], moving: p[4], dead: p[5] }));
        } else if (op === OP.SPAWNED) {
            this.monsters.set(body.monster.id, { ...body.monster });
        } else if (op === OP.MONSTERS) {
            for (const [id, x, y, state, right] of body.monsters) {
                if (this.monsters.has(id)) Object.assign(this.monsters.get(id), { x, y, state, right: !!right });
            }
        } else if (op === OP.DAMAGED) {
            if (this.monsters.has(body.id)) this.monsters.get(body.id).hp = body.hp;
        } else if (op === OP.DIED) {
            this.monsters.delete(body.id);
        } else if (op === OP.CHARACTER) {
            this.character = body;
        } else if (op === OP.LOOT) {
            this.drops.set(body.drop.id, { ...body.drop });
        } else if (op === OP.LOOT_REMOVED) {
            if (body.remaining > 0) this.drops.get(body.id).count = body.remaining;
            else this.drops.delete(body.id);
        }
    }

    all(op, predicate = () => true) {
        return this.log.filter((m) => m.op === op && predicate(m.body)).map((m) => m.body);
    }

    me() {
        return this.positions.get(this.sid);
    }

    act(op, body) {
        this.send(op, { n: ++this.action, ...body });
    }

    input(x, y) {
        this.send(OP.INPUT, { seq: ++this.seq, x, y });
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

    async join(matchId, version = "2") {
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
        this.action = 0;
        this.send(OP.HELLO, {});
        this.welcome = await this.next(OP.WELCOME);
        return this.welcome;
    }

    sendRaw(op, text) {
        this.socket.send(JSON.stringify({ match_data_send: { match_id: this.matchId, op_code: String(op), data: Buffer.from(text).toString("base64") } }));
    }

    send(op, body) {
        this.sendRaw(op, JSON.stringify({ v: 2, ...body }));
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
        while (Date.now() < end) {
            this.input(dx, dy);
            await sleep(100);
        }
        this.input(0, 0);
        await sleep(200);
    }

    close() {
        this.socket.close();
    }
}

module.exports = { URL_BASE, SERVER_KEY, MAX_PLAYERS, OP, run, sleep, http, email, authenticate, Client };
